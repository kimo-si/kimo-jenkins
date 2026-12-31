import Foundation
import Testing

@testable import KimoJenkins

@Test func serverURLsAndProjects() throws {
    let server = try JenkinsServer("  HTTPS://CI.Example.org:443/jenkins/  ")
    #expect(server.address == "https://ci.example.org/jenkins")
    #expect(try JenkinsServer("http://localhost:8080").isHTTP)
    #expect(try JenkinsServer("http://[::1]:8080/ci/").address == "http://[::1]:8080/ci")
    #expect(try JenkinsServer("http://ci:80/").address == "http://ci")
    let project = try Project.parse("https://CI.example.org/jenkins/job/prod/view/全部/job/我的 服务/?x=1", on: server)
    #expect(project.name == "我的 服务")
    #expect(
        project.address(on: server)
            == "https://ci.example.org/jenkins/job/prod/job/%E6%88%91%E7%9A%84%20%E6%9C%8D%E5%8A%A1/")
    #expect(try Project.parse(server.address + "/job/backend", on: server).path == "job/backend")
    let root = try JenkinsServer("https://ci.example.org")
    for path in ["/job/prod/job/service", "/job/sandbox/"] {
        let input = "https://ci.example.org" + path
        #expect(throws: Problem.self) { try Project.parse(input, on: server) }
        #expect(
            try Project.parse(input, on: root).address(on: root) == (input.hasSuffix("/") ? input : input + "/"))
    }
}

@Test func rejectsUnsafeServerAndProjectAddresses() throws {
    for input in [
        "host:8080", "https://", "ftp://ci", "https://a:b@ci", "https://ci:99999", "https://ci:0",
        "https://ci:", "https://ci/a/../b", "https://ci/a/%2e%2e", "https://ci/a%2fb", "https://ci?token=x",
        "https://ci/#fragment", "https://ci\\@other", "https://ci/a//b", "https://ci/a%0a",
    ] {
        #expect(throws: Problem.self) { try JenkinsServer(input) }
    }
    let server = try JenkinsServer("https://ci:8443/jenkins")
    for url in [
        "https://ci/jenkins/job/demo", "http://ci:8443/jenkins/job/demo", "https://ci:8443/jenkins2/job/demo",
        "https://ci:8443/jenkins/job/%252e%252e", "https://ci:8443/jenkins/job/demo/42/console",
        "https://user@ci:8443/jenkins/job/demo", "https://ci:8443/jenkins/view/all",
        "https://ci:8443/jenkins/job/a/view/b",
    ] {
        #expect(throws: Problem.self) { try Project.parse(url, on: server) }
    }
}

@Test func contextualJenkinsRequests() async throws {
    let server = try JenkinsServer("https://ci.example.org:8443/tools/jenkins")
    let project = try Project.parse(server.address + "/job/release/job/client/", on: server)
    let account = Account(username: "fixture", token: UUID().uuidString)
    let connection = JenkinsConnection(server: server, account: account) { request in
        let url = try #require(request.url)
        #expect(url.absoluteString.hasPrefix(server.address + "/"))
        #expect(request.value(forHTTPHeaderField: "Authorization") == account.header)
        let body: String
        switch url.path {
        case "/tools/jenkins/whoAmI/api/json": body = #"{"authenticated":true}"#
        case "/tools/jenkins/job/release/job/client/buildWithParameters":
            #expect(request.httpMethod == "POST")
            return Reply(code: 201, headers: ["Location": "/tools/jenkins/queue/item/34/"], body: Data())
        case "/tools/jenkins/queue/item/34/api/json": body = #"{"executable":{"number":56}}"#
        case "/tools/jenkins/job/release/job/client/56/logText/progressiveText":
            return Reply(code: 200, headers: ["X-Text-Size": "2"], body: Data("ok".utf8))
        case "/tools/jenkins/job/release/job/client/56/stop":
            #expect(request.httpMethod == "POST")
            body = ""
        case "/tools/jenkins/job/release/job/client/api/json": body = #"{"builds":[]}"#
        default:
            Issue.record("错误的请求路径：\(url.path)")
            body = "{}"
        }
        return Reply(code: 200, headers: [:], body: Data(body.utf8))
    }
    let api = Jenkins(project: project, connection: connection)
    try await connection.verify()
    #expect(try await api.history().isEmpty)
    #expect(try await api.start("main") == 34)
    #expect(try await api.queue(34) == .running(56))
    #expect(try await api.log(56, from: 0).text == "ok")
    try await api.stop(56)
    #expect(try server.queueID(server.address + "/queue/item/42/") == 42)
    #expect(try server.queueID("queue/item/42/") == 42)
    for location in [
        "https://ci.example.org/tools/jenkins/queue/item/34/", "//other/queue/item/34", "/queue/item/34",
        "/tools/jenkins/../queue/item/34", "http://ci.example.org:8443/tools/jenkins/queue/item/34",
        "/tools/jenkins/queue/item/34/extra", "/tools/jenkins/queue/item/0",
    ] {
        #expect(throws: Problem.self) { try server.queueID(location) }
    }
}

