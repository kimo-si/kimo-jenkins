import SwiftUI

struct BranchPicker: View {
    let job: Job
    // The main window provides a searchable panel. Menu bar rows use a native menu.
    var open: (() -> Void)?
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var label: String {
        if job.busy { return job.current?.branch ?? job.project.branch }
        if job.loading && job.choices.isEmpty { return "读取分支…" }
        return job.choices.contains(job.project.branch) ? job.project.branch : "选择分支"
    }

    var body: some View {
        Group {
            if let open {
                Button {
                    KimoHaptics.tap()
                    open()
                    job.refreshBranches()
                } label: {
                    mainBranchLabel
                }
                .buttonStyle(PressScaleStyle(scale: 0.97))
                .onHover { hovering = $0 }
            } else {
                // Compact menu for the menu bar.
                Menu {
                    ForEach(job.choices, id: \.self) { branch in
                        Toggle(
                            branch,
                            isOn: Binding(
                                get: { job.project.branch == branch },
                                set: { selected in if selected { job.select(branch) } }
                            ))
                    }
                    if !job.choices.isEmpty { Divider() }
                    Button(job.loading ? "正在读取分支…" : "刷新分支", systemImage: "arrow.clockwise") {
                        if job.error == nil { job.refreshBranches() } else { job.refresh() }
                    }
                    .disabled(job.loading)
                } label: {
                    compactBranchLabel
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
            }
        }
        .disabled(job.busy)
        .help(label)
        .accessibilityLabel("\(job.project.name) 的分支")
        .accessibilityValue(label)
    }

    private var compactBranchLabel: some View {
        HStack(spacing: 5) {
            Image(systemName: "arrow.triangle.branch")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(KimoColor.dim)
                .accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                Text(label).fixedSize()
                Text(label.hasPrefix("origin/") ? String(label.dropFirst("origin/".count)) : label)
                    .lineLimit(1).truncationMode(.middle)
            }
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(job.busy ? KimoColor.sub : KimoColor.fg)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !job.busy {
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(KimoColor.dim)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 27)
        .background(
            hovering && !job.busy ? KimoColor.hover2 : KimoColor.hover,
            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(KimoColor.stroke, lineWidth: 1)
        }
        .opacity(job.busy ? 0.78 : 1)
        .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: hovering)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private var mainBranchLabel: some View {
        let valid = job.choices.contains(job.project.branch) || job.busy || (job.loading && job.choices.isEmpty)
        return HStack(spacing: 7) {
            Image(systemName: "arrow.triangle.branch")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(valid ? KimoColor.dim : KimoColor.amber)
                .accessibilityHidden(true)
            Text(label)
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundStyle(job.busy ? KimoColor.sub : KimoColor.fg)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            if !job.busy {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(KimoColor.dim)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 11)
        .frame(minWidth: 148, maxWidth: 230, minHeight: 33, maxHeight: 33)
        .fixedSize(horizontal: true, vertical: false)
        .background(
            hovering && !job.busy ? KimoColor.hover2 : KimoColor.hover,
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(hovering && !job.busy ? KimoColor.edge : KimoColor.stroke, lineWidth: 1)
        }
        .opacity(job.busy ? 0.79 : 1)
        .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: hovering)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}
