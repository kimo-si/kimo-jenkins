import Foundation
import Testing

@testable import KimoJenkins

@Test func mixedLineEndingsAndPartialEvents() {
    var log = LogBuffer()
    log.append("构建 🚀\r")
    log.append("\nWarning: old image\r\n\r\ner")
    log.append("ror: retry\rFinished: SUCCESS\n")
    #expect(log.lines.count == 5)
    #expect(log.text == "构建 🚀\nWarning: old image\n\nerror: retry\nFinished: SUCCESS\n")
    #expect(log.lines.map(\.kind) == [.normal, .warning, .normal, .error, .success])
    #expect(log.errors.map { (log.text as NSString).substring(with: $0) } == ["error: retry"])
    #expect(log.warnings.count == 1)
    let hits = log.search("retry", filter: true)
    #expect(hits.filtered?.text == "error: retry\n")
    #expect(hits.filtered?.lines.first?.number == 4)
}

@Test @MainActor func searchWithContextAndNavigation() {
    let log = LogSession()
    log.append("🚀 Warn: redis\r\nretry RETRY\r\ntrace\r\nError: retry\r\n")
    log.query = "retry"
    #expect(log.matches.count == 3)
    #expect(log.visible.lines.count == 4)
    #expect(!log.following)
    log.move(-1)
    #expect(log.index == 2)
    #expect(log.target == log.matches.last)
    log.filter = true
    #expect(log.visible.lines.map(\.number) == [2, 4])
    #expect(log.matches.map { (log.visible.text as NSString).substring(with: $0) } == ["retry", "RETRY", "retry"])
    log.append("retrying\n")
    #expect(log.matches.count == 4)
    log.query = ""
    #expect(log.visible.lines.count == 5)
    log.nextIssue(log.visible.errors)
    #expect(log.target == log.source.errors.first)
}

@Test @MainActor func stagesAreDerivedOnlyFromObservedLines() {
    let log = LogSession()
    log.append("Fetching changes from remote\nChecking out origin/main\n开始构建镜像...\n")
    log.append("Copying blob A\nCopying blob B\n开始部署 demo\n开始检查服务状态\n")
    #expect(log.source.stages.map(\.line) == [1, 3, 4, 6, 7])
    log.query = "copying"
    log.filter = true
    log.showStage(6)
    #expect(log.visible.lines.count == 7)
    #expect(log.target == log.visible.lines[5].range)
    log.reset()
    #expect(log.visible.lines.isEmpty)
    #expect(log.source.stages.isEmpty)
    #expect(log.following)
}

@Test @MainActor func minimapJumpClampsAndPausesFollowing() {
    let log = LogSession()
    log.append("line 1\nline 2\nerror: failed\nline 4\n")
    #expect(log.following)
    log.jumpToVisibleLine(2)
    #expect(!log.following)
    #expect(log.target == log.visible.lines[2].range)
    log.jumpToVisibleLine(999)
    #expect(log.target == log.visible.lines.last?.range)
    log.jumpToVisibleLine(-5)
    #expect(log.target == log.visible.lines.first?.range)
}

@Test func demoHistoryIncludesContext() async throws {
    let simulator = Simulator()
    let api = Jenkins(
        project: Simulator.projects[0], connection: JenkinsConnection(server: Simulator.server, account: Account(username: "demo", token: ""),
        send: { try await simulator.reply($0) }))
    let builds = try await api.history()
    #expect(builds.first?.author == "本地演示")
    #expect(builds.first?.commit == "优化服务启动时的配置加载")
    #expect(builds.count(where: { $0.status == "SUCCESS" }) == 3)
}

@Test @MainActor func issueFiltersAndFoldedLinesPreserveLocations() {
    let log = LogSession()
    log.append("start\nChecking out HEAD\nnoise\nWarning: transient\nerror: retry\nFinished: SUCCESS\n")
    log.scope = .summary
    #expect(log.visible.lines.map(\.number) == [2, 4, 5, 6])
    log.scope = .warnings
    #expect(log.visible.text == "Warning: transient\n")
    log.scope = .errors
    log.append("🚀 ERROR: retry\n")
    #expect(log.visible.lines.map(\.number) == [5, 7])
    #expect(log.visible.errors.count == 2)
    log.query = "retry"
    log.move(1)
    let unchanged = log.query
    log.query = unchanged
    #expect(log.index == 1)
    #expect(log.matches.map { (log.visible.text as NSString).substring(with: $0) } == ["retry", "retry"])
    log.showStage(2)
    #expect(log.scope == .all)
    #expect(log.target == log.source.lines[1].range)
}

@Test @MainActor func branchRefreshDoesNotReloadHistoryOrBuild() async throws {
    let job = Job(Simulator.projects[0])
    job.api = Jenkins(
        project: Simulator.projects[0], connection: JenkinsConnection(server: Simulator.server, account: Account(username: "demo", token: ""),
        send: { request in
            #expect(request.httpMethod == "GET")
            #expect(request.url?.path.hasSuffix("fillValueItems") == true)
            return Reply(code: 200, headers: [:], body: Data(#"{"values":[{"value":"origin/new"}]}"#.utf8))
        }))
    job.choices = ["origin/old"]
    job.select("origin/old")
    job.refreshBranches()
    #expect(!job.canStart)
    for _ in 0..<100 where job.loading { try await Task.sleep(for: .milliseconds(10)) }
    #expect(job.choices == ["origin/new"])
    #expect(!job.canStart)
    #expect(job.startBlocker == "原分支不可用，请重新选择")
}

@Test @MainActor func sidebarKeepsHistoryButExplicitLogNavigationResetsIt() {
    let store = Workspace(demo: true)
    defer { for job in store.jobs { job.connect(nil) } }
    store.showingHistory = true
    store.selection = store.jobs[2].id
    #expect(store.showingHistory)
    store.focus(store.jobs[2])
    #expect(!store.showingHistory)
    #expect(store.selected === store.jobs[2])
}

@Test @MainActor func switchingProjectsReusesOnlyTheMatchingCompletedLog() async throws {
    let simulator = Simulator()
    let api = Jenkins(
        project: Simulator.projects[0], connection: JenkinsConnection(server: Simulator.server, account: Account(username: "demo", token: ""),
        send: { try await simulator.reply($0) }))
    let job = Job(api.project)
    job.api = api
    defer { job.connect(nil) }
    job.builds = try await api.history()
    let current = try #require(job.current)
    var buffer = LogBuffer()
    buffer.append("Checking out origin/main\nFinished: SUCCESS\n")
    job.rememberLog(buffer, for: current)
    let restored = LogSession()
    restored.reset(to: try #require(job.savedLog(for: current)))
    #expect(restored.visible.text == buffer.text)
    #expect(restored.source.stages.first?.id == "拉取代码")
    #expect(job.savedLog(for: job.builds[1]) == nil)
    #expect(Job(Simulator.projects[2]).savedLog(for: current) == nil)
    job.refresh()
    #expect(job.savedLog(for: current) == nil)
    job.rememberLog(buffer, for: current)
    job.connect(nil)
    #expect(job.savedLog(for: current) == nil)
}
