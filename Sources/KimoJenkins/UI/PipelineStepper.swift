import SwiftUI

struct PipelineStepper: View {
    let stages: [LogBuffer.Stage]
    let run: Build
    let jump: (Int) -> Void
    @State private var hoveredStage: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Keep a strictly fixed height so the tab bar below never shifts when stages arrive.
        HStack(spacing: 12) {
            Group {
                if stages.isEmpty {
                    HStack(spacing: 7) {
                        if !run.finished {
                            KimoArcSpinner(color: KimoColor.blue, size: 12, lineWidth: 1.6)
                        }
                        Text(run.finished ? "未识别到阶段标记" : "等待阶段标记…")
                            .font(.system(size: 12.5))
                            .foregroundStyle(KimoColor.dim)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(stages.enumerated()), id: \.element.id) { index, stage in
                                if index > 0 {
                                    connector(active: !run.finished && index == stages.count - 1)
                                }
                                stageNode(stage: stage, index: index)
                            }
                        }
                        .padding(.vertical, 1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 10) {
                KimoSeparator(height: 14)
                Text("日志定位")
                    .font(.system(size: 11.5))
                    .foregroundStyle(KimoColor.dim)
                    .fixedSize()
                    .help("仅根据已收到的日志识别阶段")
            }
        }
        .frame(height: 29)
        .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: stages.map(\.id))
    }

    private enum StageState {
        case active
        case failed
        case done
    }

    private func state(for index: Int) -> StageState {
        let isLast = index == stages.count - 1
        if !run.finished && isLast { return .active }
        if run.finished && isLast && (run.status == "FAILURE" || run.status == "ABORTED") { return .failed }
        return .done
    }

    private func connector(active: Bool) -> some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(active ? KimoColor.blue.opacity(0.24) : KimoColor.stroke)
                .frame(width: 50, height: active ? 2 : 1)
            if active {
                Capsule()
                    .fill(KimoColor.blue)
                    .frame(width: 50, height: 2)
                    .overlay {
                        ShimmerOverlay(active: true, tint: .white, opacity: 0.72, duration: 1.25)
                    }
                    .clipShape(.capsule)
            }
        }
        .animation(KimoMotion.resolve(KimoMotion.smooth, reduceMotion: reduceMotion), value: active)
    }

    @ViewBuilder
    private func stageNode(stage: LogBuffer.Stage, index: Int) -> some View {
        let stageState = state(for: index)
        let isHovered = hoveredStage == stage.id
        let nodeColor: Color =
            switch stageState {
            case .active: KimoColor.blue
            case .failed: KimoColor.red
            case .done: KimoColor.green
            }
        let labelColor: Color =
            switch stageState {
            case .active: KimoColor.blue
            case .failed: KimoColor.red
            case .done: isHovered ? KimoColor.fg : KimoColor.sub
            }

        Button {
            KimoHaptics.tap()
            jump(stage.line)
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(nodeColor.opacity(isHovered ? 0.20 : 0.13))
                        .frame(width: 21, height: 21)

                    switch stageState {
                    case .active:
                        KimoArcSpinner(color: KimoColor.blue, size: 12, lineWidth: 1.7)
                            .transition(.scale(scale: 0.7).combined(with: .opacity))
                    case .failed:
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(KimoColor.red)
                            .symbolEffect(.bounce, value: stageState)
                            .transition(.scale(scale: 0.7).combined(with: .opacity))
                    case .done:
                        Image(systemName: "checkmark")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(KimoColor.green)
                            .symbolEffect(.bounce, value: stageState)
                            .transition(.scale(scale: 0.7).combined(with: .opacity))
                    }
                }
                .animation(KimoMotion.resolve(KimoMotion.bouncy, reduceMotion: reduceMotion), value: stageState)

                Text(stage.id)
                    .font(.system(size: 13, weight: stageState == .active ? .semibold : .medium))
                    .foregroundStyle(labelColor)
                    .fixedSize()
            }
            .padding(.horizontal, 6)
            .frame(height: 28)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isHovered ? KimoColor.hover : .clear)
            }
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PressScaleStyle(scale: 0.96))
        .onHover { inside in
            hoveredStage = inside ? stage.id : (hoveredStage == stage.id ? nil : hoveredStage)
        }
        .help("根据日志定位到第 \(stage.line) 行 · \(stage.id)")
        .transition(.scale(scale: 0.86).combined(with: .opacity))
    }
}
