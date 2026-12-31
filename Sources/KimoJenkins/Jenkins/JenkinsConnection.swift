import Foundation

struct JenkinsConnection: Sendable {
    let server: JenkinsServer
    let account: Account
    var send: Transport = Network.send

    func request(_ path: String, post: String? = nil) async throws -> Reply {
        guard let url = URL(string: server.address + "/" + path) else { throw Problem("请求地址无效。") }
        _ = try server.relativePath(url.absoluteString)
        var req = URLRequest(url: url)
        req.setValue(account.header, forHTTPHeaderField: "Authorization")
        if let post {
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.httpBody = Data(post.utf8)
        }
        let response = try await send(req)
        switch response.code {
        case 200..<300: return response
        case 401, 403: throw Problem("认证失败或权限不足，请检查账号和 API Token。", status: response.code)
        case 404: throw Problem("Jenkins 找不到该项目或记录。", status: 404)
        default: throw Problem("Jenkins 返回 HTTP \(response.code)。", status: response.code)
        }
    }

    func read<T: Decodable>(_ path: String) async throws -> T {
        let response = try await request(path)
        do { return try JSONDecoder().decode(T.self, from: response.body) } catch {
            throw Problem("Jenkins 数据格式异常，请检查登录状态和项目地址。")
        }
    }

    func verify() async throws {
        struct Identity: Decodable { let authenticated: Bool }
        let identity: Identity = try await read("whoAmI/api/json?tree=authenticated")
        guard identity.authenticated else { throw Problem("请检查账号和 API Token。") }
    }
}
