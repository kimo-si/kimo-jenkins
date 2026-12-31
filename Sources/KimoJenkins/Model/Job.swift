import Foundation
import Observation

@Observable @MainActor
final class Job: Identifiable {
    nonisolated let id: String
    var project: Project
    var api: Jenkins?
    var choices: [String] = []
    var builds: [Build] = []
    var busy = false
    var loading = false
    var message: String?
    var error: String?
    var queueID: Int?
    var number: Int?
    var stopping = false
    private(set) var pendingBranch: String?
    var displayBranch: String { current?.branch ?? pendingBranch ?? project.branch }
    @ObservationIgnored private var submission: Task<Int, Error>?
    @ObservationIgnored private var stopRequest: Task<Void, Error>?
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored var onFinish: (Build) -> Void = { _ in }
    @ObservationIgnored private var monitor: Task<Void, Never>?
    @ObservationIgnored private var loader: Task<Void, Never>?
    @ObservationIgnored private var lastLog: (number: Int, timestamp: Double, buffer: LogBuffer)?

    // Keep only a small, completed log for quick sidebar round trips. Never persist it.
    func rememberLog(_ buffer: LogBuffer, for run: Build) {
        guard run.finished, run.number == current?.number, run.timestamp == current?.timestamp,
            !buffer.lines.isEmpty, buffer.lines.count <= 5000, buffer.text.utf8.count <= 512 * 1024
        else { return }
        lastLog = (run.number, run.timestamp, buffer)
    }

    func savedLog(for run: Build) -> LogBuffer? {
        guard run.finished, let lastLog, lastLog.number == run.number, lastLog.timestamp == run.timestamp
        else { return nil }
        return lastLog.buffer
    }

    init(_ p: Project) {
        project = p
        id = p.id
    }
    var current: Build? {
        if let number { return builds.first { $0.number == number } }
        return busy ? nil : builds.first
    }
    var startBlocker: String? { blocker(for: project.branch) }

    func blocker(for branch: String) -> String? {
        if busy { return "项目正在构建" }
        if loading { return "正在更新项目信息" }
        if let error { return error }
        if api == nil { return "请先连接 Jenkins" }
        if !choices.contains(branch) { return branch.isEmpty ? "请先选择分支" : "原分支不可用，请重新选择" }
        return nil
    }
    var canStart: Bool { startBlocker == nil }

    func select(_ branch: String) {
        guard !busy, choices.contains(branch) else { return }
        project.branch = branch
        onChange()
    }

    func connect(_ client: Jenkins?) {
        lastLog = nil
        loader?.cancel()
        monitor?.cancel()
        submission?.cancel()
        stopRequest?.cancel()
        pendingBranch = nil
        busy = false
        stopping = false
        loading = false
        message = nil
        error = nil
        choices = []
        builds = []
        api = client
        guard client != nil else { return }
        refresh()
    }

    func refreshBranches() {
        guard let api, !busy, !loading, error == nil else { return }
        loading = true
        loader = Task {
            defer { if !Task.isCancelled { loading = false } }
            do {
                let values = try await api.branches()
                try Task.checkCancellation()
                choices = values
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
            }
        }
    }

    func refresh() {
        guard let api, !loading, !busy else { return }
        lastLog = nil
        loading = true
        error = nil
        loader = Task {
            defer { if !Task.isCancelled { loading = false } }
            async let branches = api.branches()
            do {
                let items = try await api.history()
                try Task.checkCancellation()
                builds = items
                if number == nil && queueID == nil, let active = items.first(where: { !$0.finished }) {
                    number = active.number
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
            }
            do {
                let values = try await branches
                try Task.checkCancellation()
                choices = values
            } catch {
                guard !Task.isCancelled else { return }
                choices = []
                self.error = error.localizedDescription
            }
            if queueID != nil || number != nil { track(api) }
        }
    }

    func start() {
        _ = try? submit(branch: project.branch)
    }

    // Reserve the job synchronously. The job owns submission and polling even if an MCP client disconnects.
    func submit(branch: String) throws -> Task<Int, Error> {
        if let reason = blocker(for: branch) { throw Problem(reason) }
        guard let api else { throw Problem("请先连接 Jenkins") }
        pendingBranch = branch
        busy = true
        message = "正在提交 \(branch)…"
        error = nil
        let request = Task {
            do {
                try Task.checkCancellation()
                let id = try await api.start(branch)
                try Task.checkCancellation()
                queueID = id
                onChange()
                track(api)
                return id
            } catch {
                guard !Task.isCancelled else { throw CancellationError() }
                busy = false
                pendingBranch = nil
                message = nil
                let note = "\(error.localizedDescription) 请先刷新历史确认提交结果。"
                self.error = note
                throw Problem(note)
            }
        }
        submission = request
        return request
    }

    private func track(_ api: Jenkins) {
        busy = true
        monitor = Task { await poll(api) }
    }

    private func poll(_ api: Jenkins) async {
        var failures = 0
        while !Task.isCancelled {
            do {
                if let id = queueID, number == nil {
                    let state = try await api.queue(id)
                    try Task.checkCancellation()
                    switch state {
                    case .cancelled:
                        finish("排队已取消")
                        return
                    case .waiting(let why): message = "排队中 · " + why
                    case .running(let n):
                        number = n
                        message = "正在读取 #\(n)…"
                        onChange()
                    }
                }
                if let number {
                    let run = try await api.build(number)
                    try Task.checkCancellation()
                    if let queueID, let actual = run.queueId, actual != queueID {
                        throw Problem("队列与构建不匹配，已停止跟踪。", status: 409)
                    }
                    message = nil
                    builds.removeAll { $0.number == number }
                    builds.insert(run, at: 0)
                    if run.finished {
                        let owned = queueID != nil
                        finish(nil)
                        if owned { onFinish(run) }
                        return
                    }
                }
                failures = 0
            } catch {
                guard !Task.isCancelled else { return }
                failures += 1
                if let problem = error as? Problem,
                    problem.status == 409 || (problem.status == 404 && failures >= 4)
                {
                    finish(nil)
                    self.error = problem.localizedDescription
                    return
                }
                message = "跟踪中断，正在重试 · \(error.localizedDescription)"
            }
            try? await Task.sleep(for: .seconds(min(15, 2 + failures * 2)))
        }
    }

    private func finish(_ note: String?) {
        busy = false
        message = note
        stopping = false
        pendingBranch = nil
        queueID = nil
        number = nil
        onChange()
    }

    func stop(_ target: Int) {
        _ = try? requestStop(target)
    }

    func requestStop(_ target: Int) throws -> Task<Void, Error> {
        guard let api, busy, number == target, !stopping, current?.building == true else {
            throw Problem("只能停止当前正在跟踪且尚未请求停止的构建。")
        }
        stopping = true
        let request = Task {
            do {
                try Task.checkCancellation()
                try await api.stop(target)
            } catch {
                if !Task.isCancelled, number == target {
                    stopping = false
                    self.error = error.localizedDescription
                }
                throw error
            }
        }
        stopRequest = request
        return request
    }
}
