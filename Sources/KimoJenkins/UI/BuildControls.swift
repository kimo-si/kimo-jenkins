import SwiftUI

struct BuildControls: View {
    let store: Workspace
    let job: Job
    var compact = false
    @State private var stopTarget: Int?
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum StatePhase: Equatable {
        case idle
        case queued
        case running(Int)
        case stopping
    }

    private var phase: StatePhase {
        if !job.busy { return .idle }
        if job.stopping { return .stopping }
        if let n = job.number { return .running(n) }
        return .queued
    }

    var body: some View {
        Group {
            if compact {
                compactControls
            } else {
                mainMorphButton
            }
        }
        .animation(KimoMotion.resolve(KimoMotion.morph, reduceMotion: reduceMotion), value: phase)
        .alert("停止本次构建？", item: $stopTarget) { n in
            Button("停止 #\(n)", role: .destructive) {
                KimoHaptics.action()
                job.stop(n)
            }
            Button("取消", role: .cancel) {}
        } message: { n in
            Text(
                "#\(n) · \(job.project.name)\n分支  \(job.current?.branch ?? job.project.branch)\n触发人  \(job.current?.author ?? "未知")"
            )
        }
    }

    @ViewBuilder
    private var mainMorphButton: some View {
        switch phase {
        case .idle:
            Button {
                KimoHaptics.action()
                store.start(job)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 11, weight: .bold))
                        .contentTransition(.symbolEffect(.replace))
                    Text("构建")
                }
            }
            .buttonStyle(KimoPrimaryButtonStyle(height: 33, horizontalPadding: 14))
            .fixedSize()
            .disabled(!job.canStart)
            .help(job.startBlocker ?? "构建 \(job.project.branch)")
            .transition(.opacity.combined(with: .scale(scale: 0.96)))

        case .queued:
            HStack(spacing: 6) {
                PulseDot(color: KimoColor.blue, size: 6)
                    .frame(width: 13, height: 13)
                Text("排队中")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KimoColor.sub)
            }
            .padding(.horizontal, 12)
            .frame(height: 33)
            .background(KimoColor.hover2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(KimoColor.line, lineWidth: 1)
            }
            .fixedSize()
            .transition(.opacity.combined(with: .scale(scale: 0.96)))

        case .running(let n):
            Button {
                KimoHaptics.action()
                stopTarget = n
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 10.5, weight: .bold))
                    Text("停止 #\(n)")
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .foregroundStyle(KimoColor.red)
                .padding(.horizontal, 12)
                .frame(height: 33)
                .background(
                    hovering ? KimoColor.stopTintHover : KimoColor.stopTintFill,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(KimoColor.stopTintStroke, lineWidth: 1)
                }
                .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: hovering)
            }
            .buttonStyle(PressScaleStyle(scale: 0.97))
            .onHover { hovering = $0 }
            .fixedSize()
            .disabled(job.current?.building != true)
            .help("停止正在运行的构建 #\(n)")
            .transition(.opacity.combined(with: .scale(scale: 0.96)))

        case .stopping:
            HStack(spacing: 6) {
                KimoArcSpinner(color: KimoColor.red, size: 11, lineWidth: 1.6)
                Text("停止中")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KimoColor.red.opacity(0.85))
            }
            .padding(.horizontal, 12)
            .frame(height: 33)
            .background(KimoColor.stopTintFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(KimoColor.stopTintStroke, lineWidth: 1)
            }
            .fixedSize()
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
        }
    }

    @ViewBuilder
    private var compactControls: some View {
        if job.busy {
            Button {
                KimoHaptics.action()
                stopTarget = job.number
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 9.5, weight: .bold))
                    Text(job.stopping ? "停止中" : job.number.map { "停止 #\($0)" } ?? "等待中")
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                }
                .foregroundStyle(KimoColor.red)
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(
                    hovering ? KimoColor.stopTintHover : KimoColor.stopTintFill,
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(KimoColor.stopTintStroke, lineWidth: 1)
                }
            }
            .buttonStyle(PressScaleStyle(scale: 0.96))
            .onHover { hovering = $0 }
            .fixedSize()
            .disabled(job.stopping || job.number == nil || job.current?.building != true)
        } else {
            Button {
                KimoHaptics.action()
                store.start(job)
            } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(job.canStart ? KimoColor.blue : KimoColor.dim)
                    .frame(width: 26, height: 26)
                    .background(
                        job.canStart ? (hovering ? KimoColor.blue.opacity(0.22) : KimoColor.select) : KimoColor.hover,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                    .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: hovering)
            }
            .buttonStyle(PressScaleStyle(scale: 0.94))
            .onHover { hovering = $0 }
            .fixedSize()
            .disabled(!job.canStart)
            .accessibilityLabel("构建 \(job.project.name)")
            .help(job.startBlocker ?? "构建 \(job.project.branch)")
        }
    }
}
