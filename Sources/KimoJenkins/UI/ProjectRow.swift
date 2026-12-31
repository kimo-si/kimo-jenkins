import SwiftUI

struct ProjectRow: View {
    let job: Job
    let selected: Bool
    let selectionNamespace: Namespace.ID
    let select: () -> Void
    @State private var hovering = false
    @State private var finishGlow: Color?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let recent = Array(job.builds.filter(\.finished).prefix(5).reversed())

        Button(action: select) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    statusIcon
                        .frame(width: 16, height: 16)

                    Text(job.project.name)
                        .font(.system(size: 14, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? KimoColor.blue : KimoColor.fg)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(job.project.name)

                    Spacer(minLength: 4)

                    if let build = job.current, build.finished {
                        Text(build.date, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                            .font(.system(size: 11.5))
                            .foregroundStyle(KimoColor.dim)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }

                HStack(spacing: 5) {
                    let branch = job.current?.branch ?? job.project.branch
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(KimoColor.dim)
                    if !branch.isEmpty {
                        Text(branch)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(KimoColor.sub)
                            .help(branch)
                            .truncationMode(.middle)
                            .lineLimit(1)
                    } else {
                        Text("未选分支")
                            .font(.system(size: 11.5))
                            .foregroundStyle(KimoColor.muted)
                    }

                    Spacer(minLength: 4)

                    if job.busy {
                        if let build = job.current {
                            TimelineView(.periodic(from: .now, by: 1)) { tick in
                                if let progress = build.progress(at: tick.date) {
                                    Text("约 \(Int(progress * 100))%")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .monospacedDigit()
                                        .contentTransition(.numericText())
                                        .foregroundStyle(KimoColor.blue)
                                        .fixedSize()
                                } else {
                                    Text(build.time(at: tick.date))
                                        .font(.system(size: 11.5))
                                        .monospacedDigit()
                                        .contentTransition(.numericText())
                                        .foregroundStyle(KimoColor.blue)
                                        .fixedSize()
                                }
                            }
                        } else {
                            Text("排队中")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(KimoColor.blue)
                                .fixedSize()
                        }
                    } else if !recent.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(recent) { build in
                                Circle()
                                    .fill(statusColor(for: build.status).opacity(0.87))
                                    .frame(width: 5.5, height: 5.5)
                                    .help("#\(build.number) · \(build.status)")
                            }
                        }
                    }
                }
                .padding(.leading, 24)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(KimoColor.select)
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(KimoColor.selectStroke, lineWidth: 1)
                        }
                        .matchedGeometryEffect(id: "sidebarSelection", in: selectionNamespace)
                } else if let finishGlow {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(finishGlow.opacity(0.11))
                } else if hovering {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(KimoColor.hover)
                }
            }
        }
        .buttonStyle(PressScaleStyle(scale: 0.985))
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: hovering)
        .animation(KimoMotion.resolve(.easeInOut(duration: 0.45), reduceMotion: reduceMotion), value: finishGlow)
        .onChange(of: job.busy) { wasBusy, isBusy in
            guard wasBusy, !isBusy, let status = job.current?.status else { return }
            let color = statusColor(for: status)
            finishGlow = color
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(2200))
                if finishGlow == color { finishGlow = nil }
            }
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        if job.busy {
            if job.current != nil {
                PulseDot(color: KimoColor.blue, size: 7)
            } else {
                Image(systemName: "clock")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(KimoColor.blue)
            }
        } else {
            StatusBadge(job: job, compact: true)
        }
    }
}
