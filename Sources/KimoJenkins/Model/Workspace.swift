import Foundation
import Observation
import UserNotifications

@MainActor @Observable
final class Workspace {
    struct Record: Codable {
        let project: Project
        let queue: Int?
        let number: Int?
    }
    @ObservationIgnored lazy var mcp = MCPController(store: self, defaults: demo ? nil : defaults)
    let demo: Bool
    var jobs = [Job]()
    var selection: String?
    var showingHistory = false
    var selected: Job? { jobs.first { $0.id == selection } ?? jobs.first }
    var account: Account?
    var accountError: String?
    var authorizing = false
    var showSettings = false
    var showAdd = false
    var notifications = false
    var running: [Job] { jobs.filter(\.busy) }
    var focusedLog = UUID()
    private let transport: Transport
    private let defaults: UserDefaults
    private(set) var server: JenkinsServer?
    private static let serverKey = "kimo.server"
    private static let legacyKey = "kimo.projects.v1"

    init(
        demo: Bool, defaults: UserDefaults = .standard, transport: @escaping Transport = Network.send,
        legacyServer: () -> JenkinsServer? = Keychain.legacyServer,
        loadAccount: @MainActor (JenkinsServer) throws -> Account? = Keychain.loadOnLaunch
    ) {
        self.demo = demo
        self.defaults = defaults
        if demo {
            let simulator = Simulator()
            self.transport = { try await simulator.reply($0) }
            server = Simulator.server
            account = Account(username: "本地演示", token: "")
            for p in Simulator.projects { attach(Job(p)) }
        } else {
            self.transport = transport
            notifications = defaults.bool(forKey: "kimo.notify")
            if let saved = defaults.string(forKey: Self.serverKey) {
                server = try? JenkinsServer(saved)
            } else if let data = defaults.data(forKey: Self.legacyKey),
                let original = legacyServer()
            {
                // v1 stored paths without a host. Never attach them to a newly entered server.
                defaults.set(data, forKey: Self.projectKey(original))
                defaults.set(original.address, forKey: Self.serverKey)
                server = original
            }
            if let server {
                do { account = try loadAccount(server) } catch { accountError = error.localizedDescription }
                restoreProjects(on: server)
            }
        }
        selection = jobs.first?.id
    }

    private static func projectKey(_ server: JenkinsServer) -> String {
        "kimo.projects.v2." + server.address
    }

    private func restoreProjects(on server: JenkinsServer) {
        guard let data = defaults.data(forKey: Self.projectKey(server)),
            let records = try? JSONDecoder().decode([Record].self, from: data)
        else { return }
        for record in records {
            let p = record.project
            guard let parsed = try? Project.parse(p.address(on: server), on: server), parsed.path == p.path,
                !jobs.contains(where: { $0.id == p.id })
            else { continue }
            let job = Job(p)
            job.queueID = record.queue
            job.number = record.number
            attach(job)
        }
    }

    func authorizeSavedAccount(
        load: @Sendable (JenkinsServer) async throws -> Account? = { server in
            try await Task.detached { try Keychain.load(server) }.value
        }
    ) async {
        guard !demo, !authorizing, account == nil, let server else { return }
        authorizing = true
        defer { authorizing = false }
        do {
            let saved = try await load(server)
            guard account == nil, self.server == server else { return }
            connect(saved)
        } catch {
            accountError = error.localizedDescription
        }
    }

    func configure(
        _ credentials: Account?, address: String,
        saveAccount: (Account?, JenkinsServer) throws -> Void = Keychain.save
    ) async throws {
        guard !demo, !authorizing else { throw Problem("请先退出演示或等待授权完成。") }
        guard let credentials else {
            guard let server else { return }
            try saveAccount(nil, server)
            mcp.revoke()
            connect(nil)
            return
        }
        let target = try JenkinsServer(address)
        try await JenkinsConnection(server: target, account: credentials, send: transport).verify()
        try Task.checkCancellation()
        try saveAccount(credentials, target)
        if target != server || credentials.username != account?.username { mcp.revoke() }
        if target != server {
            save()
            for job in jobs { job.connect(nil) }
            jobs.removeAll()
            server = target
            defaults.set(target.address, forKey: Self.serverKey)
            connect(credentials)
            restoreProjects(on: target)
            selection = jobs.first?.id
        } else {
            connect(credentials)
        }
    }

    func parseProject(_ input: String, name: String = "") throws -> Project {
        guard let server else { throw Problem("请先在设置中连接 Jenkins。") }
        return try Project.parse(input, on: server, name: name)
    }

    func requestAddProject() {
        if server == nil { showSettings = true } else { showAdd = true }
    }

    private func connect(_ credentials: Account?) {
        showingHistory = false
        account = credentials
        accountError = nil
        for job in jobs { job.connect(client(job.project)) }
        focusedLog = UUID()
    }

    private func client(_ project: Project) -> Jenkins? {
        guard let server, let account else { return nil }
        return Jenkins(project: project, connection: JenkinsConnection(server: server, account: account, send: transport))
    }

    private func attach(_ job: Job) {
        jobs.append(job)
        job.onChange = { [weak self] in self?.save() }
        job.onFinish = { [weak self, weak job] run in
            guard let self, let job, notifications && !demo else { return }
            let content = UNMutableNotificationContent()
            content.title = "\(job.project.name) #\(run.number)"
            content.body = "\(run.branch ?? job.project.branch) · \(run.status)"
            content.sound = .default
            let notice = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(notice) { _ in }
        }
        job.connect(client(job.project))
    }

    func save() {
        guard !demo, let server else { return }
        let records = jobs.map { Record(project: $0.project, queue: $0.queueID, number: $0.number) }
        if let data = try? JSONEncoder().encode(records) { defaults.set(data, forKey: Self.projectKey(server)) }
    }

    func add(_ project: Project) throws {
        guard !jobs.contains(where: { $0.id == project.id }) else { throw Problem("该项目已添加。") }
        attach(Job(project))
        focus(jobs[jobs.count - 1])
        save()
    }

    func remove(_ job: Job) {
        guard !job.busy else { return }
        job.connect(nil)
        mcp.access.projects.remove(job.id)
        jobs.removeAll { $0.id == job.id }
        if selection == job.id { selection = jobs.first?.id }
        save()
    }

    func focus(_ job: Job) {
        showingHistory = false
        selection = job.id
        focusedLog = UUID()
    }

    func start(_ job: Job) {
        focus(job)
        job.start()
    }

    func notify(_ enabled: Bool) async throws {
        if enabled {
            guard try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            else { throw Problem("请在系统设置中允许 Kimo Jenkins 发送通知。") }
        }
        notifications = enabled
        defaults.set(enabled, forKey: "kimo.notify")
    }
}
