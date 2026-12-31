import CryptoKit
import Foundation
import Observation

enum MCPAgent: String, CaseIterable {
    case codex = "Codex"
    case claude = "Claude Code"
    case cursor = "Cursor"
}

/// Only installed for the app, never implicitly writes a developer's profile from tests.
/// A fingerprint lets us distinguish our own last registration from a user's same-name entry.
@MainActor @Observable
final class AgentRegistry {
    private let paths: [MCPAgent: URL]
    private let preferences: UserDefaults
    private let selectionKey = "kimo.mcp.agents"
    private let name = "kimo-jenkins"
    private(set) var selected: Set<MCPAgent>
    private(set) var failures: [MCPAgent: String] = [:]
    private var credentials: [MCPAgent: String] = [:]
    var registered: Set<MCPAgent> { Set(credentials.keys) }

    init(home: URL, environment: [String: String], preferences: UserDefaults) {
        self.preferences = preferences
        let codex =
            environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) } ?? home.appendingPathComponent(".codex")
        let claude = environment["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) } ?? home
        let cursor = home.appendingPathComponent(".cursor")
        paths = [
            .codex: codex.appendingPathComponent("config.toml"),
            .claude: claude.appendingPathComponent(".claude.json"),
            .cursor: cursor.appendingPathComponent("mcp.json"),
        ]
        if let saved = preferences.stringArray(forKey: selectionKey) {
            selected = Set(saved.compactMap(MCPAgent.init))
        } else {
            selected = Set(
                paths.compactMap { agent, url in
                    let check = agent == .claude ? url : url.deletingLastPathComponent()
                    return FileManager.default.fileExists(atPath: check.path) ? agent : nil
                })
        }
    }

    func select(_ agent: MCPAgent, enabled: Bool) {
        if enabled { selected.insert(agent) } else { selected.remove(agent) }
        preferences.set(selected.map(\.rawValue), forKey: selectionKey)
    }

    func accepts(_ header: String) -> Bool { credentials.values.contains(header) }

    func sync(url: String, token: String?) {
        failures.removeAll()
        credentials.removeAll()
        for (agent, file) in paths {
            let key = "kimo.mcp.registration." + file.path
            let previous = preferences.data(forKey: key)
            let enabled = selected.contains(agent) && token != nil
            guard enabled || previous != nil else { continue }
            do {
                // Each client gets a separate revocable bearer, never the Jenkins or manual MCP token.
                let header = token.flatMap { secret -> String? in
                    guard enabled else { return nil }
                    let code = HMAC<SHA256>.authenticationCode(
                        for: Data(agent.rawValue.utf8),
                        using: SymmetricKey(data: Data(secret.utf8)))
                    return "Bearer " + Data(code).base64EncodedString()
                }
                let fingerprint = try update(agent, file: file, url: url, header: header, previous: previous)
                preferences.set(fingerprint, forKey: key)
                credentials[agent] = header
            } catch {
                failures[agent] = (error as? Problem)?.localizedDescription ?? "无法更新配置，请检查文件格式或权限"
            }
        }
    }

    private func update(_ agent: MCPAgent, file: URL, url: String, header: String?, previous: Data?) throws
        -> Data?
    {
        let files = FileManager.default
        let folder = file.deletingLastPathComponent()
        let exists = files.fileExists(atPath: file.path)
        if !exists && header == nil { return nil }
        if exists {
            let type = try files.attributesOfItem(atPath: file.path)[.type] as? FileAttributeType
            guard type == .typeRegular else { throw Problem("配置不是普通文件，已跳过") }
        }
        let original = exists ? try Data(contentsOf: file) : nil
        let result: (data: Data, fingerprint: Data?)
        if agent == .codex {
            result = try toml(original ?? Data(), url: url, header: header, previous: previous)
        } else {
            result = try json(original ?? Data("{}".utf8), url: url, header: header, previous: previous)
        }
        if result.data == original { return result.fingerprint }
        try files.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let temp = folder.appendingPathComponent(".kimo-\(UUID().uuidString)")
        guard files.createFile(atPath: temp.path, contents: result.data, attributes: [.posixPermissions: 0o600])
        else {
            throw Problem("无法安全写入配置")
        }
        defer { try? files.removeItem(at: temp) }
        guard exists ? try Data(contentsOf: file) == original : !files.fileExists(atPath: file.path) else {
            throw Problem("配置正在被其他程序修改，请重试")
        }
        guard rename(temp.path, file.path) == 0 else { throw Problem("替换配置失败") }
        return result.fingerprint
    }

    private func toml(_ data: Data, url: String, header: String?, previous: Data?) throws -> (Data, Data?) {
        guard var text = String(data: data, encoding: .utf8) else { throw Problem("无法读取 TOML 配置") }
        let begin = "# BEGIN Kimo Jenkins MCP\n"
        let end = "# END Kimo Jenkins MCP\n"
        if let start = text.range(of: begin),
            let finish = text.range(of: end, range: start.upperBound..<text.endIndex)
        {
            let block = start.lowerBound..<finish.upperBound
            guard previous == Data(SHA256.hash(data: Data(text[block].utf8))) else {
                throw Problem("同名配置已存在或被编辑，已保留")
            }
            text.removeSubrange(block)
        }
        let duplicate = text.range(
            of: #"(?m)^\s*\[?\s*["']?mcp_servers["']?\s*[.=].*?\bkimo-jenkins\b|^\s*["']?kimo-jenkins["']?\s*="#,
            options: .regularExpression)
        if duplicate != nil || text.contains(begin) || text.contains(end) {
            throw Problem("检测到同名配置，已保留")
        }
        guard let header else { return (Data(text.utf8), nil) }
        let block =
            begin + "[mcp_servers.\(name)]\nurl = \"\(url)\"\nhttp_headers = { Authorization = \"\(header)\" }\n"
            + end
        if !text.isEmpty && !text.hasSuffix("\n") { text += "\n" }
        return (Data((text + block).utf8), Data(SHA256.hash(data: Data(block.utf8))))
    }

    private func json(_ data: Data, url: String, header: String?, previous: Data?) throws -> (Data, Data?) {
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            var servers = (root["mcpServers"] ?? [String: Any]()) as? [String: Any]
        else {
            throw Problem("无法识别 mcpServers，已保留原文件")
        }
        func digest(_ entry: Any) throws -> Data {
            Data(
                SHA256.hash(
                    data: try JSONSerialization.data(
                        withJSONObject: entry, options: [.sortedKeys, .fragmentsAllowed])))
        }
        if let existing = servers[name] {
            guard try digest(existing) == previous else { throw Problem("同名配置已存在或被编辑，已保留") }
        } else if header == nil {
            return (data, nil)
        }
        let entry = header.map { ["type": "http", "url": url, "headers": ["Authorization": $0]] as [String: Any] }
        let fingerprint = try entry.map(digest)
        if servers[name] != nil, fingerprint == previous { return (data, fingerprint) }
        servers[name] = entry
        root["mcpServers"] = servers
        let output = try JSONSerialization.data(
            withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        guard try (JSONSerialization.jsonObject(with: output) as? NSDictionary)?.isEqual(to: root) == true else {
            throw Problem("无法保留原配置，已跳过")
        }
        return (output, fingerprint)
    }
}
