import SwiftUI

struct QuickProjectRow: View {
    let store: Workspace
    let job: Job
    let show: () -> Void
    @State private var hoveringName = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Button(action: show) {
                    HStack(spacing: 7) {
                        StatusBadge(job: job, compact: true)
                            .frame(width: 15, height: 15)
                        Text(job.project.name)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(hoveringName ? KimoColor.blue : KimoColor.fg)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                    .background(
                        hoveringName ? KimoColor.hover : .clear,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                    .contentShape(.rect)
                    .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: hoveringName)
                }
                .buttonStyle(.plain)
                .onHover { hoveringName = $0 }
                .help(job.project.name)

                BranchPicker(job: job)
                    .frame(width: 136)

                HStack(spacing: 6) {
                    if !job.busy {
                        Group {
                            if let last = job.current {
                                Text(
                                    "#\(last.number) · \(last.date, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))"
                                )
                                .help("#\(last.number) · \(last.date.formatted())")
                            } else {
                                Text("暂无构建")
                            }
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(KimoColor.dim)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    if !job.busy || job.current != nil {
                        BuildControls(store: store, job: job, compact: true)
                    } else {
                        Text("排队中")
                            .foregroundStyle(KimoColor.sub)
                            .font(.system(size: 12))
                    }
                }
                .frame(width: 118, alignment: .trailing)
            }

            if job.busy {
                if let run = job.current {
                    RunProgress(build: run, compact: true)
                        .padding(.leading, 23)
                } else if let message = job.message {
                    Text(message)
                        .font(.system(size: 11.5))
                        .foregroundStyle(KimoColor.sub)
                        .lineLimit(2)
                        .help(message)
                        .padding(.leading, 23)
                }
            }

            if let error = job.error {
                Text(error)
                    .foregroundStyle(KimoColor.red)
                    .font(.system(size: 11.5))
                    .lineLimit(2)
                    .help(error)
            }
        }
        .padding(.vertical, 3)
    }
}
