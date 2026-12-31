import SwiftUI

struct QuickPanel: View {
    let store: Workspace
    let logo = MenuLogo()
    var openMain: () -> Void = {}
    @State private var search = ""
    @FocusState private var searching: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func show(_ job: Job? = nil) {
        if let job { store.focus(job) }
        openMain()
    }

    var body: some View {
        Group {
            if store.account == nil {
                VStack(spacing: 16) {
                    title
                    Button(store.accountError == nil ? "连接 Jenkins" : "授权已保存的账号") {
                        KimoHaptics.action()
                        show()
                        if store.accountError == nil {
                            store.showSettings = true
                        } else {
                            Task { await store.authorizeSavedAccount() }
                        }
                    }
                    .buttonStyle(KimoPrimaryButtonStyle(height: 34, horizontalPadding: 18))
                    .disabled(store.authorizing)
                    Rectangle()
                        .fill(KimoColor.line)
                        .frame(height: 1)
                    footer
                }
                .padding(16)
                .frame(width: 340)
            } else {
                projects
            }
        }
        .onDisappear { search = "" }
    }

    private var title: some View {
        ZStack {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.demo ? "构建台 · 离线演示" : "构建台")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(KimoColor.fg)
                    if !store.demo, let server = store.server {
                        Text(server.address)
                            .font(.system(size: 11))
                            .foregroundStyle(server.isHTTP ? KimoColor.amber : KimoColor.dim)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 134, alignment: .leading)
                            .help(server.address)
                    }
                }
                Spacer()
                HStack(spacing: 6) {
                    if !store.running.isEmpty {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(KimoColor.blue)
                                .frame(width: 5.5, height: 5.5)
                            Text("\(store.running.count)")
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                .contentTransition(.numericText())
                        }
                        .foregroundStyle(KimoColor.blue)
                        .padding(.horizontal, 7)
                        .frame(height: 22)
                        .background(KimoColor.select, in: .capsule)
                    }
                    Button {
                        KimoHaptics.tap()
                        show()
                        store.showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 13.5, weight: .medium))
                    }
                    .buttonStyle(KimoIconButtonStyle(size: 27))
                    .accessibilityLabel("设置")
                    .help("打开设置")
                }
            }
            logo.frame(width: 24, height: 32)
        }
    }

    private var projects: some View {
        let items = store.jobs.filter {
            search.isEmpty ? $0.busy || $0.project.favorite : $0.project.name.localizedStandardContains(search)
        }
        return SelectionPanel(width: 416, height: 356) {
            VStack(spacing: 10) {
                title
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(KimoColor.dim)
                    TextField("搜索全部项目", text: $search)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundStyle(KimoColor.fg)
                        .focused($searching)
                    if !search.isEmpty {
                        Button("清空搜索", systemImage: "xmark.circle.fill") { search = "" }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.plain)
                            .foregroundStyle(KimoColor.dim)
                    }
                }
                .padding(.horizontal, 9)
                .frame(height: 32)
                .background(KimoColor.inset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(searching ? KimoColor.blue : KimoColor.line, lineWidth: searching ? 1.5 : 1)
                        .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: searching)
                }
            }
        } content: {
            if items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: search.isEmpty ? "star" : "magnifyingglass")
                        .font(.system(size: 18, weight: .light))
                        .foregroundStyle(KimoColor.muted)
                    Text(search.isEmpty ? "暂无收藏，搜索项目或在主窗口点星标" : "没有匹配的项目")
                        .font(.system(size: 12.5))
                        .foregroundStyle(KimoColor.dim)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach([true, false], id: \.self) { running in
                            let group = items.filter { $0.busy == running }
                            if !group.isEmpty {
                                Text(running ? "正在构建" : search.isEmpty ? "收藏" : "搜索结果")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(KimoColor.dim)
                                    .padding(.horizontal, 4)
                                    .padding(.top, running ? 2 : 6)

                                VStack(spacing: 0) {
                                    ForEach(Array(group.enumerated()), id: \.element.id) { index, job in
                                        QuickProjectRow(store: store, job: job) { show(job) }
                                        if index < group.count - 1 {
                                            Rectangle()
                                                .fill(KimoColor.line)
                                                .frame(height: 1)
                                                .padding(.horizontal, 4)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: store.running.map(\.id))
                }
            }
        } footer: {
            footer
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                KimoHaptics.tap()
                show()
                store.showAdd = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text("添加项目")
                        .font(.system(size: 12.5, weight: .medium))
                }
            }
            .buttonStyle(KimoGhostButtonStyle(tint: KimoColor.sub, hoverTint: KimoColor.fg, height: 26, horizontalPadding: 6))

            Spacer()

            Button {
                KimoHaptics.tap()
                show()
            } label: {
                Text("打开主窗口")
                    .font(.system(size: 12.5, weight: .medium))
            }
            .buttonStyle(KimoGhostButtonStyle(tint: KimoColor.fg, hoverTint: KimoColor.blue, height: 26, horizontalPadding: 6))

            KimoSeparator(height: 13)

            Button {
                NSApp.terminate(nil)
            } label: {
                Text("退出")
                    .font(.system(size: 12.5))
            }
            .buttonStyle(KimoGhostButtonStyle(tint: KimoColor.dim, hoverTint: KimoColor.fg, height: 26, horizontalPadding: 6))
            .help("退出 Kimo Jenkins")
        }
    }
}
