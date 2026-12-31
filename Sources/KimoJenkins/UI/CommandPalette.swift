import SwiftUI

struct CommandPalette: View {
    let store: Workspace
    let switchDemo: () -> Void
    let openBranchPicker: () -> Void
    let close: () -> Void

    @AppStorage("kimo.terminalTheme") private var terminalThemeRaw = TerminalTheme.midnight.rawValue
    @AppStorage("kimo.appearance") private var appearanceRaw = AppAppearance.system.rawValue
    @State private var query = ""
    @State private var selectedID: String?
    @State private var hoveredID: String?
    @FocusState private var focused: Bool
    @Namespace private var cursorNS
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Item: Identifiable {
        let id: String
        let group: String
        let title: String
        let detail: String
        let symbol: String
        let tint: Color
        let shortcut: String?
        let job: Job?
        let run: () -> Void
    }

    private var allItems: [Item] {
        var list: [Item] = []

        // 1. Projects
        for job in store.jobs {
            let branch = job.current?.branch ?? (job.project.branch.isEmpty ? "未选分支" : job.project.branch)
            list.append(
                Item(
                    id: "job:\(job.id)",
                    group: "项目",
                    title: job.project.name,
                    detail: branch,
                    symbol: "shippingbox",
                    tint: KimoColor.sub,
                    shortcut: job.canStart ? "⌘↩ 构建" : nil,
                    job: job,
                    run: {
                        store.focus(job)
                        close()
                    }
                )
            )
        }

        // 2. Contextual Actions
        if let current = store.selected, store.account != nil {
            if current.canStart {
                list.append(
                    Item(
                        id: "action:build",
                        group: "快捷操作",
                        title: "立即构建「\(current.project.name)」",
                        detail: current.project.branch,
                        symbol: "play.fill",
                        tint: KimoColor.blue,
                        shortcut: nil,
                        job: nil,
                        run: {
                            store.start(current)
                            close()
                        }
                    )
                )
            }
            if !current.busy {
                list.append(
                    Item(
                        id: "action:branch",
                        group: "快捷操作",
                        title: "切换分支",
                        detail: current.project.name,
                        symbol: "arrow.triangle.branch",
                        tint: KimoColor.sub,
                        shortcut: nil,
                        job: nil,
                        run: {
                            close()
                            openBranchPicker()
                        }
                    )
                )
            }
            list.append(
                Item(
                    id: "action:history",
                    group: "快捷操作",
                    title: store.showingHistory ? "切回构建日志" : "查看构建历史",
                    detail: "",
                    symbol: store.showingHistory ? "terminal" : "clock.arrow.circlepath",
                    tint: KimoColor.sub,
                    shortcut: nil,
                    job: nil,
                    run: {
                        store.showingHistory.toggle()
                        close()
                    }
                )
            )
            list.append(
                Item(
                    id: "action:refresh",
                    group: "快捷操作",
                    title: "刷新当前项目",
                    detail: "",
                    symbol: "arrow.clockwise",
                    tint: KimoColor.sub,
                    shortcut: nil,
                    job: nil,
                    run: {
                        current.refresh()
                        close()
                    }
                )
            )
        }

        list.append(
            Item(
                id: "action:add",
                group: "快捷操作",
                title: "添加项目",
                detail: "粘贴 Jenkins 项目链接",
                symbol: "plus",
                tint: KimoColor.sub,
                shortcut: "⌘N",
                job: nil,
                run: {
                    close()
                    store.requestAddProject()
                }
            )
        )

        list.append(
            Item(
                id: "action:settings",
                group: "快捷操作",
                title: "打开连接与外观设置",
                detail: "",
                symbol: "gearshape",
                tint: KimoColor.sub,
                shortcut: "⌘,",
                job: nil,
                run: {
                    close()
                    store.showSettings = true
                }
            )
        )

        list.append(
            Item(
                id: "action:demo",
                group: "快捷操作",
                title: store.demo ? "退出离线演示模式" : "切换到离线演示模式",
                detail: "",
                symbol: store.demo ? "arrow.uturn.backward" : "play.circle",
                tint: KimoColor.sub,
                shortcut: nil,
                job: nil,
                run: {
                    close()
                    switchDemo()
                }
            )
        )

        // 3. Terminal themes
        for theme in TerminalTheme.allCases {
            let active = terminalThemeRaw == theme.rawValue
            list.append(
                Item(
                    id: "theme:\(theme.rawValue)",
                    group: "终端主题",
                    title: "终端主题 · \(theme.title)",
                    detail: active ? "当前使用中" : "",
                    symbol: "terminal",
                    tint: theme.swatchAccent,
                    shortcut: nil,
                    job: nil,
                    run: {
                        terminalThemeRaw = theme.rawValue
                        close()
                    }
                )
            )
        }

        // 4. Appearance
        for mode in AppAppearance.allCases {
            let active = appearanceRaw == mode.rawValue
            list.append(
                Item(
                    id: "appearance:\(mode.rawValue)",
                    group: "界面外观",
                    title: "外观模式 · \(mode.title)",
                    detail: active ? "当前使用中" : "",
                    symbol: mode.symbol,
                    tint: KimoColor.sub,
                    shortcut: nil,
                    job: nil,
                    run: {
                        appearanceRaw = mode.rawValue
                        close()
                    }
                )
            )
        }

        return list
    }

