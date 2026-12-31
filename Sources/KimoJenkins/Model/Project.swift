import Foundation

struct Project: Codable, Identifiable, Sendable {
    var name: String
    let path: String
    var favorite = true
    var branch = ""
    var id: String { path }

    func address(on server: JenkinsServer) -> String { server.address + "/" + path + "/" }

    static func parse(_ input: String, on server: JenkinsServer, name: String = "") throws -> Project {
        let parts = try server.relativePath(input)
        guard !parts.isEmpty, parts.count.isMultiple(of: 2), parts[parts.count - 2] == "job" else {
            throw Problem("请粘贴 Jenkins 项目主页地址，例如 /job/demo/。")
        }
        var path = [String]()
        for i in stride(from: 0, to: parts.count, by: 2) {
            if parts[i] == "view" { continue }
            guard parts[i] == "job" else { throw Problem("无效的 Jenkins 项目路径。") }
            path.append(contentsOf: [parts[i], parts[i + 1]])
        }
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return Project(
            name: label.isEmpty ? (parts.last?.removingPercentEncoding ?? "") : label,
            path: path.joined(separator: "/"))
    }
}
