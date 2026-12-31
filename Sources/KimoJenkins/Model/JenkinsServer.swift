import Foundation

/// Canonical Jenkins root, including the deployment path but no trailing slash.
struct JenkinsServer: Equatable, Sendable {
    private let origin: String
    private let prefix: [String]
    let address: String
    var isHTTP: Bool { address.hasPrefix("http://") }

    init(_ input: String) throws {
        var parts = try Self.components(input)
        guard parts.query == nil, parts.fragment == nil else {
            throw Problem("服务器地址不能包含查询参数或锚点。")
        }
        prefix = try Self.path(parts)
        parts.path = ""
        guard let origin = parts.url?.absoluteString else { throw Problem("无效的 Jenkins 地址。") }
        self.origin = origin
        address = prefix.isEmpty ? origin : origin + "/" + prefix.joined(separator: "/")
    }

    private static func components(_ input: String) throws -> URLComponents {
        let raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.contains("\\"), !raw.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
            var parts = URLComponents(string: raw),
            let scheme = parts.scheme?.lowercased(), scheme == "https" || scheme == "http",
            let host = parts.encodedHost, !host.isEmpty, !host.contains("%"),
            parts.user == nil, parts.password == nil,
            (1...65535).contains(parts.port ?? 1),
            !raw.dropFirst(scheme.count + 3).prefix(while: { !"/?#".contains($0) }).hasSuffix(":")
        else { throw Problem("请输入完整的 HTTP 或 HTTPS 地址，不要在地址中包含账号或密码。") }
        parts.scheme = scheme
        parts.encodedHost = host.lowercased()
        if parts.port == (scheme == "https" ? 443 : 80) { parts.port = nil }
        return parts
    }

    private static func path(_ parts: URLComponents) throws -> [String] {
        guard !parts.percentEncodedPath.contains("//") else { throw Problem("地址路径中不能包含连续斜杠。") }
        return try parts.percentEncodedPath.split(separator: "/").map { raw in
            guard let name = raw.removingPercentEncoding, name != ".", name != "..",
                !name.contains(where: { "/\\%?#;".contains($0) }),
                !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
                let encoded = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            else { throw Problem("无效的 Jenkins 地址路径。") }
            return encoded
        }
    }

    /// Only return components within this server's origin and context path.
    func relativePath(_ input: String) throws -> [String] {
        var parts = try Self.components(input)
        let path = try Self.path(parts)
        parts.path = ""
        parts.query = nil
        parts.fragment = nil
        guard parts.url?.absoluteString == origin, path.starts(with: prefix)
        else { throw Problem("地址不属于当前 Jenkins 服务器，请核对域名、端口和部署路径。") }
        return Array(path.dropFirst(prefix.count))
    }

    func queueID(_ location: String) throws -> Int {
        let target: String
        if location.hasPrefix("/") {
            target = origin + location
        } else {
            target = location.hasPrefix("queue/") ? address + "/" + location : location
        }
        let parts = try relativePath(target)
        guard parts.count == 3, parts[0] == "queue", parts[1] == "item", let id = Int(parts[2]), id > 0
        else { throw Problem("无效的队列地址。") }
        return id
    }
}
