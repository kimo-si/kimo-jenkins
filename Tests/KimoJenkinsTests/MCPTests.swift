import Foundation
import SwiftUI
import Testing

@testable import KimoJenkins

@MainActor
private func startDemo() async throws -> Workspace {
    let store = Workspace(demo: true)
    #expect(!store.mcp.running && store.mcp.access == MCPAccess())
    await store.mcp.start(port: 65536)
    #expect(!store.mcp.running && store.mcp.error != nil)
    for _ in 0..<4 where !store.mcp.running {
        await store.mcp.start(port: Int.random(in: 30000...49000))
    }
    try #require(store.mcp.running)
    return store
}

@MainActor
private func rpc(
    _ mcp: MCPController, _ method: String, _ params: [String: Any] = [:],
    token: String? = nil, origin: String? = nil, expected: Int = 200
) async throws -> [String: Any] {
    var request = URLRequest(url: try #require(URL(string: mcp.url)), timeoutInterval: 6)
    request.httpMethod = "POST"
    request.setValue("Bearer " + (token ?? mcp.token), forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
    request.setValue(origin, forHTTPHeaderField: "Origin")
    var payload: [String: Any] = ["jsonrpc": "2.0", "method": method, "params": params]
    if !method.hasPrefix("notifications/") { payload["id"] = 1 }
    request.httpBody = try JSONSerialization.data(withJSONObject: payload)
    let (data, response) = try await URLSession.shared.data(for: request)
    let status = (response as? HTTPURLResponse)?.statusCode
    try #require(status == expected)
    if expected != 200 { return [:] }
    let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(json["id"] as? Int == 1)
    return try #require(json["result"] as? [String: Any])
}

@MainActor
private func call(_ mcp: MCPController, _ name: String, _ args: [String: Any] = [:], denied: Bool = false)
    async throws -> [String: Any]
{
    let result = try await rpc(mcp, "tools/call", ["name": name, "arguments": args])
    try #require(result["isError"] as? Bool == denied)
    if denied { return [:] }
    return try #require(result["structuredContent"] as? [String: Any])
}

// These tests share AppKit's main run loop with the menu animation tests.
// Run one simulated workspace and HTTP integration scenario at a time.
@Suite(.serialized)
struct MCPIntegrationTests {
    @Test @MainActor func mcpHandshakeAuthenticationAndScope() async throws {
        let store = try await startDemo()
        let mcp = store.mcp
        defer {
            mcp.stop()
            for job in store.jobs { job.connect(nil) }
        }
        _ = try await rpc(mcp, "tools/list", token: "invalid", expected: 401)
        _ = try await rpc(mcp, "tools/list", origin: "https://example.org", expected: 403)
        let hello = try await rpc(
            mcp, "initialize",
            [
                "protocolVersion": "2025-11-25", "capabilities": [:],
                "clientInfo": ["name": "tests", "version": "1"],
            ])
        #expect((hello["serverInfo"] as? [String: Any])?["name"] as? String == "kimo-jenkins")
        _ = try await rpc(mcp, "notifications/initialized", expected: 202)
        let tools = try await rpc(mcp, "tools/list")
        #expect((tools["tools"] as? [[String: Any]])?.count == 5)
        let empty = try await call(mcp, "list_projects")
        #expect((empty["projects"] as? [Any])?.isEmpty == true)
        let job = store.jobs[2]
        mcp.access.projects = [job.id]
        let args: [String: Any] = ["projectId": job.id, "buildNumber": 126]
        _ = try await call(mcp, "get_build_log", args, denied: true)
        _ = try await call(mcp, "trigger_build", ["projectId": job.id, "branch": "origin/main"], denied: true)
        _ = try await call(mcp, "list_builds", ["projectId": store.jobs[0].id], denied: true)
        _ = try await call(mcp, "get_build", ["projectId": job.id, "buildNumber": -1], denied: true)
        _ = try await call(mcp, "list_projects", ["url": "bad"], denied: true)
        #expect(!job.busy)
        mcp.access.logs = true
        let list = try await call(mcp, "list_projects")
        #expect((list["projects"] as? [[String: Any]])?.first?["projectId"] as? String == job.id)
        let history = try await call(mcp, "list_builds", ["projectId": job.id])
        #expect((history["builds"] as? [Any])?.count == 4)
        let build = try await call(mcp, "get_build", args)
        #expect(build["status"] as? String == "FAILURE")
        let log = try await call(mcp, "get_build_log", args)
        #expect((log["lines"] as? [Any])?.count == 9)
        let issues = try await call(mcp, "get_build_errors", args)
        let first = (issues["errors"] as? [[String: Any]])?.first
        #expect(first?["line"] as? Int == 8)
        #expect(first?["message"] as? String == "error: Dependency resolution failed")
        #expect(mcp.activity.first?.tool == "get_build_errors")
        let original = mcp.token
        mcp.rotateToken()
        _ = try await rpc(mcp, "tools/list", token: original, expected: 401)
        _ = try await rpc(mcp, "tools/list")
        store.remove(job)
        #expect(mcp.access.projects.isEmpty)
        mcp.revoke()
        #expect(!mcp.running && mcp.access == MCPAccess() && mcp.token.isEmpty)
    }

    @Test @MainActor func mcpBuildSharesTrackingAndPreservesUI() async throws {
        let store = try await startDemo()
        let mcp = store.mcp
        defer {
            mcp.stop()
            for job in store.jobs { job.connect(nil) }
        }
        let job = store.jobs[2]
        let originalSelection = store.selection
        mcp.access = MCPAccess(projects: [job.id], logs: true, trigger: true, stop: true, confirm: false)
        let tools = try await rpc(mcp, "tools/list")
        #expect((tools["tools"] as? [[String: Any]])?.count == 9)
        let branches = try await call(mcp, "list_branches", ["projectId": job.id])
        #expect((branches["branches"] as? [String])?.contains("origin/dev") == true)
        _ = try await call(mcp, "trigger_build", ["projectId": job.id, "branch": "origin/missing"], denied: true)
        let args = ["projectId": job.id, "branch": "origin/dev"]
        let ticket = try await call(mcp, "trigger_build", args)
        let id = try #require(ticket["queueId"] as? Int)
        #expect(job.busy && job.queueID == id)
        #expect(store.selection == originalSelection && job.project.branch == "origin/main")
        _ = try await call(mcp, "trigger_build", args, denied: true)
        let queue = try await call(mcp, "get_queue_status", ["projectId": job.id, "queueId": id])
        #expect(queue["buildNumber"] as? Int == 129)
        for _ in 0..<100 where job.current == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(job.current?.branch == "origin/dev")
        _ = try await call(mcp, "stop_build", ["projectId": job.id, "buildNumber": 128], denied: true)
        _ = try await call(mcp, "stop_build", ["projectId": job.id, "buildNumber": 129])
        for _ in 0..<70 where job.busy { try await Task.sleep(for: .milliseconds(50)) }
        #expect(job.current?.status == "ABORTED")
        #expect(job.project.branch == "origin/main")
    }

    @Test @MainActor func mcpSettingsLayout() async throws {
        _ = NSApplication.shared
        let store = try await startDemo()
        let mcp = store.mcp
        mcp.access = MCPAccess(projects: [store.jobs[2].id], logs: true, trigger: true, stop: true)
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let preferences = try #require(UserDefaults(suiteName: home.lastPathComponent))
        defer {
            mcp.stop()
            for job in store.jobs { job.connect(nil) }
            preferences.removePersistentDomain(forName: home.lastPathComponent)
            try? FileManager.default.removeItem(at: home)
        }
        mcp.agents = AgentRegistry(home: home, environment: [:], preferences: preferences)
        for agent in MCPAgent.allCases { mcp.selectAgent(agent, enabled: true) }
        let root = MCPSettings(store: store, mcp: mcp).frame(width: 436).padding(25).background(
            KimoColor.sheetGradient)
        let view = NSHostingView(rootView: root)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: view.fittingSize), styleMask: [.borderless],
            backing: .buffered,
            defer: false)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        #expect(view.fittingSize.width == 486)
        #expect(view.fittingSize.height < 452)
    }

    @Test @MainActor func mcpDenialNeverSubmitsOrChangesSelection() async throws {
        let store = Workspace(demo: true)
        defer { for job in store.jobs { job.connect(nil) } }
        let job = store.jobs[2]
        for _ in 0..<100 where job.loading { try await Task.sleep(for: .milliseconds(10)) }
        let service = JenkinsService(
            store: store, access: MCPAccess(projects: [job.id], trigger: true), logs: MCPLog())
        var reviewed = false
        do {
            _ = try await service.run(.trigger, arguments: ["projectId": .string(job.id), "branch": "origin/dev"])
            {
                summary in
                reviewed =
                    summary.contains(job.id) && summary.contains("origin/dev")
                    && summary.contains(Simulator.server.address)
                throw Problem("拒绝")
            }
            Issue.record("必须等待确认")
        } catch let problem as Problem { #expect(problem.localizedDescription == "拒绝") }
        #expect(reviewed && !job.busy && job.queueID == nil)
        #expect(job.project.branch == "origin/main" && store.selected !== job)
    }

    @Test func mcpLogPagesRedactAndContinueWithRawOffset() async throws {
        let secret = UUID().uuidString
        let account = Account(username: "demo", token: secret)
        let api = Jenkins(
            project: Simulator.projects[2],
            connection: JenkinsConnection(
                server: Simulator.server, account: account,
                send: { request in
                    if request.url?.query == "start=0" {
                        let text =
                            "Authorization: Bearer hidden-1\n\(secret)\nAPI_KEY=hidden-2\n-----BEGIN PRIVATE KEY-----\nhidden-3\n-----END PRIVATE KEY-----\n"
                            + String(repeating: "新行\n", count: 144)
                        return Reply(
                            code: 200, headers: ["X-Text-Size": "8875", "X-More-Data": "true"],
                            body: Data(text.utf8))
                    }
                    #expect(request.url?.query == "start=8875")
                    return Reply(code: 200, headers: ["X-Text-Size": "9000"], body: Data("error: failure\n".utf8))
                }))
        let reader = MCPLog()
        let first = try await reader.read(api, number: 7, from: 1, errorsOnly: false)
        let encoded = String(decoding: try JSONEncoder().encode(first), as: UTF8.self)
        #expect(encoded.contains("[REDACTED]") && !encoded.contains("hidden-") && !encoded.contains(secret))
        #expect(first.objectValue?["nextLine"]?.intValue == 151)
        let last = try await reader.read(api, number: 7, from: 151, errorsOnly: true)
        #expect(last.objectValue?["errors"]?.arrayValue?.first?.objectValue?["line"]?.intValue == 151)
        #expect(last.objectValue?["nextLine"]?.isNull == true)
    }

    @Test @MainActor func mcpPortConflictAndConcurrentClients() async throws {
        let store = try await startDemo()
        let other = Workspace(demo: true)
        defer {
            store.mcp.stop()
            other.mcp.stop()
            for job in store.jobs + other.jobs { job.connect(nil) }
        }
        await other.mcp.start(port: store.mcp.port)
        #expect(!other.mcp.running && other.mcp.error != nil)
        let mcp = store.mcp
        mcp.access.projects = [store.jobs[2].id]
        let results = (0..<6).map { index in
            Task { @MainActor in
                let name = index.isMultiple(of: 2) ? "list_projects" : "list_branches"
                let data = try await call(
                    mcp, name, index.isMultiple(of: 2) ? [:] : ["projectId": store.jobs[2].id])
                return data[index.isMultiple(of: 2) ? "projects" : "branches"] != nil
            }
        }
        for result in results { #expect(try await result.value) }
        mcp.stop()
        #expect(!mcp.running)
        await mcp.start(port: mcp.port)
        #expect(mcp.running)
    }

    @Test @MainActor func mcpProjectAccessDoesNotFollowServerSwitches() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = try JenkinsServer("https://one.example.org")
        let second = try JenkinsServer("https://two.example.org")
        let account = Account(username: "builder", token: UUID().uuidString)
        defaults.set(first.address, forKey: "kimo.server")
        let store = Workspace(
            demo: false, defaults: defaults,
            transport: { _ in
                Reply(code: 200, headers: [:], body: Data(#"{"authenticated":true}"#.utf8))
            }, loadAccount: { _ in account })
        store.mcp.access = MCPAccess(projects: ["job/service"], logs: true, trigger: true, stop: true)
        let reopened = Workspace(demo: false, defaults: defaults, loadAccount: { _ in account })
        #expect(reopened.mcp.access == store.mcp.access)
        try await store.configure(account, address: second.address, saveAccount: { _, _ in })
        #expect(store.mcp.access == MCPAccess())
        #expect(!store.mcp.running && store.mcp.token.isEmpty)
        let switched = Workspace(demo: false, defaults: defaults, loadAccount: { _ in account })
        #expect(switched.mcp.access == MCPAccess())
    }
}
