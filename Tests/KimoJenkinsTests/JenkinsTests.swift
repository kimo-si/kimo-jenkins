import Foundation
import Testing

@testable import KimoJenkins

private func api(_ send: @escaping Transport) -> Jenkins {
    Jenkins(project: Simulator.projects[0], connection: JenkinsConnection(
        server: Simulator.server, account: Account(username: "fixture", token: UUID().uuidString), send: send))
}

private func json(_ string: String) -> Reply {
    Reply(code: 200, headers: [:], body: Data(string.utf8))
}

@Test func projectURLs() throws {
    let p = try Project.parse(Simulator.server.address + "/view/示例视图/job/sandbox/job/mobile/job/tool/?x=1", on: Simulator.server)
    #expect(p.name == "tool")
    #expect(p.address(on: Simulator.server) == Simulator.server.address + "/job/sandbox/job/mobile/job/tool/")
    for path in [
        "/job/prod/job/service/3/console", "/job/sandbox/job/..", "/job/sandbox/job/%2Ffoo",
        "/job/sandbox/job/a/build", "/job/sandbox/job/", ".other.org/job/sandbox/job/service",
    ] {
        #expect(throws: Problem.self) { try Project.parse(Simulator.server.address + path, on: Simulator.server) }
    }
}

@Test func choicesKeepServerValues() async throws {
    let service = api { req in
        #expect(req.url?.query == "param=branch")
        #expect(req.httpMethod == "GET")
        return json(
            #"{"values":[{"value":"origin/release"},{"value":"origin/main"},{"value":"origin/main"}],"errors":[]}"#
        )
    }
    #expect(try await service.branches() == ["origin/release", "origin/main"])
}

@Test func formSubmission() async throws {
    let service = api { req in
        #expect(req.httpMethod == "POST")
        #expect(req.url?.absoluteString == Simulator.projects[0].address(on: Simulator.server) + "buildWithParameters")
        #expect(req.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Basic ") == true)
        #expect(String(decoding: req.httpBody ?? Data(), as: UTF8.self) == "branch=origin%2Fa%2Bb%26c")
        return Reply(code: 201, headers: ["Location": Simulator.server.address + "/queue/item/9644/"], body: Data())
    }
    #expect(try await service.start("origin/a+b&c") == 9644)
}

@Test func rejectForeignQueueAndLoginRedirect() async {
    let service = api { _ in
        Reply(code: 201, headers: ["Location": "https://other.invalid/queue/item/1/"], body: Data())
    }
    await #expect(throws: Problem.self) { try await service.start("origin/dev") }
    await #expect(throws: Problem.self) {
        try await api { _ in Reply(code: 302, headers: ["Location": "/login"], body: Data()) }.connection.verify()
    }
}