@Test @MainActor func serverSwitchPreservesIndependentWorkspaces() async throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let first = try JenkinsServer("https://ci.example.org/one")
    let second = try JenkinsServer("https://ci.example.org/two")
    let a = Account(username: "a", token: UUID().uuidString)
    let b = Account(username: "b", token: UUID().uuidString)
    let send: Transport = { request in
        let url = try #require(request.url)
        if url.path.hasPrefix("/bad/") { return Reply(code: 403, headers: [:], body: Data()) }
        #expect(
            request.value(forHTTPHeaderField: "Authorization")
                == (url.path.hasPrefix("/one/") ? a.header : b.header))
        let body =
            url.path.hasSuffix("whoAmI/api/json")
            ? #"{"authenticated":true}"# : #"{"builds":[],"values":[{"value":"main"}]}"#
        return Reply(code: 200, headers: [:], body: Data(body.utf8))
    }
    let store = Workspace(
        demo: false, defaults: defaults, transport: send,
        loadAccount: { _ in
            Issue.record("新安装不应读取其他服务器的账号")
            return nil
        })
    #expect(store.jobs.isEmpty && store.server == nil)
    store.requestAddProject()
    #expect(store.showSettings && !store.showAdd)
    var saved = [String: Account]()
    func save(_ account: Account?, _ server: JenkinsServer) { saved[server.address] = account }
    try await store.configure(a, address: first.address, saveAccount: save)
    try store.add(store.parseProject(first.address + "/job/build", name: "A"))
    let old = try #require(store.selected)
    do {
        try await store.configure(b, address: "https://ci.example.org/bad", saveAccount: save)
        Issue.record("不应保存验证失败的配置")
    } catch let problem as Problem { #expect(problem.status == 403) }
    #expect(store.server == first && store.selected === old)
    #expect(saved.count == 1)
    try await store.configure(b, address: second.address, saveAccount: save)
    #expect(store.jobs.isEmpty && old.api == nil)
    #expect(throws: Problem.self) { try store.parseProject(first.address + "/job/build") }
    try store.add(store.parseProject(second.address + "/job/build", name: "B"))
    try await store.configure(a, address: first.address, saveAccount: save)
    #expect(store.jobs.map(\.project.name) == ["A"])
    #expect(store.selected?.api?.address == first.address + "/job/build/")
    let relaunched = Workspace(
        demo: false, defaults: defaults, transport: send, loadAccount: { saved[$0.address] })
    #expect(relaunched.account?.username == "a")
    #expect(relaunched.jobs.map(\.project.name) == ["A"])
    try await relaunched.configure(nil, address: second.address, saveAccount: save)
    #expect(saved[first.address] == nil && saved[second.address]?.username == "b")
    #expect(relaunched.selected?.api == nil)
    for job in store.jobs { job.connect(nil) }
}

@Test @MainActor func upgradesLegacyProjectsOnlyOnOriginalServer() throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let data = Data(
        #"[{"project":{"name":"app","path":"job/sandbox/job/app","favorite":true,"branch":"origin/main"},"queue":921}]"#
            .utf8)
    defaults.set(data, forKey: "kimo.projects.v1")
    let unbound = Workspace(demo: false, defaults: defaults, legacyServer: { nil }, loadAccount: { _ in
        Issue.record("缺少服务器信息时不应读取凭据")
        return nil
    })
    #expect(unbound.server == nil && unbound.jobs.isEmpty)
    let original = try JenkinsServer("https://ci.example.org/legacy")
    let store = Workspace(demo: false, defaults: defaults, legacyServer: { original }, loadAccount: { _ in nil })
    #expect(store.server?.address == "https://ci.example.org/legacy")
    #expect(store.selected?.queueID == 921)
    #expect(store.selected?.project.branch == "origin/main")
    #expect(store.selected?.project.favorite == true)
    let job = try #require(store.selected)
    store.remove(job)
    let relaunched = Workspace(demo: false, defaults: defaults, loadAccount: { _ in nil })
    #expect(relaunched.jobs.isEmpty)
}

@Test @MainActor func newJobRequiresExplicitBranchEvenWithMultipleChoices() async throws {
    let job = Job(Project(name: "service", path: "job/service"))
    defer { job.connect(nil) }
    let connection = JenkinsConnection(
        server: Simulator.server, account: Account(username: "demo", token: "")
    ) { req in
        #expect(req.httpMethod == "GET")
        let body =
            req.url?.path.hasSuffix("fillValueItems") == true
            ? #"{"values":[{"value":"main"},{"value":"origin/main"}]}"# : #"{"builds":[]}"#
        return Reply(code: 200, headers: [:], body: Data(body.utf8))
    }
    job.connect(Jenkins(project: job.project, connection: connection))
    for _ in 0..<100 where job.loading { try await Task.sleep(for: .milliseconds(10)) }
    #expect(job.choices == ["main", "origin/main"])
    #expect(!job.canStart)
    job.select("main")
    #expect(job.canStart)
}
