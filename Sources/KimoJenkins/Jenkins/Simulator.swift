import Foundation

// Isolated transport used only with --demo. No URLSession or Keychain access.
actor Simulator {
    static let server = try! JenkinsServer("https://demo.invalid")
    static let projects: [Project] = ["示例网站", "示例 API", "组件库", "文档站点", "集成测试", "示例应用"].enumerated().map {
        Project(
            name: $0.element, path: "job/demo-\($0.offset)", favorite: $0.offset < 3,
            branch: $0.offset == 1 ? "origin/dev" : "origin/main")
    }
    private struct Run {
        let branch: String
        let start: Date
        var result: String?
        var duration: Double
        let id: Int
    }
    private var runs = [String: [Run]]()
    private var next = 9000
    private var queues = [Int: Int]()

    func reply(_ request: URLRequest) throws -> Reply {
        guard let url = request.url else { throw Problem("地址无效") }
        func json(_ object: Any) throws -> Reply {
            Reply(code: 200, headers: [:], body: try JSONSerialization.data(withJSONObject: object))
        }
        let path = url.path
        if path.contains("fillValueItems") {
            return try json(["values": ["origin/main", "origin/dev", "origin/release"].map { ["value": $0] }])
        }
        if path.contains("/queue/item/"), let id = path.split(separator: "/").compactMap({ Int($0) }).first,
            let number = queues[id]
        {
            return try json(["executable": ["number": number]])
        }
        let job = path.components(separatedBy: "/job/").last?.components(separatedBy: "/").first ?? ""
        if runs[job] == nil {
            runs[job] = (0...3).map { i in
                let live = job == "demo-1" && i == 3
                return Run(
                    branch: live || i == 1 ? "origin/dev" : "origin/main",
                    start: .now.addingTimeInterval(live ? -8 : -Double(4 - i) * 3600),
                    result: live ? nil : (i == 1 || job == "demo-4" ? "FAILURE" : "SUCCESS"),
                    duration: live ? 60 : 423, id: i + 100)
            }
        }
        var list = runs[job] ?? []
        if path.hasSuffix("/buildWithParameters") {
            next += 1
            let value =
                String(decoding: request.httpBody ?? Data(), as: UTF8.self).dropFirst(7).removingPercentEncoding
                ?? ""
            queues[next] = list.count + 125
            list.append(Run(branch: value, start: .now, duration: 14, id: next))
            runs[job] = list
            return Reply(code: 201, headers: ["Location": "/queue/item/\(next)/"], body: Data())
        }
        let n = path.split(separator: "/").compactMap { Int($0) }.last
        let index = n.map { $0 - 125 } ?? list.count - 1
        guard list.indices.contains(index) else { throw Problem("未找到演示记录") }
        if path.hasSuffix("/stop") {
            list[index].result = "ABORTED"
            list[index].duration = -list[index].start.timeIntervalSinceNow
        }
        for i in list.indices
        where list[i].result == nil && -list[i].start.timeIntervalSinceNow >= list[i].duration {
            list[i].result = "SUCCESS"
        }
        runs[job] = list
        let r = list[index]
        if path.contains("progressiveText") {
            let lines = [
                "Started by user · 本地演示", "Fetching changes from remote Git repository",
                "Checking out \(r.branch)", "✓ Source checkout complete", "Building Docker image #\(index + 125)",
                "Step 1/3  FROM python:3.11-slim · Warning: Base image cache expired", "Step 2/3  COPY . /app",
                "Step 3/3  RUN pip install -r requirements.txt",
                "✓ Image built successfully", "Pushing image to registry…", "Updating deployment…",
                "✓ Deployment image updated",
            ]
            let count =
                r.result == nil
                ? Int(-r.start.timeIntervalSinceNow / r.duration * 12) + 1 : (r.result == "SUCCESS" ? 12 : 7)
            var text = lines.prefix(count).joined(separator: "\n") + "\n"
            if r.result == "FAILURE" { text += "error: Dependency resolution failed\r\n" }
            if let result = r.result { text += "Finished: \(result)\n" }
            let offset = Int(url.query?.dropFirst(6) ?? "") ?? 0
            return Reply(
                code: 200, headers: ["X-Text-Size": "\(text.utf8.count)", "X-More-Data": "\(r.result == nil)"],
                body: Data(text.utf8.dropFirst(offset)))
        }
        func object(_ i: Int) -> [String: Any] {
            let a = list[i]
            return [
                "number": i + 125, "building": a.result == nil, "result": a.result as Any,
                "timestamp": a.start.timeIntervalSince1970 * 1000, "duration": a.duration * 1000,
                "estimatedDuration": a.duration * 1000, "queueId": a.id,
                "changeSet": ["items": [["msg": i == 1 ? "更新依赖版本" : "优化服务启动时的配置加载"]]],
                "actions": [
                    ["causes": [["userName": "本地演示"]], "parameters": [["name": "branch", "value": a.branch]]]
                ],
            ]
        }
        if n != nil { return try json(object(index)) }
        return try json(["builds": list.indices.reversed().map(object)])
    }
}
