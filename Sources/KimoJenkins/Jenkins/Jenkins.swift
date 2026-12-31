import Foundation

struct Jenkins: Sendable {
    let project: Project
    let connection: JenkinsConnection
    var address: String { project.address(on: connection.server) }

    private func request(_ path: String, post: String? = nil) async throws -> Reply {
        try await connection.request(project.path + "/" + path, post: post)
    }

    private func read<T: Decodable>(_ path: String) async throws -> T {
        try await connection.read(project.path + "/" + path)
    }

    func branches() async throws -> [String] {
        struct Choices: Decodable {
            struct Item: Decodable { let value: String }
            let values: [Item]
            let errors: [String]?
        }
        let data: Choices = try await read(
            "descriptorByName/net.uaznia.lukanus.hudson.plugins.gitparameter.GitParameterDefinition/fillValueItems?param=branch"
        )
        let items = data.values.map(\.value).filter { !$0.isEmpty }
        guard data.errors?.isEmpty != false, !items.isEmpty else {
            throw Problem("未获取到可选分支，请检查 branch 参数和仓库权限。")
        }
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }

    private var fields: String {
        "number,building,result,timestamp,duration,estimatedDuration,queueId,actions[parameters[name,value],causes[userName]],changeSet[items[msg]{0,1}],changeSets[items[msg]{0,1}]{0,1}"
    }

    func history() async throws -> [Build] {
        struct Page: Decodable { let builds: [Build] }
        let page: Page = try await read("api/json?tree=builds[\(fields)]{0,30}")
        return page.builds
    }

    func build(_ number: Int) async throws -> Build {
        let run: Build = try await read("\(number)/api/json?tree=\(fields)")
        guard run.number == number else { throw Problem("构建编号不匹配。") }
        return run
    }

    func start(_ branch: String) async throws -> Int {
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        guard !branch.isEmpty, let value = branch.addingPercentEncoding(withAllowedCharacters: safe)
        else { throw Problem("请选择分支。") }
        let reply = try await request("buildWithParameters", post: "branch=" + value)
        // Never forward credentials to an arbitrary Location.
        guard let location = reply.headers["Location"], let id = try? connection.server.queueID(location)
        else {
            throw Problem("未收到有效队列地址，请查阅历史，避免重复构建。")
        }
        return id
    }

    enum Queue: Equatable {
        case waiting(String)
        case running(Int)
        case cancelled
    }

    func queue(_ id: Int) async throws -> Queue {
        struct Item: Decodable {
            struct Executable: Decodable { let number: Int }
            let cancelled: Bool?
            let executable: Executable?
            let why: String?
        }
        do {
            let item: Item = try await connection.read(
                "queue/item/\(id)/api/json?tree=cancelled,why,executable[number]")
            if item.cancelled == true { return .cancelled }
            if let n = item.executable?.number { return .running(n) }
            return .waiting(item.why ?? "等待可用的构建节点")
        } catch let error as Problem where error.status == 404 {
            if let run = try await history().first(where: { $0.queueId == id }) { return .running(run.number) }
            throw Problem("队列记录已过期，未找到对应构建。请在 Jenkins 中确认。", status: 404)
        }
    }

    func stop(_ number: Int) async throws {
        do { _ = try await request("\(number)/stop", post: "") } catch let e as Problem
            where e.status == 302 || e.status == 303
        {
            // Jenkins redirects to the job page after accepting a stop.
        }
    }

    struct Chunk: Sendable {
        let text: String
        let next: Int
        let more: Bool
    }

    func log(_ number: Int, from offset: Int) async throws -> Chunk {
        let reply = try await request("\(number)/logText/progressiveText?start=\(offset)")
        guard let size = reply.headers["X-Text-Size"].flatMap(Int.init), size >= 0 else {
            throw Problem("日志响应缺少有效的 X-Text-Size。")
        }
        let text = String(decoding: reply.body, as: UTF8.self)
            .replacing(/\u{1b}\[[0-9;?]*[ -\/]*[@-~]/, with: "")
        return Chunk(text: text, next: size, more: reply.headers["X-More-Data"] == "true")
    }
}
