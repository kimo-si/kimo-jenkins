import Foundation

struct Reply: Sendable {
    let code: Int
    let headers: [String: String]
    let body: Data
}

typealias Transport = @Sendable (URLRequest) async throws -> Reply

private final class RejectRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

enum Network {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config, delegate: RejectRedirect(), delegateQueue: nil)
    }()
    static func send(_ request: URLRequest) async throws -> Reply {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch URLError.appTransportSecurityRequiresSecureConnection {
            throw Problem("macOS 已阻止此 HTTP 连接，请使用 Jenkins 的 HTTPS 地址。")
        }
        guard let http = response as? HTTPURLResponse else { throw Problem("无效的 HTTP 响应。") }
        var headers = [String: String]()
        for key in ["Location", "X-Text-Size", "X-More-Data", "Content-Type"] {
            headers[key] = http.value(forHTTPHeaderField: key)
        }
        return Reply(code: http.statusCode, headers: headers, body: data)
    }
}
