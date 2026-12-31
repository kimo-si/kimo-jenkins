import Foundation
import Security

struct Account: Codable, Sendable {
    let username: String
    let token: String
    var header: String { "Basic " + Data("\(username):\(token)".utf8).base64EncodedString() }
}

enum Keychain {
    private static var service: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.kimo.jenkins.test",
        ]
    }

    private static func query(_ server: JenkinsServer) -> [String: Any] {
        var request = service
        request[kSecAttrAccount as String] = server.address
        return request
    }

    // Older installations keyed the account by the server URL but stored only relative project paths.
    // Read attributes only. Ambiguous or absent metadata must never bind those paths to a new host.
    static func legacyServer() -> JenkinsServer? {
        var request = service
        request[kSecReturnAttributes as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitAll
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
            let items = result as? [[String: Any]], items.count == 1,
            let address = items.first?[kSecAttrAccount as String] as? String,
            let server = try? JenkinsServer(address), !server.isHTTP, server.address == address
        else { return nil }
        return server
    }

    // The existing login keychain uses file-based ACLs. A per-query LAContext
    // only suppresses prompts reliably for data protection keychain items.
    @MainActor
    static func loadOnLaunch(_ server: JenkinsServer) throws -> Account? {
        try withoutPrompt { try load(server) }
    }

    @MainActor
    static func withoutPrompt<T>(_ read: () throws -> T) throws -> T {
        var allowed: DarwinBoolean = true
        guard SecKeychainGetUserInteractionAllowed(&allowed) == errSecSuccess,
            SecKeychainSetUserInteractionAllowed(false) == errSecSuccess
        else { throw Problem("请手动授权读取本机钥匙串。") }
        defer { SecKeychainSetUserInteractionAllowed(allowed.boolValue) }
        return try read()
    }

    static func load(_ server: JenkinsServer) throws -> Account? {
        guard let data = try read(query(server)) else { return nil }
        return try JSONDecoder().decode(Account.self, from: data)
    }

    private static func read(_ query: [String: Any]) throws -> Data? {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        if status == errSecInteractionNotAllowed || status == errSecInteractionRequired
            || status == errSecAuthFailed
            || status == errSecUserCanceled
        {
            throw Problem("已保存的账号需要钥匙串授权。核对应用后选择「始终允许」，可记住此授权。")
        }
        guard status == errSecSuccess, let data = result as? Data else { throw Problem("无法读取钥匙串（\(status)）。") }
        return data
    }

    // Distinct service so MCP secrets cannot be mistaken for Jenkins accounts during migration.
    private static var mcpQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.kimo.jenkins.mcp",
         kSecAttrAccount as String: "local"]
    }

    static func loadMCPToken() throws -> String? {
        try read(mcpQuery).map { String(decoding: $0, as: UTF8.self) }
    }

    static func saveMCPToken(_ token: String) throws {
        try write(Data(token.utf8), query: mcpQuery)
    }

    static func save(_ account: Account?, for server: JenkinsServer) throws {
        try write(account.map { try JSONEncoder().encode($0) }, query: query(server))
    }

    private static func write(_ data: Data?, query: [String: Any]) throws {
        let status: OSStatus
        if let data {
            let attrs = [kSecValueData as String: data]
            let update = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
            if update == errSecItemNotFound {
                var entry = query
                entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
                entry[kSecValueData as String] = attrs[kSecValueData as String]
                status = SecItemAdd(entry as CFDictionary, nil)
            } else {
                status = update
            }
        } else {
            status = SecItemDelete(query as CFDictionary)
            if status == errSecItemNotFound { return }
        }
        guard status == errSecSuccess else { throw Problem("无法更新钥匙串（\(status)）。") }
    }
}
