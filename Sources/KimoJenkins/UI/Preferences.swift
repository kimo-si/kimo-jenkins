import SwiftUI

struct Preferences: View {
    let store: Workspace
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabNS
    @State private var tab: Tab = .connection
    @State private var address = ""
    @State private var confirmHTTP = false
    @State private var username = ""
    @State private var token = ""
    @State private var busy = false
    @State private var error: String?
    @State private var confirm = false
    @State private var shakeCount: CGFloat = 0
    @State private var hoveredTheme: TerminalTheme?
    @FocusState private var fieldFocus: Field?

    @AppStorage("kimo.appearance") private var appearanceRaw = AppAppearance.system.rawValue
    @AppStorage("kimo.terminalTheme") private var terminalThemeRaw = TerminalTheme.midnight.rawValue
    @AppStorage("kimo.lineNumbers") private var numbers = true
    @AppStorage("kimo.wrap") private var wrap = true
    @AppStorage("kimo.showInDock") private var showInDock = false

    private enum Field { case address, username, token }

    private enum Tab: String, CaseIterable {
        case connection = "连接与账号"
        case appearance = "外观与终端"
        case mcp = "MCP 服务"
    }

    var body: some View {
        FormSheet(title: "设置") {
            // Segmented tab switcher
            HStack(spacing: 3) {
                ForEach(Tab.allCases, id: \.self) { item in
                    let active = tab == item
                    Button {
                        KimoHaptics.tap()
                        withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
                            tab = item
                        }
                    } label: {
                        Text(item.rawValue)
                            .font(.system(size: 13, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? KimoColor.segmentActiveText : KimoColor.sub)
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .contentShape(.rect)
                            .background {
                                if active {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(KimoColor.segmentActive)
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .strokeBorder(KimoColor.line, lineWidth: 1)
                                        }
                                        .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                                        .matchedGeometryEffect(id: "prefTab", in: tabNS)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(KimoColor.inset, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(KimoColor.line, lineWidth: 1)
            }

            Group {
                if tab == .connection {
                    connectionSection
                        .transition(.opacity)
                } else if tab == .mcp {
                    MCPSettings(store: store, mcp: store.mcp)
                        .transition(.opacity)
                } else {
                    appearanceSection
                        .transition(.opacity)
                }
            }
            .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: tab)
        } actions: {
            if tab == .connection {
                if store.account != nil && !store.demo {
                    Button {
                        confirm = true
                    } label: {
                        Text("断开连接")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .buttonStyle(KimoGhostButtonStyle(tint: KimoColor.red, hoverTint: KimoColor.red, height: 32, horizontalPadding: 8))
                    .alert("从钥匙串移除账号？", isPresented: $confirm) {
                        Button("移除", role: .destructive) { save(nil) }
                        Button("取消", role: .cancel) {}
                    } message: {
                        Text("将删除 \(store.server?.address ?? "") 的本机凭证。服务器上的构建会继续运行。")
                    }
                }
                Spacer()
                if busy {
                    KimoArcSpinner(color: KimoColor.blue, size: 15, lineWidth: 2)
                }
                Button("取消") { dismiss() }
                    .buttonStyle(KimoSecondaryButtonStyle(height: 33, horizontalPadding: 14))
                    .keyboardShortcut(.cancelAction)
                Button("验证并保存") {
                    if (try? JenkinsServer(address))?.isHTTP == true {
                        confirmHTTP = true
                    } else {
                        verify()
                    }
                }
                .alert("通过未加密的 HTTP 连接？", isPresented: $confirmHTTP) {
                    Button("继续连接", role: .destructive) { verify() }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("用户名和 API Token 将以明文传输到 \(address)。请优先使用 HTTPS，仅在可信网络中继续。")
                }
                .buttonStyle(KimoPrimaryButtonStyle(height: 33, horizontalPadding: 14))
                .keyboardShortcut(.defaultAction)
                .disabled(
                    store.demo || address.isEmpty || username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || username.contains(":") || token.isEmpty)
            } else {
                Spacer()
                Button("完成") { dismiss() }
                    .buttonStyle(KimoPrimaryButtonStyle(height: 33, horizontalPadding: 16))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .disabled(busy)
        .interactiveDismissDisabled(busy)
        .onAppear {
            address = store.server?.address ?? ""
            username = store.account?.username ?? ""
            if address.isEmpty { fieldFocus = .address }
            if store.demo { tab = .appearance }
        }
    }

    private var connectionSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            VStack(alignment: .leading, spacing: 11) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Jenkins 服务器地址")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KimoColor.fg)
                    TextField("https://ci.example.com:8443/jenkins", text: $address)
                        .accessibilityLabel("Jenkins 服务器地址")
                        .kimoFormInput(focused: fieldFocus == .address)
                        .focused($fieldFocus, equals: .address)
                        .disabled(store.demo)
                        .onChange(of: address) {
                            token = ""
                            error = nil
                        }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("用户名")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KimoColor.fg)
                    TextField("Jenkins 用户名", text: $username)
                        .kimoFormInput(focused: fieldFocus == .username)
                        .focused($fieldFocus, equals: .username)
                        .disabled(store.demo)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("API Token")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KimoColor.fg)
                    SecureField("输入个人 API Token", text: $token)
                        .kimoFormInput(focused: fieldFocus == .token)
                        .focused($fieldFocus, equals: .token)
                        .disabled(store.demo)
                }
            }
            .modifier(ShakeEffect(animatableData: shakeCount))

            Group {
                if let error {
                    Text(error).foregroundStyle(KimoColor.red).help(error)
                } else {
                    Text(connectionHint)
                        .foregroundStyle(KimoColor.dim)
                }
            }
            .font(.system(size: 12.5))
            .lineLimit(2, reservesSpace: true)

            Rectangle()
                .fill(KimoColor.line)
                .frame(height: 1)

            HStack {
                Text("自己发起的构建结束时通知我")
                    .font(.system(size: 13.5))
                    .foregroundStyle(KimoColor.fg)
                Spacer()
                Toggle(
                    "",
                    isOn: Binding(
                        get: { store.notifications },
                        set: { value in
                            Task {
                                do { try await store.notify(value) } catch { self.error = error.localizedDescription }
                            }
                        })
                )
                .labelsHidden()
                .toggleStyle(KimoSwitchToggleStyle())
                .disabled(store.demo)
            }
        }
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("主窗口外观")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(KimoColor.fg)

                HStack(spacing: 3) {
                    ForEach(AppAppearance.allCases) { item in
                        let selected = appearanceRaw == item.rawValue
                        Button {
                            KimoHaptics.tap()
                            withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
                                appearanceRaw = item.rawValue
                            }
                        } label: {
                            Text(item.title)
                                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? KimoColor.segmentActiveText : KimoColor.sub)
                                .frame(maxWidth: .infinity)
                                .frame(height: 30)
                                .contentShape(.rect)
                                .background {
                                    if selected {
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(KimoColor.segmentActive)
                                            .overlay {
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .strokeBorder(KimoColor.line, lineWidth: 1)
                                            }
                                            .matchedGeometryEffect(id: "appearanceMode", in: tabNS)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(KimoColor.inset, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(KimoColor.line, lineWidth: 1)
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                Text("日志终端配色")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(KimoColor.fg)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5),
                    spacing: 8
                ) {
                    ForEach(TerminalTheme.allCases) { item in
                        let selected = terminalThemeRaw == item.rawValue
                        let hovered = hoveredTheme == item
                        Button {
                            KimoHaptics.tap()
                            withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
                                terminalThemeRaw = item.rawValue
                            }
                        } label: {
                            VStack(spacing: 6) {
                                GeometryReader { geo in
                                    let w = max(12, geo.size.width)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Capsule().fill(item.swatchAccent).frame(width: w * 0.60, height: 3)
                                        Capsule().fill(item.swatchNormal).frame(width: w * 0.96, height: 3)
                                        Capsule().fill(item.swatchWarning).frame(width: w * 0.72, height: 3)
                                        Capsule().fill(item.swatchSuccess).frame(width: w * 0.42, height: 3)
                                    }
                                }
                                .frame(height: 24)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 8)
                                .background(item.background, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(item.isLight ? Color.black.opacity(0.10) : Color.white.opacity(0.08), lineWidth: 0.75)
                                }

                                Text(item.title)
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? KimoColor.blue : (hovered ? KimoColor.fg : KimoColor.sub))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .padding(4)
                            .background(
                                selected ? KimoColor.select.opacity(0.55) : (hovered ? KimoColor.hover : .clear),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(selected ? KimoColor.blue : (hovered ? KimoColor.stroke : .clear), lineWidth: selected ? 1.75 : 1)
                            }
                            .offset(y: hovered && !reduceMotion ? -1.5 : 0)
                            .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: hovered)
                        }
                        .buttonStyle(PressScaleStyle(scale: 0.96))
                        .onHover { inside in
                            hoveredTheme = inside ? item : (hoveredTheme == item ? nil : hoveredTheme)
                        }
                    }
                }
            }

            Rectangle()
                .fill(KimoColor.line)
                .frame(height: 1)

            VStack(spacing: 13) {
                HStack {
                    Text("显示行号")
                        .font(.system(size: 13.5))
                        .foregroundStyle(KimoColor.fg)
                    Spacer()
                    Toggle("", isOn: $numbers)
                        .labelsHidden()
                        .toggleStyle(KimoSwitchToggleStyle())
                }

                HStack {
                    Text("自动换行")
                        .font(.system(size: 13.5))
                        .foregroundStyle(KimoColor.fg)
                    Spacer()
                    Toggle("", isOn: $wrap)
                        .labelsHidden()
                        .toggleStyle(KimoSwitchToggleStyle())
                }

                HStack {
                    Text("在程序坞中显示图标")
                        .font(.system(size: 13.5))
                        .foregroundStyle(KimoColor.fg)
                    Spacer()
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { showInDock },
                            set: { value in
                                showInDock = value
                                AppDelegate.applyDockPolicy(value)
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(KimoSwitchToggleStyle())
                }
            }
        }
    }

    private var connectionHint: String {
        if store.demo { return "离线演示不会连接服务器。请退出演示后设置 Jenkins 地址。" }
        if let server = store.server, (try? JenkinsServer(address)) != server {
            return "切换服务器需重新输入令牌。原服务器的项目和账号将单独保留。"
        }
        return "填写 Jenkins 首页地址，保留端口和部署路径。验证通过后，账号与令牌保存在本机钥匙串中。"
    }

    private func verify() {
        save(Account(username: username.trimmingCharacters(in: .whitespacesAndNewlines), token: token))
    }

    private func save(_ account: Account?) {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await store.configure(account, address: address)
                KimoHaptics.action()
                dismiss()
            } catch {
                self.error = error.localizedDescription
                KimoHaptics.action()
                if !reduceMotion {
                    withAnimation(.easeInOut(duration: 0.36)) {
                        shakeCount += 1
                    }
                }
            }
        }
    }
}
