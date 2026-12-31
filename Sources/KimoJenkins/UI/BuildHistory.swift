import SwiftUI

struct BuildHistory: View {
    let builds: [Build]
    var active: Bool = true
    let select: (Build) -> Void
    @State private var hoveredBuild: Int?
    @State private var hoveredBar: Build?
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let finished = builds.filter(\.finished)
        VStack(alignment: .leading, spacing: 10) {
            if !finished.isEmpty {
                statsHeader(finished: finished)
            }

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(builds.enumerated()), id: \.element.id) { index, build in
                        historyRow(build: build, isLast: index == builds.count - 1)
                    }
                }
                .padding(.bottom, 12)
            }
            .overlay {
                if builds.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "clock.badge.questionmark")
                            .font(.system(size: 22, weight: .light))
                            .foregroundStyle(KimoColor.muted)
                        Text("暂无构建记录")
                            .font(.system(size: 13.5))
                            .foregroundStyle(KimoColor.dim)
                    }
                }
            }
        }
        .onAppear {
            if active {
                appeared = true
            }
        }
        .onChange(of: active) { _, isActive in
            if isActive {
                if reduceMotion {
                    appeared = true
                } else {
                    appeared = false
                    withAnimation(KimoMotion.smooth.delay(0.04)) {
                        appeared = true
                    }
                }
            } else {
                appeared = false
            }
        }
    }

    private func statsHeader(finished: [Build]) -> some View {
        let successes = finished.count(where: { $0.status == "SUCCESS" })
        let rate = Double(successes) / Double(finished.count)
        let averageSeconds = finished.map { $0.elapsed(at: .now) }.reduce(0, +) / Double(finished.count)
        let avgText = Duration.seconds(averageSeconds).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2)))
        let chronological = Array(finished.prefix(24).reversed())
        let maxDuration = max(1, chronological.map { $0.elapsed(at: .now) }.max() ?? 1)
        let gaugeColor: Color = rate >= 0.8 ? KimoColor.green : rate >= 0.5 ? KimoColor.amber : KimoColor.red

        return HStack(spacing: 18) {
            // Success rate donut gauge
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(KimoColor.stroke, lineWidth: 5)
                    Circle()
                        .trim(from: 0, to: appeared ? rate : 0)
                        .stroke(gaugeColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(KimoMotion.resolve(KimoMotion.smooth, reduceMotion: reduceMotion), value: rate)
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(rate, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 18, weight: .semibold).monospacedDigit())
                        .foregroundStyle(KimoColor.fg)
                        .contentTransition(.numericText())
                    Text("最近 \(finished.count) 次成功率")
                        .font(.system(size: 12))
                        .foregroundStyle(KimoColor.dim)
                }
            }

            KimoSeparator(height: 30)

            // Average duration metric
            VStack(alignment: .leading, spacing: 2) {
                Text(avgText)
                    .font(.system(size: 18, weight: .semibold).monospacedDigit())
                    .foregroundStyle(KimoColor.fg)
                Text("平均耗时")
                    .font(.system(size: 12))
                    .foregroundStyle(KimoColor.dim)
            }

            Spacer(minLength: 8)

            // Interactive Duration + Status Bar Chart
            VStack(alignment: .trailing, spacing: 5) {
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(chronological) { build in
                        let normalized = max(0.24, build.elapsed(at: .now) / maxDuration)
                        let barHeight = 8 + normalized * 26
                        let color = statusColor(for: build.status)
                        let isBarHovered = hoveredBar?.id == build.id

                        Button {
                            KimoHaptics.tap()
                            select(build)
                        } label: {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(color.opacity(isBarHovered ? 1.0 : 0.82))
                                .frame(width: 12, height: appeared ? barHeight : 4)
                                .offset(y: isBarHovered && !reduceMotion ? -3 : 0)
                                .shadow(color: isBarHovered ? color.opacity(0.45) : .clear, radius: 5, y: 2)
                                .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: isBarHovered)
                        }
                        .buttonStyle(.plain)
                        .onHover { inside in
                            hoveredBar = inside ? build : (hoveredBar?.id == build.id ? nil : hoveredBar)
                        }
                        .help("#\(build.number) · \(build.time(at: .now))")
                        .accessibilityLabel("#\(build.number) · \(build.status)")
                    }
                }
                .frame(height: 36, alignment: .bottom)

                Group {
                    if let hoveredBar {
                        Text("#\(hoveredBar.number) · \(hoveredBar.time(at: .now)) · \(hoveredBar.branch ?? "—")")
                            .foregroundStyle(KimoColor.sub)
                    } else {
                        Text("悬停查看耗时 · 点击跳转日志")
                            .foregroundStyle(KimoColor.dim)
                    }
                }
                .font(.system(size: 11.5).monospacedDigit())
                .lineLimit(1)
                .contentTransition(.opacity)
                .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: hoveredBar?.id)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .kimoPanel(cornerRadius: 12)
    }

    private func historyRow(build: Build, isLast: Bool) -> some View {
        let isHovered = hoveredBuild == build.id

        return Button {
            KimoHaptics.tap()
            select(build)
        } label: {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            Text("#\(build.number)")
                                .font(.system(size: 14.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(KimoColor.fg)
                                .fixedSize()

                            StatusBadge(build: build)
                                .frame(minWidth: 88, alignment: .leading)

                            HStack(spacing: 5) {
                                Image(systemName: "arrow.triangle.branch")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(KimoColor.dim)
                                Text(build.branch ?? "—")
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundStyle(KimoColor.sub)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            .help(build.branch ?? "")
                        }

                        if build.author != nil || build.commit != nil {
                            HStack(spacing: 8) {
                                if let author = build.author {
                                    HStack(spacing: 5) {
                                        Image(systemName: "person")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(KimoColor.dim)
                                        Text(author)
                                            .help(author)
                                    }
                                }
                                if build.author != nil && build.commit != nil {
                                    KimoSeparator(height: 11)
                                }
                                if let message = build.commit {
                                    Text(message)
                                        .truncationMode(.tail)
                                        .help(message)
                                }
                            }
                            .font(.system(size: 12.5))
                            .foregroundStyle(KimoColor.dim)
                            .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 10)

                    VStack(alignment: .trailing, spacing: 5) {
                        Text(build.time(at: .now))
                            .font(.system(size: 13).monospacedDigit())
                            .foregroundStyle(KimoColor.sub)
                        Text(build.date, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                            .font(.system(size: 11.5))
                            .foregroundStyle(KimoColor.dim)
                    }
                    .fixedSize()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isHovered ? KimoColor.fg : KimoColor.dim)
                        .offset(x: isHovered && !reduceMotion ? 3 : 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .background {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(isHovered ? KimoColor.hover : .clear)
                }
                .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: isHovered)

                if !isLast {
                    Rectangle()
                        .fill(KimoColor.line)
                        .frame(height: 1)
                        .padding(.horizontal, 10)
                }
            }
        }
        .buttonStyle(PressScaleStyle(scale: 0.992))
        .onHover { inside in
            hoveredBuild = inside ? build.id : (hoveredBuild == build.id ? nil : hoveredBuild)
        }
    }
}
