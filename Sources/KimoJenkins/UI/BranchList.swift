import SwiftUI

struct BranchList: View {
    let job: Job
    let close: () -> Void
    @State private var query = ""
    @State private var cursor: String?
    @State private var hovered: String?
    @State private var refreshSpin = 0.0
    @FocusState private var focused: Bool
    @Namespace private var highlightNS
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var values: [String] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return keyword.isEmpty ? job.choices : job.choices.filter { $0.localizedStandardContains(keyword) }
    }

    private func move(_ delta: Int) {
        let items = values
        guard !items.isEmpty else { return }
        let index = items.firstIndex(of: cursor ?? "") ?? 0
        let next = items[(index + delta + items.count) % items.count]
        KimoHaptics.level()
        withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
            cursor = next
        }
    }

    private func choose(_ branch: String) {
        guard !job.busy, values.contains(branch) else { return }
        KimoHaptics.tap()
        job.select(branch)
        close()
    }

    private func highlightedBranch(_ branch: String, active: Bool) -> AttributedString {
        var attributed = AttributedString(branch)
        attributed.foregroundColor = active ? KimoColor.blue : KimoColor.fg
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return attributed }
        var searchStart = attributed.startIndex
        while searchStart < attributed.endIndex,
            let range = attributed[searchStart..<attributed.endIndex].range(
                of: keyword, options: [.caseInsensitive, .diacriticInsensitive])
        {
            attributed[range].foregroundColor = KimoColor.blue
            attributed[range].font = .system(size: 13, weight: .bold, design: .monospaced)
            searchStart = range.upperBound
        }
        return attributed
    }

    var body: some View {
        let results = values
        SelectionPanel(width: 352, height: 356) {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(KimoColor.sub)
                    Text("切换分支")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(KimoColor.fg)
                        .fixedSize()
                    Text(job.project.name)
                        .font(.system(size: 12.5))
                        .foregroundStyle(KimoColor.dim)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(job.project.name)
                    Spacer(minLength: 4)
                    Button {
                        close()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .buttonStyle(KimoIconButtonStyle(size: 26))
                    .accessibilityLabel("关闭")
                    .keyboardShortcut(.cancelAction)
                }

                HStack(spacing: 8) {
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(KimoColor.dim)
                        TextField("搜索分支", text: $query)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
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
                            .onSubmit { if let cursor { choose(cursor) } }
                            .onExitCommand(perform: close)
                        if !query.isEmpty {
                            Button("清空搜索", systemImage: "xmark.circle.fill") {
                                query = ""
                                focused = true
                            }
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
                            .strokeBorder(focused ? KimoColor.blue : KimoColor.line, lineWidth: focused ? 1.5 : 1)
                            .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: focused)
                    }

                    if job.loading {
                        KimoArcSpinner(color: KimoColor.blue, size: 14, lineWidth: 1.8)
                            .frame(width: 28, height: 28)
                    } else {
                        Button {
                            KimoHaptics.tap()
                            if !reduceMotion {
                                withAnimation(.easeInOut(duration: 0.45)) {
                                    refreshSpin += 360
                                }
                            }
                            if job.error == nil { job.refreshBranches() } else { job.refresh() }
                            focused = true
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .medium))
                                .rotationEffect(.degrees(refreshSpin))
                        }
                        .buttonStyle(KimoIconButtonStyle(size: 28))
                        .accessibilityLabel("刷新分支")
                        .help("刷新分支")
                    }
                }
            }
        } content: {
            VStack(spacing: 0) {
                if let error = job.error {
                    Text(error)
                        .font(.system(size: 12.5))
                        .foregroundStyle(KimoColor.red)
                        .lineLimit(2)
                        .help(error)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
                if results.isEmpty {
                    VStack(spacing: 8) {
                        if job.loading {
                            Text("正在读取分支…")
                        } else if job.error == nil {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 20, weight: .light))
                                .foregroundStyle(KimoColor.muted)
                            Text(query.isEmpty ? "暂无可用分支" : "没有匹配的分支")
                            if !query.isEmpty {
                                Button("清空搜索") {
                                    query = ""
                                    focused = true
                                }
                                .buttonStyle(.link)
                                .foregroundStyle(KimoColor.blue)
                            }
                        } else {
                            Button("重新加载") { job.refresh() }
                                .buttonStyle(KimoSecondaryButtonStyle(height: 28, horizontalPadding: 10))
                        }
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(KimoColor.dim)
                    .frame(maxHeight: .infinity)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(results, id: \.self) { branch in
                                    let isSelected = branch == job.project.branch
                                    let isCursor = cursor == branch
                                    let isHovered = hovered == branch
                                    Button {
                                        choose(branch)
                                    } label: {
                                        HStack(spacing: 9) {
                                            Image(systemName: "arrow.triangle.branch")
                                                .font(.system(size: 12, weight: .medium))
                                                .foregroundStyle(isCursor ? KimoColor.blue : KimoColor.dim)
                                                .accessibilityHidden(true)
                                            Text(highlightedBranch(branch, active: isCursor))
                                                .font(.system(size: 13, weight: isCursor ? .semibold : .regular, design: .monospaced))
                                                .multilineTextAlignment(.leading)
                                                .fixedSize(horizontal: false, vertical: true)
                                            Spacer(minLength: 6)
                                            if isSelected {
                                                Text("当前")
                                                    .font(.system(size: 11.5, weight: .medium))
                                                    .foregroundStyle(KimoColor.sub)
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 11.5, weight: .bold))
                                                    .foregroundStyle(KimoColor.blue)
                                                    .accessibilityHidden(true)
                                            }
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 8)
                                        .frame(minHeight: 34)
                                        .contentShape(.rect)
                                        .background {
                                            if isCursor {
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .fill(KimoColor.select)
                                                    .matchedGeometryEffect(id: "branchCursor", in: highlightNS)
                                            } else if isHovered {
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .fill(KimoColor.hover)
                                            }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .id(branch)
                                    .help(branch)
                                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                                    .onHover { inside in
                                        if inside {
                                            hovered = branch
                                        } else if hovered == branch {
                                            hovered = nil
                                        }
                                    }
                                }
                            }
                            .padding(8)
                        }
                        .onChange(of: cursor, initial: true) { _, value in
                            if let value {
                                withAnimation(KimoMotion.resolve(.easeOut(duration: 0.14), reduceMotion: reduceMotion)) {
                                    proxy.scrollTo(value)
                                }
                            }
                        }
                    }
                }
            }
        } footer: {
            HStack {
                Text(results.isEmpty ? "Esc 关闭" : "↑ ↓ 选择   ↩ 切换   Esc 关闭")
                Spacer()
                Text("\(results.count) 个分支")
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
        .task {
            cursor = results.contains(job.project.branch) ? job.project.branch : results.first
            await Task.yield()
            focused = true
        }
        .onChange(of: query) { cursor = results.first }
        .onChange(of: job.choices) { if !results.contains(cursor ?? "") { cursor = results.first } }
        .onChange(of: job.busy) { if job.busy { close() } }
    }
}