    private var filtered: [Item] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return allItems }
        return allItems.filter {
            $0.title.localizedStandardContains(trimmed)
                || $0.detail.localizedStandardContains(trimmed)
                || $0.group.localizedStandardContains(trimmed)
        }
    }

    private func move(_ delta: Int) {
        let items = filtered
        guard !items.isEmpty else { return }
        let idx = items.firstIndex { $0.id == selectedID } ?? 0
        let next = items[(idx + delta + items.count) % items.count]
        KimoHaptics.level()
        withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
            selectedID = next.id
        }
    }

    private func executeSelected(quickBuild: Bool = false) {
        guard let item = filtered.first(where: { $0.id == selectedID }) ?? filtered.first else { return }
        KimoHaptics.action()
        if quickBuild, let job = item.job, job.canStart {
            store.start(job)
            close()
        } else {
            item.run()
        }
    }

    var body: some View {
        let results = filtered
        let groups = Array(NSOrderedSet(array: results.map(\.group)).compactMap { $0 as? String })

        VStack(spacing: 0) {
            // Search input header
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(KimoColor.dim)
                TextField("搜索项目、切换主题或执行快捷操作…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(KimoColor.fg)
                    .focused($focused)
                    .onKeyPress(.upArrow) {
                        move(-1)
                        return .handled
                    }
                    .onKeyPress(.downArrow) {
                        move(1)
                        return .handled
                    }
                    .onKeyPress(characters: .init(charactersIn: "\r"), phases: .down) { press in
                        if press.modifiers.contains(.command) {
                            executeSelected(quickBuild: true)
                            return .handled
                        }
                        return .ignored
                    }
                    .onSubmit { executeSelected() }
                    .onExitCommand(perform: close)

                if !query.isEmpty {
                    Button {
                        query = ""
                        focused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(KimoColor.dim)
                    }
                    .buttonStyle(.plain)
                }

                Text("Esc")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(KimoColor.sub)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(KimoColor.hover, in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            }
            .padding(.horizontal, 11)
            .frame(height: 38)
            .background(KimoColor.inset, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(focused ? KimoColor.blue : KimoColor.line, lineWidth: focused ? 1.5 : 1)
                    .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: focused)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 10)

            // Result list
            if results.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(KimoColor.muted)
                    Text("没有匹配结果")
                        .font(.system(size: 13.5))
                        .foregroundStyle(KimoColor.dim)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(groups, id: \.self) { group in
                                Text(group)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(KimoColor.dim)
                                    .padding(.horizontal, 10)
                                    .padding(.top, 10)
                                    .padding(.bottom, 4)

                                ForEach(results.filter { $0.group == group }) { item in
                                    paletteRow(item: item)
                                        .id(item.id)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 8)
                    }
                    .onChange(of: selectedID) { _, id in
                        if let id {
                            withAnimation(KimoMotion.resolve(.easeOut(duration: 0.12), reduceMotion: reduceMotion)) {
                                proxy.scrollTo(id)
                            }
                        }
                    }
                }
            }

            Rectangle()
                .fill(KimoColor.line)
                .frame(height: 1)

            // Footer hints
            HStack(spacing: 14) {
                Text("↑ ↓ 选择   ↩ 执行   ⌘↩ 快速构建")
                Spacer()
                Text("\(results.count) 项")
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .font(.system(size: 12))
            .foregroundStyle(KimoColor.dim)
            .padding(.horizontal, 18)
            .frame(height: 38)
        }
        .frame(width: 540, height: 392)
        .kimoFloating(cornerRadius: 18, shadowRadius: 32, shadowY: 16)
        .task {
            selectedID = filtered.first?.id
            await Task.yield()
            focused = true
        }
        .onChange(of: query) {
            selectedID = filtered.first?.id
        }
    }

    private func paletteRow(item: Item) -> some View {
        let isSelected = selectedID == item.id
        let isHovered = hoveredID == item.id

        return Button {
            KimoHaptics.action()
            item.run()
        } label: {
            HStack(spacing: 10) {
                if let job = item.job {
                    StatusBadge(job: job, compact: true)
                        .frame(width: 17, height: 17)
                } else {
                    Image(systemName: item.symbol)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(isSelected ? KimoColor.blue : item.tint)
                        .frame(width: 17, height: 17)
                }

                Text(item.title)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? KimoColor.blue : KimoColor.fg)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if !item.detail.isEmpty {
                    Text(item.detail)
                        .font(
                            item.job != nil
                                ? .system(size: 12, design: .monospaced)
                                : .system(size: 12)
                        )
                        .foregroundStyle(KimoColor.sub)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                if let shortcut = item.shortcut {
                    Text(shortcut)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(KimoColor.sub)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 2)
                        .background(KimoColor.hover, in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8.5)
            .contentShape(.rect)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(KimoColor.select)
                        .matchedGeometryEffect(id: "paletteCursor", in: cursorNS)
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(KimoColor.hover)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside {
                hoveredID = item.id
            } else if hoveredID == item.id {
                hoveredID = nil
            }
        }
    }
}
