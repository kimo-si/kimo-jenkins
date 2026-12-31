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
        var allowed: DarwinBoolean = true
        guard SecKeychainGetUserInteractionAllowed(&allowed) == errSecSuccess,
            SecKeychainSetUserInteractionAllowed(false) == errSecSuccess
        else { throw Problem("请手动授权读取本机钥匙串。") }
        defer { SecKeychainSetUserInteractionAllowed(allowed.boolValue) }
        return try load(server)
    }

    static func load(_ server: JenkinsServer) throws -> Account? {
        var request = query(server)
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
        return try JSONDecoder().decode(Account.self, from: data)
    }

    static func save(_ account: Account?, for server: JenkinsServer) throws {
        let query = query(server)
        let status: OSStatus
        if let account {
            let attrs = [kSecValueData as String: try JSONEncoder().encode(account)]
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
