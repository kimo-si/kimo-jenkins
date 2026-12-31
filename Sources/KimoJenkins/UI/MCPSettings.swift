import SwiftUI

struct MCPSettings: View {
    let store: Workspace
    @Bindable var mcp: MCPController
    @State private var port = ""
    @State private var copied = ""
    @State private var rotate = false
    @State private var showActivity = false
    @State private var confirmAutomatic = false
    @FocusState private var editingPort: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                Circle().fill(mcp.running ? KimoColor.green : KimoColor.muted).frame(width: 8, height: 8)
                Text(mcp.starting ? "正在启动…" : mcp.running ? "本机 MCP 服务已开启" : "启用本机 MCP 服务")
                    .font(.system(size: 14, weight: .semibold))
                if store.demo { Text("演示").foregroundStyle(KimoColor.amber) }
                Spacer()
                Toggle(
                    "",
                    isOn: Binding(
                        get: { mcp.running },
                        set: { enabled in
                            copied = ""
                            if enabled {
                                Task { await mcp.start(port: Int(port) ?? 0) }
                            } else {
                                mcp.stop()
                            }
                        })
                )
                .accessibilityLabel("启用 MCP 服务")
                .toggleStyle(KimoSwitchToggleStyle())
                .disabled(mcp.starting || store.account == nil)
            }
            HStack(spacing: 8) {
                if mcp.running {
                    Text(mcp.url).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                    Spacer()
                    Button("复制地址") { copy(mcp.url, "地址") }
                } else {
                    Text("监听端口")
                    TextField("17890", text: $port)
                        .kimoFormInput(focused: editingPort).focused($editingPort)
                        .frame(width: 88).disabled(mcp.starting)
                        .accessibilityLabel("MCP 监听端口")
                    Text("仅限 127.0.0.1 · Streamable HTTP")
                        .font(.system(size: 12)).foregroundStyle(KimoColor.dim)
                }
            }
            if mcp.running {
                HStack(spacing: 12) {
                    Label("••••••••", systemImage: "key").foregroundStyle(KimoColor.sub)
                    Button("复制令牌") { copy(mcp.token, "令牌") }
                    Button("重新生成") { rotate = true }
                    Spacer()
                    Button("复制 MCP 配置") { copy(configuration, "配置") }
                        .buttonStyle(KimoSecondaryButtonStyle(height: 29, horizontalPadding: 10))
                }
                .alert("重新生成访问令牌？", isPresented: $rotate) {
                    Button("重新生成", role: .destructive) {
                        copied = ""
                        mcp.rotateToken()
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("自动接入的客户端将更新配置。手动接入的客户端需重新复制配置。")
                }
            }
            if let agents = mcp.agents {
                HStack(spacing: 14) {
                    Text("自动接入").fontWeight(.medium)
                    ForEach(MCPAgent.allCases, id: \.self) { agent in
                        Toggle(
                            agent.rawValue,
                            isOn: Binding(
                                get: { agents.selected.contains(agent) },
                                set: { mcp.selectAgent(agent, enabled: $0) }
                            )
                        ).toggleStyle(.checkbox)
                    }
                }
                if !agents.failures.isEmpty {
                    HStack {
                        Text(
                            MCPAgent.allCases.compactMap { agent in
                                agents.failures[agent].map { agent.rawValue + " · " + $0 }
                            }.joined(separator: "，")
                        )
                        .font(.system(size: 12)).foregroundStyle(KimoColor.red)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("重试") { mcp.syncAgents() }
                    }
                }
            }
            if let error = mcp.error {
                Text(error).foregroundStyle(KimoColor.red).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(hint).font(.system(size: 12)).foregroundStyle(KimoColor.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Text(showActivity ? "调用记录" : "访问权限").fontWeight(.semibold)
                Spacer()
                Button(showActivity ? "返回权限" : "调用记录（\(mcp.activity.count)）") { showActivity.toggle() }
                    .buttonStyle(.link)
            }
            ScrollView {
                if showActivity { activity } else { permissions }
            }.frame(height: mcp.agents?.failures.isEmpty == false ? 145 : 183).id(showActivity)
        }
        .font(.system(size: 13))
        .foregroundStyle(KimoColor.fg)
        .onAppear { port = String(mcp.port) }
    }

    private var configuration: String {
        """
        {
          "mcpServers": {
            "kimo-jenkins": {
              "type": "http",
              "url": "\(mcp.url)",
              "headers": { "Authorization": "Bearer \(mcp.token)" }
            }
          }
        }
        """
    }

    private var hint: String {
        if store.account == nil { return "请先连接 Jenkins，再为客户端授权项目。" }
        if !copied.isEmpty { return "\(copied)已复制。配置内含访问令牌，请勿分享或提交到仓库。" }
        if let agents = mcp.agents, !agents.selected.isEmpty {
            if mcp.running {
                if mcp.access.projects.isEmpty {
                    return "已写入 \(agents.registered.count) 个客户端配置。请在下方勾选允许访问的项目。"
                }
                return "已写入 \(agents.registered.count) 个客户端配置。若未显示工具，请刷新或重启客户端。"
            }
            return "开启后将向所选客户端的用户配置写入本机地址和独立令牌。关闭时移除。"
        }
        if store.demo { return "演示设置仅在本次会话生效。配置含访问令牌，请勿分享。" }
        return mcp.running ? "配置含访问令牌，请勿分享。修改权限后请让客户端刷新工具列表。" : "开启后客户端可查询所选项目的分支、构建和队列。退出应用将停止服务。"
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 24) {
                Toggle("读取日志", isOn: $mcp.access.logs)
                Toggle("发起构建", isOn: $mcp.access.trigger)
                Toggle("停止构建", isOn: $mcp.access.stop)
            }
            Toggle(
                "每次发起或停止构建前向我确认",
                isOn: Binding(
                    get: { mcp.access.confirm },
                    set: { if $0 { mcp.access.confirm = true } else { confirmAutomatic = true } }
                )
            )
            .disabled(!mcp.access.trigger && !mcp.access.stop)
            .alert("允许客户端直接执行操作？", isPresented: $confirmAutomatic) {
                Button("允许直接执行", role: .destructive) { mcp.access.confirm = false }
                Button("取消", role: .cancel) {}
            } message: {
                Text("持有令牌的客户端可在授权范围内直接构建或停止任务，可能影响生产环境。")
            }
            if mcp.access.logs {
                Text("日志可能含敏感数据，自动遮盖无法识别所有密钥。").foregroundStyle(KimoColor.amber)
            }
            Divider()
            Text("可访问项目 · 已选 \(mcp.access.projects.count) / \(store.jobs.count)").fontWeight(.medium)
            if store.jobs.isEmpty { Text("请先在主窗口添加项目。").foregroundStyle(KimoColor.dim) }
            ForEach(store.jobs) { job in
                Toggle(
                    isOn: Binding(
                        get: { mcp.access.projects.contains(job.id) },
                        set: { enabled in
                            if enabled {
                                mcp.access.projects.insert(job.id)
                            } else {
                                mcp.access.projects.remove(job.id)
                            }
                        })
                ) {
                    HStack {
                        Text(job.project.name)
                        Spacer()
                        Text(job.id).foregroundStyle(KimoColor.dim).truncationMode(.middle)
                    }.lineLimit(1).help(job.id)
                }
            }
        }
        .toggleStyle(.checkbox)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 12)
        .disabled(store.account == nil)
    }

    private var activity: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("仅保留本次运行最近 50 次调用，不记录参数或日志。").foregroundStyle(KimoColor.dim)
            ForEach(mcp.activity) { entry in
                HStack {
                    Text(entry.date, style: .time).monospacedDigit()
                    Text(entry.tool).font(.system(size: 12, design: .monospaced))
                    Text(entry.project).lineLimit(1)
                    Spacer()
                    Text(entry.success ? "成功" : "失败").foregroundStyle(
                        entry.success ? KimoColor.green : KimoColor.red)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 12)
    }

    private func copy(_ string: String, _ label: String) {
        NSPasteboard.general.clearContents()
        if NSPasteboard.general.setString(string, forType: .string) { copied = label }
    }
}
