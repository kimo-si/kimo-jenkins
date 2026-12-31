import Foundation
import MCP

/// An authorized view of the current workspace. Job remains the sole owner of mutations and polling.
@MainActor
struct JenkinsService {
    let store: Workspace
    let access: MCPAccess
    let logs: MCPLog

    func run(_ tool: MCPTool, arguments args: [String: Value], approve: (String) async throws -> Void) async throws
        -> Value
    {
        try tool.validate(args)
        let jobs = store.jobs.filter { access.projects.contains($0.id) }
        if tool == .projects {
            return [
                "projects": .array(
                    jobs.map { job in
                        [
                            "projectId": .string(job.id), "name": .string(job.project.name),
                            "busy": .bool(job.busy), "queueId": job.queueID.map(Value.int) ?? .null,
                            "buildNumber": job.current.map { .int($0.number) } ?? .null,
                            "status": job.current.map { .string($0.status) } ?? .null,
                        ]
                    })
            ]
        }
        guard let job = jobs.first(where: { $0.id == args["projectId"]?.stringValue }), let api = job.api else {
            throw Problem("项目未授权或未连接。请先调用 list_projects。")
        }
        let number = args["buildNumber"]?.intValue ?? 0
        let target = "\(api.connection.server.address)\n\(job.project.name) · \(job.id)"
        switch tool {
        case .projects: throw Problem("无效操作。")
        case .branches:
            let choices = try await api.branches()
            if store.jobs.contains(where: { $0 === job }), job.api?.connection.server == api.connection.server,
                !job.busy, !job.loading
            {
                job.choices = choices
            }
            return ["branches": .array(choices.map(Value.string))]
        case .builds:
            return ["builds": .array(try await api.history().map(summary))]
        case .build:
            return summary(try await api.build(number))
        case .queue:
            guard let id = args["queueId"]?.intValue else { throw Problem("缺少队列编号。") }
            // Queue IDs are server-wide, never query an arbitrary queue outside the allowlist.
            if let build = job.builds.first(where: { $0.queueId == id }) {
                return ["state": "started", "buildNumber": .int(build.number)]
            }
            if job.queueID == id {
                switch try await api.queue(id) {
                case .waiting: return ["state": "waiting"]
                case .running(let n): return ["state": "started", "buildNumber": .int(n)]
                case .cancelled: return ["state": "cancelled"]
                }
            }
            guard let run = try await api.history().first(where: { $0.queueId == id }) else {
                throw Problem("此项目没有对应的队列记录。")
            }
            return ["state": "started", "buildNumber": .int(run.number)]
        case .log, .errors:
            return try await logs.read(
                api, number: number, from: args["fromLine"]?.intValue ?? 1,
                errorsOnly: tool == .errors)
        case .trigger:
            guard let branch = args["branch"]?.stringValue else { throw Problem("缺少分支。") }
            if let reason = job.blocker(for: branch) { throw Problem(reason) }
            try await approve("发起构建\n\(target)\n分支  \(branch)")
            let id = try await job.submit(branch: branch).value
            return ["queueId": .int(id), "branch": .string(branch), "state": "submitted"]
        case .stop:
            guard job.busy, job.number == number, let run = job.current, run.building, !job.stopping else {
                throw Problem("构建未在运行或已请求停止。")
            }
            try await approve(
                "停止构建 #\(number)\n\(target)\n分支  \(run.branch ?? "未知")  ·  触发人  \(run.author ?? "未知")")
            try await job.requestStop(number).value
            return ["buildNumber": .int(number), "state": "stop_requested"]
        }
    }

    // Explicit allowlist: Jenkins actions may contain passwords or arbitrary build parameters.
    private func summary(_ run: Build) -> Value {
        [
            "buildNumber": .int(run.number), "status": .string(run.status),
            "branch": run.branch.map(Value.string) ?? .null, "queueId": run.queueId.map(Value.int) ?? .null,
            "timestampMs": .double(run.timestamp), "durationMs": .double(run.duration),
            "author": run.author.map(Value.string) ?? .null,
        ]
    }
}