@Test func queueStates() async throws {
    let service = api { r in
        switch r.url?.path {
        case "/queue/item/1/api/json": json(#"{"why":"waiting"}"#)
        case "/queue/item/2/api/json": json(#"{"cancelled":true}"#)
        default: json(#"{"executable":{"number":88}}"#)
        }
    }
    #expect(try await service.queue(1) == .waiting("waiting"))
    #expect(try await service.queue(2) == .cancelled)
    #expect(try await service.queue(3) == .running(88))
}

@Test func expiredQueueMatchesOnlyItsOwnBuild() async throws {
    let service = api { req in
        if req.url?.path.hasPrefix("/queue/") == true { return Reply(code: 404, headers: [:], body: Data()) }
        return json(
            #"{"builds":[{"number":9,"queueId":92,"building":true,"timestamp":0,"duration":0,"estimatedDuration":1},{"number":7,"queueId":84,"building":false,"timestamp":0,"duration":500,"result":"SUCCESS","estimatedDuration":1}]}"#
        )
    }
    #expect(try await service.queue(84) == .running(7))
    await #expect(throws: Problem.self) { try await service.queue(85) }
}

@Test func progressiveLogUsesRawOffset() async throws {
    let service = api { req in
        if req.url?.query == "start=0" {
            return Reply(
                code: 200, headers: ["X-Text-Size": "75850", "X-More-Data": "true"],
                body: Data("\u{1B}[32m成功\u{1B}[0m\n".utf8))
        }
        #expect(req.url?.query == "start=75850")
        return Reply(code: 200, headers: ["X-Text-Size": "75861"], body: Data("Finished\n".utf8))
    }
    let first = try await service.log(3, from: 0)
    #expect(first.more)
    #expect(first.text == "成功\n")
    let tail = try await service.log(3, from: first.next)
    #expect(!tail.more)
    #expect(tail.text == "Finished\n")
}

@Test func progressIsAnEstimate() async throws {
    let service = api { _ in
        json(
            #"{"number":1,"building":true,"timestamp":1000,"duration":0,"estimatedDuration":10000,"actions":[{},{"parameters":[{"name":"flag","value":true},{"name":"branch","value":"origin/dev"}]}]}"#
        )
    }
    let build = try await service.build(1)
    #expect(build.branch == "origin/dev")
    #expect(build.progress(at: Date(timeIntervalSince1970: 6)) == 0.5)
    #expect(build.progress(at: Date(timeIntervalSince1970: 20)) == 0.99)
}

@Test @MainActor func isolatedConcurrentBuilds() async throws {
    let store = Workspace(demo: true)
    let a = store.jobs[0]
    let b = store.jobs[2]
    for _ in 0..<100 where a.loading || b.loading { try await Task.sleep(for: .milliseconds(10)) }
    a.select("origin/dev")
    store.start(a)
    store.start(a)
    store.start(b)
    for _ in 0..<100 where a.current == nil || b.current == nil { try await Task.sleep(for: .milliseconds(10)) }
    #expect(a.current?.branch == "origin/dev")
    #expect(b.current?.branch == "origin/main")
    #expect(a.current?.number == 129)
    #expect(a.current?.queueId != b.current?.queueId)
    #expect(a.busy && b.busy)
    a.stop(129)
    for _ in 0..<60 where a.busy { try await Task.sleep(for: .milliseconds(50)) }
    #expect(a.current?.status == "ABORTED")
    #expect(b.busy)
    for job in store.jobs { job.connect(nil) }
}

@Test @MainActor func missingBranchRequiresAChoice() async throws {
    var project = Simulator.projects[0]
    project.branch = "origin/removed"
    let job = Job(project)
    job.connect(
        api { req in
            #expect(req.httpMethod == "GET")
            if req.url?.path.hasSuffix("fillValueItems") == true {
                return json(#"{"values":[{"value":"origin/main"}]}"#)
            }
            return json(#"{"builds":[]}"#)
        })
    for _ in 0..<100 where job.loading { try await Task.sleep(for: .milliseconds(10)) }
    #expect(!job.canStart)
    job.start()
    #expect(!job.busy)
    job.select("origin/main")
    #expect(job.canStart)
    job.connect(nil)
    #expect(!job.canStart)
}

@Test @MainActor func restoresPendingBuildWithoutResubmission() async throws {
    let job = Job(Simulator.projects[0])
    job.queueID = 911
    job.connect(
        api { req in
            #expect(req.httpMethod == "GET")
            switch req.url?.path {
            case "/queue/item/911/api/json": return json(#"{"executable":{"number":29}}"#)
            case let path where path?.hasSuffix("fillValueItems") == true:
                return json(#"{"values":[{"value":"origin/main"}]}"#)
            case let path where path?.hasSuffix("/29/api/json") == true:
                return json(
                    #"{"number":29,"queueId":911,"building":false,"result":"SUCCESS","timestamp":1,"duration":24,"estimatedDuration":50}"#
                )
            default: return json(#"{"builds":[]}"#)
            }
        })
    for _ in 0..<100 where job.loading || job.busy { try await Task.sleep(for: .milliseconds(10)) }
    #expect(job.current?.number == 29)
    #expect(job.current?.status == "SUCCESS")
    #expect(job.queueID == nil)
}

@Test @MainActor func authorizationCanBeRetriedWithoutReplacingCredentials() async {
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(Simulator.server.address, forKey: "kimo.server")
    let store = Workspace(demo: false, defaults: defaults, loadAccount: { _ in throw Problem("需要授权") })
    #expect(store.account == nil)
    #expect(store.accountError == "需要授权")
    #expect(store.jobs.allSatisfy { $0.api == nil })
    await store.authorizeSavedAccount { _ in throw Problem("已取消") }
    #expect(store.accountError == "已取消")
    #expect(!store.authorizing)
    // No attached jobs, so restoring the account cannot start network requests.
    store.jobs.removeAll()
    await store.authorizeSavedAccount { _ in Account(username: "本地测试", token: "") }
    #expect(store.account?.username == "本地测试")
    #expect(store.accountError == nil)
    #expect(!store.authorizing)
    await store.authorizeSavedAccount { _ in Issue.record("已连接时不应再次请求授权"); return nil }
}

@Test @MainActor func demoNeverRequestsKeychainAccess() async {
    let store = Workspace(demo: true, loadAccount: { _ in Issue.record("演示模式不应读取钥匙串"); return nil })
    defer { for job in store.jobs { job.connect(nil) } }
    await store.authorizeSavedAccount { _ in Issue.record("演示模式不应请求授权"); return nil }
    #expect(store.account?.username == "本地演示")
}
