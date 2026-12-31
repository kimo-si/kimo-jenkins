import SwiftUI

struct RunProgress: View {
    let build: Build
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let progress = build.progress(at: context.date)
            if compact {
                HStack(spacing: 9) {
                    RunProgressTrack(progress: progress, height: 4)
                    HStack(spacing: 6) {
                        Text(build.time(at: context.date))
                            .font(.system(size: 11.5))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(KimoColor.sub)
                            .fixedSize()
                        if let progress {
                            Text("约 \(Int(progress * 100))%")
                                .font(.system(size: 11.5, weight: .semibold))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(KimoColor.blue)
                                .fixedSize()
                        }
                    }
                    .animation(KimoMotion.resolve(.easeOut(duration: 0.25), reduceMotion: reduceMotion), value: context.date)
                }
            } else {
                VStack(spacing: 9) {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(KimoColor.dim)
                            Text(build.branch ?? "#\(build.number)")
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(KimoColor.sub)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(build.branch ?? "")
                        }
                        Spacer(minLength: 8)
                        HStack(spacing: 8) {
                            HStack(spacing: 5) {
                                Image(systemName: "clock")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(KimoColor.dim)
                                Text(build.time(at: context.date))
                                    .font(.system(size: 13))
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                    .foregroundStyle(KimoColor.sub)
                                    .fixedSize()
                            }
                            if let progress {
                                KimoSeparator(height: 12)
                                Text("约 \(Int(progress * 100))%")
                                    .font(.system(size: 13, weight: .semibold))
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                    .foregroundStyle(KimoColor.blue)
                                    .fixedSize()
                            }
                        }
                        .animation(KimoMotion.resolve(.easeOut(duration: 0.25), reduceMotion: reduceMotion), value: context.date)
                    }

                    RunProgressTrack(progress: progress, height: 6)
                }
            }
        }
    }
}

struct RunProgressTrack: View {
    let progress: Double?
    var height: CGFloat = 6
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wavePhase: CGFloat = -0.35

    var body: some View {
        GeometryReader { geo in
            let width = max(0, geo.size.width)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(KimoColor.hover2)

                if let progress {
                    let fillWidth = max(height * 1.5, width * min(1, max(0.02, progress)))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    KimoColor.hex(0x5279FC),
                                    KimoColor.hex(0x63AEFF),
                                    KimoColor.hex(0x83DAFF),
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: fillWidth)
                        .overlay {
                            ShimmerOverlay(active: true, tint: .white, opacity: 0.42, duration: 2.5)
                                .clipShape(.capsule)
                        }
                        .animation(
                            KimoMotion.resolve(.easeOut(duration: 0.45), reduceMotion: reduceMotion),
                            value: fillWidth
                        )
                } else {
                    let waveWidth = max(48, width * 0.34)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    KimoColor.hex(0x5279FC, alpha: 0.15),
                                    KimoColor.hex(0x63AEFF),
                                    KimoColor.hex(0x83DAFF, alpha: 0.9),
                                    KimoColor.hex(0x5279FC, alpha: 0.15),
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: waveWidth)
                        .offset(x: reduceMotion ? (width - waveWidth) / 2 : wavePhase * (width + waveWidth) - waveWidth)
                        .onAppear {
                            guard !reduceMotion else { return }
                            wavePhase = 0
                            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                                wavePhase = 1
                            }
                        }
                }
            }
            .clipShape(.capsule)
        }
        .frame(height: height)
    }
}

struct RunProgressIndeterminateBar: View {
    var body: some View {
        RunProgressTrack(progress: nil, height: 6)
    }
}
