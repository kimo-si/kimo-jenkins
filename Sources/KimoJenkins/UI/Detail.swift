import SwiftUI

struct Detail: View {
    let job: Job
    let demo: Bool
    @Binding var history: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabs
    @State private var previous: Build?
    @State private var searching = false
    @State private var log = LogSession()
    @State private var logError: String?
    @State private var showWaiting = false
    @State private var retry = UUID()
    @State private var copied = false
    @State private var optionsHovering = false
    @State private var refreshSpin = 0.0
    @State private var toastText: String?
    @State private var toastTask: Task<Void, Never>?
    @AppStorage("kimo.wrap") private var wrap = true
    @AppStorage("kimo.lineNumbers") private var numbers = true
    @AppStorage("kimo.terminalTheme") private var terminalThemeRaw = TerminalTheme.midnight.rawValue
    @FocusState private var focused: Bool

    private var run: Build? { previous ?? job.current }
    private var theme: TerminalTheme { TerminalTheme(rawValue: terminalThemeRaw) ?? .midnight }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let failure = job.error ?? logError {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 13.5))
                        .foregroundStyle(KimoColor.red)
                    Text(failure)
                        .font(.system(size: 13))
                        .foregroundStyle(KimoColor.red)
                        .lineLimit(3)
                    Spacer()
                    Button("重试") {
                        KimoHaptics.tap()
                        job.refresh()
                        retry = UUID()
                    }
                    .buttonStyle(KimoSecondaryButtonStyle(height: 26, horizontalPadding: 10))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .kimoPanel(cornerRadius: 10, accent: KimoColor.red)
                .padding(.bottom, 10)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            BuildSummary(job: job, run: run, historical: previous != nil, demo: demo, log: log) {
                withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
                    previous = nil
                    history = false
                }
            } jump: { line in
                withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
                    history = false
                }
                log.showStage(line)
            }

            if let message = job.message, run != nil {
                Text(message)
                    .font(.system(size: 12.5))
                    .lineLimit(2)
                    .foregroundStyle(KimoColor.sub)
                    .padding(.top, 8)
            }

            toolbar

            ZStack {
                VStack(spacing: 0) {
                    ZStack {
                        Terminal(log: log, wrap: wrap, numbers: numbers, theme: theme)
                            .opacity(log.source.lines.isEmpty ? 0 : 1)
                            .animation(.easeOut(duration: 0.14), value: log.source.lines.isEmpty)

                        if log.visible.lines.isEmpty && (showWaiting || !log.source.lines.isEmpty) {
                            VStack(spacing: 8) {
                                Image(systemName: log.source.lines.isEmpty ? "terminal" : "line.3.horizontal.decrease.circle")
                                    .font(.system(size: 20, weight: .light))
                                    .foregroundStyle(theme.emptyTextColor.opacity(0.65))
                                Text(emptyMessage)
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundStyle(theme.emptyTextColor)
                            }
                        }

                        // Floating search bar — zero layout shift
                        if searching {
                            VStack {
                                HStack {
                                    Spacer()
                                    floatingSearchBar
                                }
                                Spacer()
                            }
                            .padding(10)
                            .transition(
                                .asymmetric(
                                    insertion: .scale(scale: 0.96, anchor: .topTrailing)
                                        .combined(with: .offset(y: -4))
                                        .combined(with: .opacity),
                                    removal: .scale(scale: 0.97, anchor: .topTrailing).combined(with: .opacity)
                                )
                            )
                        }

                        // Floating "Jump to Bottom" capsule when paused
                        if !log.following && !log.visible.lines.isEmpty {
                            VStack {
                                Spacer()
                                Button {
                                    KimoHaptics.tap()
                                    log.following = true
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "arrow.down.to.line.compact")
                                            .font(.system(size: 11.5, weight: .bold))
                                        Text(job.busy ? "有新输出 · 回到底部" : "回到底部")
                                            .font(.system(size: 12.5, weight: .semibold))
                                    }
                                    .foregroundStyle(KimoColor.fg)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 7)
                                    .background {
                                        Capsule().fill(KimoColor.sheetGradient)
                                    }
                                    .overlay {
                                        Capsule().strokeBorder(KimoColor.edge, lineWidth: 1)
                                    }
                                    .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
                                }
                                .buttonStyle(PressScaleStyle(scale: 0.95))
                                .padding(.bottom, 12)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                    }
                    .background(theme.background)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(KimoColor.stroke, lineWidth: 1)
                    }
                    .animation(KimoMotion.resolve(KimoMotion.panel, reduceMotion: reduceMotion), value: searching)
                    .animation(KimoMotion.resolve(KimoMotion.panel, reduceMotion: reduceMotion), value: log.following)

                    footer
                        .opacity(showWaiting || !log.source.lines.isEmpty ? 1 : 0)
                }
                .tabVisibility(!history)

                BuildHistory(builds: job.builds, active: history) { build in
                    KimoHaptics.tap()
                    withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
                        previous = build.finished && build.number != job.current?.number ? build : nil
                        history = false
                    }
                }
                .tabVisibility(history)
            }
            .overlay(alignment: .bottom) {
                if let toastText {
                    KimoToast(message: toastText)
                        .padding(.bottom, 48)
                        .transition(.move(edge: .bottom).combined(with: .scale(scale: 0.94)).combined(with: .opacity))
                }
            }
            .animation(KimoMotion.resolve(KimoMotion.panel, reduceMotion: reduceMotion), value: toastText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task(id: "\(run?.number ?? -1)-\(retry)") { await stream() }
        .task(id: log.source.lines.isEmpty) {
            showWaiting = false
            guard log.source.lines.isEmpty else { return }
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            if log.source.lines.isEmpty { showWaiting = true }
        }
        .onDisappear { toastTask?.cancel() }
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        toastText = message
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1800))
            guard !Task.isCancelled else { return }
            toastText = nil
        }
    }

    private var emptyMessage: String {
        if !log.source.lines.isEmpty { return "没有匹配的日志" }
        if job.loading { return "正在读取…" }
        return run == nil && !job.busy ? "暂无记录，选择分支后即可构建" : "等待日志输出…"
    }

    private var toolbar: some View {
        HStack(spacing: 22) {
            HStack(spacing: 22) {
                tab("构建日志", symbol: "terminal", isHistory: false)
                tab("构建历史", symbol: "clock.arrow.circlepath", isHistory: true)
            }
            .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: history)

            Spacer()

            HStack(spacing: 5) {
                HStack(spacing: 4) {
                    Button {
                        KimoHaptics.tap()
                        if searching {
                            focused = true
                        } else {
                            withAnimation(KimoMotion.resolve(KimoMotion.panel, reduceMotion: reduceMotion)) {
                                searching = true
                            }
                        }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 14, weight: .medium))
                    }
                    .buttonStyle(KimoIconButtonStyle(active: searching))
                    .keyboardShortcut("f")
                    .accessibilityLabel("搜索日志")
                    .help("搜索日志 ⌘F")

                    Button {
                        KimoHaptics.tap()
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(log.visible.text, forType: .string)
                        copied = true
                        showToast("已复制当前显示的日志")
                    } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(copied ? KimoColor.green : KimoColor.sub)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(KimoIconButtonStyle())
                    .accessibilityLabel("复制日志")
                    .disabled(log.visible.text.isEmpty)
                    .help("复制当前显示的日志")
                    .task(id: copied) {
                        if copied {
                            try? await Task.sleep(for: .seconds(1.6))
                            copied = false
                        }
                    }

                    Menu {
                        Picker("显示范围", selection: $log.scope) {
                            ForEach(LogBuffer.Scope.allCases, id: \.self) { scope in
                                Text(scope.rawValue).tag(scope)
                            }
                        }.pickerStyle(.inline)
                        Divider()
                        Picker("终端主题", selection: $terminalThemeRaw) {
                            ForEach(TerminalTheme.allCases) { item in
                                Text(item.title).tag(item.rawValue)
                            }
                        }
                        Divider()
                        Toggle("显示行号", isOn: $numbers)
                        Toggle("自动换行", isOn: $wrap)
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(optionsHovering ? KimoColor.fg : KimoColor.sub)
                            .frame(width: 29, height: 29)
                            .background(
                                optionsHovering ? KimoColor.hover : .clear,
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: optionsHovering)
                    }
                    .onHover { optionsHovering = $0 }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .accessibilityLabel("显示选项")
                    .help("显示选项与终端主题")

                    KimoSeparator(height: 16)
                        .padding(.horizontal, 4)
                }
                .tabVisibility(!history)

                Button {
                    KimoHaptics.tap()
                    if !reduceMotion {
                        withAnimation(.easeInOut(duration: 0.45)) {
                            refreshSpin += 360
                        }
                    }
                    job.refresh()
                    retry = UUID()
                    showToast(demo ? "已刷新演示项目" : "正在刷新项目…")
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13.5, weight: .medium))
                        .rotationEffect(.degrees(refreshSpin))
                }
                .buttonStyle(KimoIconButtonStyle())
                .accessibilityLabel("刷新项目")
                .disabled(job.busy || job.loading)
                .help("刷新分支和构建历史")
            }
        }
        .frame(height: 52)
    }

    private var floatingSearchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(KimoColor.dim)

            TextField("查找日志", text: $log.query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(KimoColor.fg)
                .padding(.horizontal, 8)
                .frame(width: 174, height: 27)
                .background(KimoColor.inset, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(focused ? KimoColor.blue : KimoColor.stroke, lineWidth: focused ? 1.25 : 1)
                }
                .focused($focused)
                .task {
                    await Task.yield()
                    focused = true
                }
                .onSubmit { log.move(1) }
                .onKeyPress(.upArrow) {
                    log.move(-1)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    log.move(1)
                    return .handled
                }
                .onExitCommand(perform: closeSearch)

            Text(log.matches.isEmpty ? "0 / 0" : "\(log.index + 1) / \(log.matches.count)")
                .font(.system(size: 12).monospacedDigit())
                .contentTransition(.numericText())
                .foregroundStyle(KimoColor.dim)
                .frame(minWidth: 38, alignment: .trailing)

            HStack(spacing: 2) {
                Button {
                    KimoHaptics.tap()
                    log.move(-1)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .buttonStyle(KimoIconButtonStyle(size: 26))
                .accessibilityLabel("上一处")
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(log.matches.isEmpty)

                Button {
                    KimoHaptics.tap()
                    log.move(1)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .buttonStyle(KimoIconButtonStyle(size: 26))
                .accessibilityLabel("下一处")
                .keyboardShortcut("g")
                .disabled(log.matches.isEmpty)
            }

            Toggle("仅匹配", isOn: $log.filter)
                .toggleStyle(.checkbox)
                .font(.system(size: 12.5))
                .foregroundStyle(KimoColor.sub)

            Button {
                closeSearch()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .buttonStyle(KimoIconButtonStyle(size: 26))
            .accessibilityLabel("关闭搜索")
        }
        .padding(.horizontal, 10)
        .frame(height: 42)
        .background(KimoColor.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(KimoColor.stroke, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
    }

    private func closeSearch() {
        withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
            searching = false
        }
        log.query = ""
        log.filter = false
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text("\(log.visible.lines.count) 行")
                .font(.system(size: 12.5).monospacedDigit())
                .contentTransition(.numericText())
                .foregroundStyle(KimoColor.dim)

            if log.scope != .all {
                Button {
                    KimoHaptics.tap()
                    log.scope = .all
                } label: {
                    HStack(spacing: 4) {
                        Text(log.scope.rawValue)
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .font(.system(size: 12.5, weight: .medium))
                }
                .buttonStyle(KimoGhostButtonStyle(tint: KimoColor.blue, hoverTint: KimoColor.blue, height: 26, horizontalPadding: 6))
                .help("恢复全部日志")
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }

            if !log.visible.errors.isEmpty {
                Button {
                    KimoHaptics.tap()
                    log.nextIssue(log.visible.errors)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 13, weight: .medium))
                        Text("\(log.visible.errors.count) 错误")
                            .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                            .contentTransition(.numericText())
                    }
                }
                .buttonStyle(KimoGhostButtonStyle(tint: KimoColor.red, hoverTint: KimoColor.red, height: 26, horizontalPadding: 6))
                .help("跳到下一条错误日志")
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }

            if !log.visible.warnings.isEmpty {
                Button {
                    KimoHaptics.tap()
                    log.nextIssue(log.visible.warnings)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 12.5, weight: .medium))
                        Text("\(log.visible.warnings.count) 警告")
                            .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                            .contentTransition(.numericText())
                    }
                }
                .buttonStyle(KimoGhostButtonStyle(tint: KimoColor.amber, hoverTint: KimoColor.amber, height: 26, horizontalPadding: 6))
                .help("跳到下一条警告日志")
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }

            Spacer()

            Button {
                KimoHaptics.tap()
                log.following.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: log.following ? "checkmark.circle" : "arrow.down.to.line")
                        .font(.system(size: 13, weight: .medium))
                        .contentTransition(.symbolEffect(.replace))
                    Text(log.following ? "自动跟随" : "回到底部")
                        .font(.system(size: 12.5, weight: .medium))
                }
            }
            .buttonStyle(
                KimoGhostButtonStyle(
                    tint: log.following ? KimoColor.blue : KimoColor.sub,
                    hoverTint: log.following ? KimoColor.blue : KimoColor.fg,
                    height: 26,
                    horizontalPadding: 6
                )
            )
        }
        .frame(height: 42)
        .animation(KimoMotion.resolve(KimoMotion.quick, reduceMotion: reduceMotion), value: log.visible.errors.count)
        .animation(KimoMotion.resolve(KimoMotion.quick, reduceMotion: reduceMotion), value: log.visible.warnings.count)
        .animation(KimoMotion.resolve(KimoMotion.quick, reduceMotion: reduceMotion), value: log.scope)
    }

    private func tab(_ title: String, symbol: String, isHistory: Bool) -> some View {
        let active = history == isHistory
        return Button {
            if history != isHistory { KimoHaptics.tap() }
            history = isHistory
        } label: {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 13.5, weight: .medium))
                Text(title)
                    .font(.system(size: 14, weight: active ? .semibold : .medium))
            }
            .foregroundStyle(active ? KimoColor.blue : KimoColor.dim)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .overlay(alignment: .bottom) {
                if active {
                    Capsule()
                        .fill(KimoColor.blue)
                        .frame(height: 2)
                        .padding(.bottom, 7)
                        .matchedGeometryEffect(id: "tab", in: tabs)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func stream() async {
        logError = nil
        guard let build = run, let client = job.api else {
            log.reset()
            return
        }
        if let saved = job.savedLog(for: build) {
            log.reset(to: saved)
            return
        }
        log.reset()
        let n = build.number
        var offset = 0
        while !Task.isCancelled {
            let ended = run?.finished == true
            do {
                let chunk = try await client.log(n, from: offset)
                guard !Task.isCancelled, run?.number == n else { return }
                logError = nil
                if chunk.next < offset { log.reset() }
                if chunk.next != offset { log.append(chunk.text) }
                offset = chunk.next
                if ended && !chunk.more {
                    if let completed = run { job.rememberLog(log.source, for: completed) }
                    return
                }
            } catch {
                guard !Task.isCancelled else { return }
                logError = "日志读取失败 · \(error.localizedDescription)"
                if ended { return }
            }
            try? await Task.sleep(for: .seconds(logError == nil ? 2 : 6))
        }
    }
}

private extension View {
    // Fade the outgoing text first so dense log lines and history rows don't double up.
    func tabVisibility(_ visible: Bool) -> some View {
        let fade = visible ? Animation.easeIn(duration: 0.16) : .easeOut(duration: 0.12)
        return self
            .animation(fade) { $0.opacity(visible ? 1 : 0) }
            .allowsHitTesting(visible)
            .accessibilityElement(children: .contain)
            .accessibilityHidden(!visible)
            .disabled(!visible)
    }
}
