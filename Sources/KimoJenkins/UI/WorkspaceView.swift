import SwiftUI

struct WorkspaceView: View {
    @Bindable var store: Workspace
    let switchDemo: () -> Void
    @State private var sidebar = true
    @AppStorage("kimo.sidebarWidth") private var sidebarWidth = 234.0
    @AppStorage("kimo.appearance") private var appearanceRaw = AppAppearance.system.rawValue
    @State private var query = ""
    @FocusState private var searching: Bool
    @State private var removing: Job?
    @State private var editing: Job?
    @State private var picking: Job?
    @State private var showPalette = false
    @State private var dividerHovering = false
    @Namespace private var sidebarNS
    @Environment(\.controlActiveState) private var activity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var appearance: AppAppearance { AppAppearance(rawValue: appearanceRaw) ?? .system }
    private var modalOpen: Bool { picking != nil || showPalette }

    var body: some View {
        GeometryReader { window in
            let limit = max(192, min(340, window.size.width - 536))
            HStack(spacing: 0) {
                if sidebar {
                    sidebarPane(width: min(sidebarWidth, limit))
                        .transition(.move(edge: .leading).combined(with: .opacity))

                    Rectangle()
                        .fill(dividerHovering ? KimoColor.blue.opacity(0.45) : KimoColor.line)
                        .frame(width: 1)
                        .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: dividerHovering)
                        .overlay {
                            Color.clear.frame(width: 10).contentShape(.rect)
                                .onHover { inside in
                                    dividerHovering = inside
                                    if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                                }
                                .gesture(
                                    DragGesture(minimumDistance: 1, coordinateSpace: .named("workspace"))
                                        .onChanged { value in sidebarWidth = min(limit, max(192, value.location.x)) }
                                )
                                .accessibilityLabel("侧边栏宽度")
                                .accessibilityAdjustableAction { change in
                                    sidebarWidth = min(
                                        limit, max(192, sidebarWidth + (change == .increment ? 12 : -12)))
                                }
                        }
                        .zIndex(1)
                }

                VStack(spacing: 0) {
                    headerBar
                    if store.account == nil {
                        OnboardingView(store: store, switchDemo: switchDemo)
                    } else if store.jobs.isEmpty {
                        ContentUnavailableView {
                            Label("还没有项目", systemImage: "shippingbox")
                        } description: {
                            Text(store.server?.address ?? "").lineLimit(2).truncationMode(.middle)
                        } actions: {
                            Button("添加项目") { store.requestAddProject() }
                                .buttonStyle(KimoPrimaryButtonStyle())
                        }
                    } else if let job = store.selected {
                        Detail(job: job, demo: store.demo, history: $store.showingHistory)
                            .id(job.id + store.focusedLog.uuidString)
                    }
                }
                .padding(.horizontal, 22)
                .frame(minWidth: 535, maxWidth: .infinity, maxHeight: .infinity)
                .background(KimoColor.bg)
            }
            .coordinateSpace(name: "workspace")
            .disabled(modalOpen)
            .allowsHitTesting(!modalOpen)
            .accessibilityHidden(modalOpen)
            .overlay(alignment: .topTrailing) {
                if let picking {
                    ZStack(alignment: .topTrailing) {
                        Button {
                            closePicker()
                        } label: {
                            KimoColor.popoverScrim
                                .ignoresSafeArea()
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHidden(true)

                        BranchList(job: picking) { closePicker() }
                            .kimoFloating(cornerRadius: 15, shadowRadius: 24, shadowY: 10)
                            .padding(.top, 60)
                            .padding(.trailing, 22)
                            .transition(
                                .asymmetric(
                                    insertion: .scale(scale: 0.95, anchor: .topTrailing)
                                        .combined(with: .offset(y: -4))
                                        .combined(with: .opacity),
                                    removal: .scale(scale: 0.97, anchor: .topTrailing).combined(with: .opacity)
                                )
                            )
                    }
                    .transition(.opacity)
                }
            }
            .overlay {
                if showPalette {
                    ZStack {
                        Button {
                            closePalette()
                        } label: {
                            KimoColor.sheetScrim
                                .ignoresSafeArea()
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHidden(true)

                        CommandPalette(
                            store: store,
                            switchDemo: switchDemo,
                            openBranchPicker: {
                                if let job = store.selected, !job.busy {
                                    withAnimation(KimoMotion.resolve(KimoMotion.panel, reduceMotion: reduceMotion)) {
                                        picking = job
                                    }
                                    job.refreshBranches()
                                }
                            },
                            close: { closePalette() }
                        )
                        .padding(.bottom, 34)
                        .transition(
                            .asymmetric(
                                insertion: .scale(scale: 0.96).combined(with: .offset(y: 6)).combined(with: .opacity),
                                removal: .scale(scale: 0.98).combined(with: .opacity)
                            )
                        )
                    }
                    .transition(.opacity)
                }
            }
            .animation(KimoMotion.resolve(KimoMotion.smooth, reduceMotion: reduceMotion), value: sidebar)
            .animation(KimoMotion.resolve(KimoMotion.panel, reduceMotion: reduceMotion), value: picking != nil)
            .animation(KimoMotion.resolve(KimoMotion.panel, reduceMotion: reduceMotion), value: showPalette)
        }
        .preferredColorScheme(appearance.colorScheme)
        .ignoresSafeArea(.container, edges: .top)
        .onChange(of: activity) {
            if activity == .inactive {
                picking = nil
                showPalette = false
            }
        }
        .onChange(of: store.server) {
            query = ""
            picking = nil
            showPalette = false
        }
        .onChange(of: store.selection) { picking = nil }
        .onChange(of: store.showAdd) {
            picking = nil
            showPalette = false
        }
        .onChange(of: store.showSettings) {
            picking = nil
            showPalette = false
        }
        .sheet(isPresented: $store.showSettings) {
            Preferences(store: store)
                .preferredColorScheme(appearance.colorScheme)
        }
        .sheet(isPresented: $store.showAdd) {
            ProjectEditor(store: store)
                .preferredColorScheme(appearance.colorScheme)
        }
        .sheet(item: $editing) { job in
            ProjectEditor(store: store, existing: job)
                .preferredColorScheme(appearance.colorScheme)
        }
        .alert("从本机移除项目？", item: $removing) { job in
            Button("移除", role: .destructive) { store.remove(job) }
            Button("取消", role: .cancel) {}
        } message: { job in
            Text("此操作仅移除本机的“\(job.project.name)”配置。")
        }
    }

    private func sidebarPane(width: CGFloat) -> some View {
        VStack(spacing: 0) {
            // Top bar with running badge + collapse button
            HStack(spacing: 6) {
                Spacer()
                if !store.running.isEmpty && store.account != nil {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(KimoColor.blue)
                            .frame(width: 6.5, height: 6.5)
                        Text("\(store.running.count)")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .contentTransition(.numericText())
                    }
                    .foregroundStyle(KimoColor.blue)
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .background(KimoColor.select, in: .capsule)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
                toggle
            }
            .padding(.trailing, 12)
            .padding(.top, 2)
            .frame(height: 46)
            .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: store.running.count)

            if !store.demo, let server = store.server, store.account != nil {
                Label(server.address, systemImage: server.isHTTP ? "lock.open" : "lock")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(server.isHTTP ? KimoColor.amber : KimoColor.sub)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 15)
                    .padding(.bottom, 10)
                    .help(server.address)
            }

            // Search box + ⌘K launcher
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KimoColor.dim)
                TextField("筛选项目", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .foregroundStyle(KimoColor.fg)
                    .focused($searching)
                if query.isEmpty {
                    Button {
                        openPalette()
                    } label: {
                        Text("⌘K")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(KimoColor.sub)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(KimoColor.hover, in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                    }
                    .buttonStyle(PressScaleStyle(scale: 0.94))
                    .keyboardShortcut("k")
                    .help("打开全局命令面板 ⌘K")
                } else {
                    Button("清空", systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(KimoColor.dim)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(KimoColor.inset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(searching ? KimoColor.blue : KimoColor.line, lineWidth: searching ? 1.5 : 1)
                    .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: searching)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 6)

            // Project groups list with smooth sliding selection
            let results = store.jobs.filter {
                query.isEmpty || $0.project.name.localizedStandardContains(query)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(["正在构建", "收藏", "其他项目"], id: \.self) { group in
                        let items = results.filter {
                            ($0.busy ? "正在构建" : $0.project.favorite ? "收藏" : "其他项目") == group
                        }
                        if !items.isEmpty {
                            Text(group)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(KimoColor.dim)
                                .padding(.horizontal, 10)
                                .padding(.top, 14)
                                .padding(.bottom, 4)

                            ForEach(items) { job in
                                ProjectRow(
                                    job: job,
                                    selected: store.selected?.id == job.id,
                                    selectionNamespace: sidebarNS,
                                    select: {
                                        if store.selection != job.id {
                                            KimoHaptics.tap()
                                            withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
                                                store.selection = job.id
                                            }
                                        }
                                    }
                                )
                                .contextMenu {
                                    Button(
                                        job.project.favorite ? "取消收藏" : "添加到收藏",
                                        systemImage: job.project.favorite ? "star.slash" : "star"
                                    ) {
                                        KimoHaptics.tap()
                                        withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
                                            job.project.favorite.toggle()
                                        }
                                        store.save()
                                    }
                                    Button("编辑项目", systemImage: "pencil") { editing = job }
                                    Divider()
                                    Button("移除项目", systemImage: "trash", role: .destructive) {
                                        removing = job
                                    }
                                    .disabled(job.busy)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
                .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: store.selection)
                .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: store.running.map(\.id))
                .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: store.jobs.map(\.project.favorite))
            }
            .overlay {
                if results.isEmpty && !query.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 16))
                            .foregroundStyle(KimoColor.muted)
                        Text("未找到匹配项目")
                            .font(.system(size: 13))
                            .foregroundStyle(KimoColor.dim)
                    }
                    .padding(.bottom, 24)
                }
            }

            // Footer
            HStack {
                Button {
                    KimoHaptics.tap()
                    store.requestAddProject()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .semibold))
                        Text("添加项目")
                            .font(.system(size: 13.5, weight: .medium))
                    }
                }
                .buttonStyle(KimoGhostButtonStyle(tint: KimoColor.sub, hoverTint: KimoColor.fg, height: 30, horizontalPadding: 8))
                .keyboardShortcut("n")

                Spacer()

                OpenSettings(store: store)
                    .labelStyle(.iconOnly)
                    .buttonStyle(KimoIconButtonStyle())
            }
            .padding(.horizontal, 14)
            .frame(height: 52)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(KimoColor.line)
                    .frame(height: 1)
                    .padding(.horizontal, 12)
            }
        }
        .frame(width: width)
        .background {
            ZStack {
                KimoColor.side
                LinearGradient(
                    colors: [KimoColor.sidebarTint, .clear],
                    startPoint: .topLeading,
                    endPoint: .center
                )
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 9) {
            if !sidebar {
                toggle.padding(.leading, 72)
            }
            if let job = store.selected {
                Text(job.project.name)
                    .font(.system(size: 21, weight: .semibold))
                    .tracking(-0.45)
                    .foregroundStyle(KimoColor.fg)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help("\(job.project.name)\n\(job.project.path)")
                    .contentTransition(.opacity)
                    .animation(KimoMotion.resolve(KimoMotion.quick, reduceMotion: reduceMotion), value: job.id)

                Button {
                    KimoHaptics.tap()
                    withAnimation(KimoMotion.resolve(KimoMotion.bouncy, reduceMotion: reduceMotion)) {
                        job.project.favorite.toggle()
                    }
                    store.save()
                } label: {
                    Image(systemName: job.project.favorite ? "star.fill" : "star")
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(job.project.favorite ? KimoColor.amber : KimoColor.dim)
                        .symbolEffect(.bounce, value: job.project.favorite)
                }
                .buttonStyle(KimoIconButtonStyle())
                .accessibilityLabel(job.project.favorite ? "取消收藏" : "收藏")
                .help(job.project.favorite ? "取消收藏" : "添加到收藏")

                Spacer(minLength: 4)

                if !sidebar {
                    Button {
                        openPalette()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 12))
                            Text("⌘K")
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                        }
                    }
                    .buttonStyle(KimoGhostButtonStyle(tint: KimoColor.sub, hoverTint: KimoColor.fg, height: 29, horizontalPadding: 8))
                    .keyboardShortcut("k")
                    .help("打开全局命令面板 ⌘K")
                }

                if store.demo {
                    demoButton
                    if store.account != nil {
                        KimoSeparator(height: 17)
                    }
                }

                if store.account != nil {
                    BranchPicker(job: job) {
                        withAnimation(KimoMotion.resolve(KimoMotion.panel, reduceMotion: reduceMotion)) {
                            picking = job
                        }
                    }
                    BuildControls(store: store, job: job).id(job.id)
                }
            } else {
                Spacer()
                if store.demo { demoButton }
            }
        }
        .frame(height: 64)
    }

    private func openPalette() {
        KimoHaptics.tap()
        picking = nil
        withAnimation(KimoMotion.resolve(KimoMotion.panel, reduceMotion: reduceMotion)) {
            showPalette = true
        }
    }

    private func closePalette() {
        withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
            showPalette = false
        }
    }

    private func closePicker() {
        withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
            picking = nil
        }
    }

    private var demoButton: some View {
        Button {
            KimoHaptics.tap()
            switchDemo()
        } label: {
            Text("退出演示")
                .font(.system(size: 12.5, weight: .medium))
        }
        .buttonStyle(KimoGhostButtonStyle(tint: KimoColor.dim, hoverTint: KimoColor.fg, height: 28, horizontalPadding: 8))
        .fixedSize()
        .help("离线演示，不会触发真实构建")
    }

    private var toggle: some View {
        Button {
            KimoHaptics.tap()
            withAnimation(KimoMotion.resolve(KimoMotion.smooth, reduceMotion: reduceMotion)) {
                sidebar.toggle()
            }
        } label: {
            Image(systemName: "sidebar.left")
                .font(.system(size: 14.5, weight: .medium))
        }
        .buttonStyle(KimoIconButtonStyle())
        .accessibilityLabel(sidebar ? "收起侧边栏" : "展开侧边栏")
        .keyboardShortcut("s", modifiers: [.control, .command])
        .help(sidebar ? "收起侧边栏 ⌃⌘S" : "展开侧边栏 ⌃⌘S")
    }
}
