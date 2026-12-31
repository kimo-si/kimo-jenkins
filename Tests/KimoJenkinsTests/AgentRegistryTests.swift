import Foundation
import Testing

@testable import KimoJenkins

@MainActor private func withProfiles(_ test: (URL, MCPController, AgentRegistry) async throws -> Void) async throws
{
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let defaults = try #require(UserDefaults(suiteName: root.lastPathComponent))
    let store = Workspace(demo: true)
    defer {
        store.mcp.stop()
        for job in store.jobs { job.connect(nil) }
        defaults.removePersistentDomain(forName: root.lastPathComponent)
        try? FileManager.default.removeItem(at: root)
    }
    for dir in [".cursor", ".codex"] {
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent(dir), withIntermediateDirectories: true)
    }
    for profile in [".claude.json", ".cursor/mcp.json"] {
        try Data(#"{"preserved":42,"mcpServers":{"existing":{"url":"https://example.org"}}}"#.utf8)
            .write(to: root.appendingPathComponent(profile))
    }
    let registry = AgentRegistry(home: root, environment: [:], preferences: defaults)
    store.mcp.agents = registry
    try await test(root, store.mcp, registry)
}

@Test @MainActor func mcpToggleRegistersAndRevokesAgents() async throws {
    try await withProfiles { root, mcp, registry in
        let file = root.appendingPathComponent(".codex/config.toml")
        let original = "[projects.\"/tmp/kimo-jenkins\"]\ntrust_level = \"trusted\"\n"
        try Data(original.utf8).write(to: file)
        #expect(registry.selected.count == 3)
        for _ in 0..<4 where !mcp.running { await mcp.start(port: Int.random(in: 30000...49000)) }
        try #require(registry.registered.count == 3)
        let config = try String(contentsOf: file, encoding: .utf8)
        #expect(config.contains("[mcp_servers.kimo-jenkins]") && config.contains(mcp.url))
        #expect(!config.contains(mcp.token))
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
        func entry(_ path: String) throws -> [String: Any]? {
            let data = try Data(contentsOf: root.appendingPathComponent(path))
            let profile = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(profile["preserved"] as? Int == 42)
            let servers = try #require(profile["mcpServers"] as? [String: Any])
            #expect(servers["existing"] != nil)
            return servers["kimo-jenkins"] as? [String: Any]
        }
        let cursor = try #require(try entry(".cursor/mcp.json"))
        let authorization = try #require((cursor["headers"] as? [String: String])?["Authorization"])
        #expect(registry.accepts(authorization))
        #expect(try entry(".claude.json")?["url"] as? String == mcp.url)
        mcp.selectAgent(.cursor, enabled: false)
        #expect(!registry.accepts(authorization))
        #expect(try entry(".cursor/mcp.json") == nil)
        mcp.rotateToken()
        #expect(try String(contentsOf: file, encoding: .utf8) != config)
        mcp.stop()
        #expect(try entry(".claude.json") == nil)
        #expect(try String(contentsOf: file, encoding: .utf8) == original)
        #expect(registry.registered.isEmpty)
    }
}

@Test @MainActor func mcpRegistrationPreservesConflictsAndEdits() async throws {
    try await withProfiles { root, mcp, registry in
        let file = root.appendingPathComponent(".codex/config.toml")
        let original = Data("[mcp_servers.\"kimo-jenkins\"]\ncommand = \"custom\"\n".utf8)
        try original.write(to: file)
        let cursor = root.appendingPathComponent(".cursor/mcp.json")
        let invalid = Data("// user config with comments".utf8)
        try invalid.write(to: cursor)
        for _ in 0..<4 where !mcp.running { await mcp.start(port: Int.random(in: 30000...49000)) }
        #expect(registry.registered == [.claude])
        #expect(registry.failures.count == 2)
        #expect(try Data(contentsOf: file) == original)
        #expect(try Data(contentsOf: cursor) == invalid)
        let claude = root.appendingPathComponent(".claude.json")
        let changed = Data(#"{"mcpServers":{"kimo-jenkins":{"command":"custom"}}}"#.utf8)
        try changed.write(to: claude)
        mcp.stop()
        #expect(try Data(contentsOf: claude) == changed)
        #expect(registry.failures[.claude] != nil)
    }
}
