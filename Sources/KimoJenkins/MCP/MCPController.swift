import Foundation
import MCP
import NIOCore
import Observation

struct MCPAccess: Codable, Equatable {
    var projects: Set<String> = []
    var logs = false
    var trigger = false
    var stop = false
    var confirm = true
}

@MainActor @Observable
final class MCPController {
    private struct Settings: Codable {
        var scope = UUID()
        var port = 17890
        var enabled = false
        var access = MCPAccess()
    }

    struct Entry: Identifiable {
        let id = UUID()
        let date = Date()
        let tool: String
        let project: String
        let success: Bool
    }

    private weak var store: Workspace?
    private let defaults: UserDefaults?
    private static let key = "kimo.mcp.v1"
    private var settings = Settings()
    private var listener: Channel?
    private var session = UUID()
    private var revision = UUID()
    private(set) var starting = false
    private(set) var error: String?
    private(set) var token = ""
    private(set) var activity: [Entry] = []
    var agents: AgentRegistry?
    private let approval = MCPApproval()
    private var logs = MCPLog()

    var running: Bool { listener != nil }
    var port: Int { settings.port }
    var url: String { "http://127.0.0.1:\(port)/mcp" }
    var access: MCPAccess {
        get { settings.access }
        set {
            guard newValue != settings.access else { return }
            settings.access = newValue
            invalidateRequests()
            save()
        }
    }

    init(store: Workspace, defaults: UserDefaults?) {
        self.store = store
        self.defaults = defaults
        if let data = defaults?.data(forKey: Self.key),
            let saved = try? JSONDecoder().decode(Settings.self, from: data)
        {
            settings = saved
        }
    }

    private func save() {
        defaults?.set(try? JSONEncoder().encode(settings), forKey: Self.key)
    }

    private func invalidateRequests() {
        revision = UUID()
        approval.resolve(false)
        logs = MCPLog()
    }

    func selectAgent(_ agent: MCPAgent, enabled: Bool) {
        agents?.select(agent, enabled: enabled)
        invalidateRequests()
        if running { syncAgents() }
    }

    func syncAgents() {
        agents?.sync(url: url, token: running ? token : nil)
    }

    // Normal app exit keeps the preference to start again, but removes the client registrations.
    func shutdown() {
        if running { agents?.sync(url: url, token: nil) }
        invalidateRequests()
        session = UUID()
        listener?.close(promise: nil)
        listener = nil
        starting = false
        error = nil
    }

    func stop() {
        shutdown()
        settings.enabled = false
        save()
    }

    func revoke() {
        stop()
        settings = Settings()
        token = ""
        activity.removeAll()
        defaults?.removeObject(forKey: Self.key)
    }

    func rotateToken() {
        do {
            let fresh = UUID().uuidString + UUID().uuidString
            if defaults != nil { try Keychain.saveMCPToken(settings.scope.uuidString + fresh) }
            invalidateRequests()
            token = fresh
            if running { syncAgents() }
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    func restore() async {
        guard settings.enabled, store?.account != nil else { return }
        await start(port: port, restoring: true)
    }

    func start(port: Int, restoring: Bool = false) async {
        guard !starting, !running, store?.account != nil else { return }
        guard (1024...65535).contains(port) else {
            error = "端口范围为 1024–65535。"
            return
        }
        starting = true
        error = nil
        let id = session
        defer {
            if session == id {
                starting = false
                if !running && settings.enabled {
                    settings.enabled = false
                    save()
                }
            }
        }
        if token.isEmpty {
            if defaults != nil {
                do {
                    let saved =
                        try restoring
                        ? Keychain.withoutPrompt { try Keychain.loadMCPToken() }
                        : Keychain.loadMCPToken()
                    if let saved, saved.hasPrefix(settings.scope.uuidString) {
                        token = String(saved.dropFirst(settings.scope.uuidString.count))
                    }
                } catch {
                    self.error = error.localizedDescription
                    return
                }
            }
            if token.isEmpty {
                guard !restoring else {
                    error = "未找到 MCP 令牌，请重新开启服务。"
                    return
                }
                rotateToken()
            }
        }
        guard !token.isEmpty else { return }
        do {
            let channel = try await MCPServer.listen(port: port) { [weak self] request in
                guard let self else { return .error(statusCode: 503, .internalError("Offline")) }
                return await self.handle(request, session: id)
            }
            guard session == id else {
                try? await channel.close()
                return
            }
            listener = channel
            settings.port = port
            settings.enabled = true
            syncAgents()
            save()
        } catch {
            guard session == id else { return }
            self.error = "无法监听端口 \(port)，请检查端口占用或换一个端口。"
        }
    }

    private func handle(_ request: HTTPRequest, session id: UUID) async -> HTTPResponse {
        guard id == session, running, let store, store.account != nil else {
            return .error(statusCode: 503, .internalError("Offline"))
        }
        guard request.path == "/mcp" else { return .error(statusCode: 404, .invalidRequest("Not found")) }
        guard request.header("host") == "127.0.0.1:\(port)",
            request.header("origin").map({ $0 == "http://127.0.0.1:\(port)" }) ?? true
        else {
            return .error(statusCode: 403, .invalidRequest("Invalid origin"))
        }
        guard !token.isEmpty, let header = request.header("authorization"),
            header == "Bearer " + token || agents?.accepts(header) == true
        else {
            return .error(
                statusCode: 401, .invalidRequest("Unauthorized"), extraHeaders: ["WWW-Authenticate": "Bearer"])
        }
        let version = revision
        let response = await MCPServer.respond(to: request, tools: MCPTool.available(access)) {
            [weak self] params in
            guard let self else { throw Problem("服务已关闭") }
            return await self.call(params, store: store, version: version)
        }
        guard version == revision else { return .error(statusCode: 403, .invalidRequest("Access changed")) }
        return response
    }

    private func call(_ params: CallTool.Parameters, store: Workspace, version: UUID) async -> CallTool.Result {
        guard let tool = MCPTool(rawValue: params.name), version == revision else {
            return .init(content: [.text(text: "未知工具或授权已失效", annotations: nil, _meta: nil)], isError: true)
        }
        let arguments = params.arguments ?? [:]
        let project = store.jobs.first {
            $0.id == arguments["projectId"]?.stringValue && access.projects.contains($0.id)
        }
        var success = false
        defer {
            if version == revision {
                activity.insert(
                    Entry(tool: tool.rawValue, project: project?.project.name ?? "", success: success), at: 0)
                activity = Array(activity.prefix(50))
            }
        }
        do {
            guard tool.allowed(access) else { throw Problem("未授权此操作。") }
            let service = JenkinsService(store: store, access: access, logs: logs)
            let value = try await service.run(tool, arguments: arguments) { summary in
                if self.access.confirm {
                    guard await self.approval.request(summary) else { throw Problem("操作已拒绝或确认超时。") }
                }
                guard version == self.revision else { throw Problem("授权已失效。") }
                try Task.checkCancellation()
            }
            let json = try JSONEncoder().encode(value)
            success = true
            return .init(
                content: [.text(text: String(decoding: json, as: UTF8.self), annotations: nil, _meta: nil)],
                structuredContent: Optional.some(value), isError: false)
        } catch {
            let note = (error as? Problem)?.localizedDescription ?? "Jenkins 请求未完成，请核对历史，勿自动重复提交。"
            return .init(content: [.text(text: note, annotations: nil, _meta: nil)], isError: true)
        }
    }
}
