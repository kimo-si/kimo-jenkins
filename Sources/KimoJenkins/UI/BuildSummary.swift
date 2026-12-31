import SwiftUI

struct BuildSummary: View {
    let job: Job
    let run: Build?
    let historical: Bool
    let demo: Bool
    let log: LogSession
    let latest: () -> Void
    let jump: (Int) -> Void
    @State private var expanded = false
    @State private var flashAccent: Color?
    @State private var linkHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isLive: Bool {
        if let run { return !run.finished }
        return job.busy
    }

    private var cardAccent: Color? {
        if historical { return KimoColor.amber }
        if let flashAccent { return flashAccent }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if historical {
                HStack(spacing: 9) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KimoColor.amber)
                    Text(historicalLabel)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KimoColor.amber)
                        .lineLimit(1)

                    if job.busy {
                        HStack(spacing: 5) {
                            PulseDot(color: KimoColor.blue, size: 5.5)
                            Text(job.number.map { "#\($0) 构建中" } ?? "新任务排队中")
                                .font(.system(size: 12.5, weight: .medium))
                                .monospacedDigit()
                        }
                        .foregroundStyle(KimoColor.blue)
                    }

                    Spacer(minLength: 8)

                    if let branch = run?.branch, !job.busy, job.choices.contains(branch) {
                        Button("使用此分支") {
                            KimoHaptics.tap()
                            job.select(branch)
                        }
                        .buttonStyle(KimoSecondaryButtonStyle(height: 28, horizontalPadding: 10))
                        .disabled(job.project.branch == branch)
                    }
                    Button("返回最新") {
                        KimoHaptics.tap()
                        latest()
                    }
                    .buttonStyle(KimoSecondaryButtonStyle(height: 28, horizontalPadding: 10))
                }
                .padding(.bottom, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            // Top summary header row
            HStack(spacing: 10) {
                if let run {
                    Text("#\(run.number)")
                        .font(.system(size: 21, weight: .semibold))
                        .tracking(-0.55)
                        .foregroundStyle(KimoColor.fg)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .fixedSize()

                    StatusBadge(job: job, build: run).fixedSize()

                    if run.finished {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(KimoColor.dim)
                            Text(run.branch ?? "—")
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(KimoColor.sub)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .help(run.branch ?? "")
                    }

                    Spacer(minLength: 6)

                    if run.finished {
                        HStack(spacing: 5) {
                            Image(systemName: "clock")
                                .font(.system(size: 12.5))
                                .foregroundStyle(KimoColor.dim)
                            Text(run.time(at: .now))
                                .font(.system(size: 13))
                                .monospacedDigit()
                                .foregroundStyle(KimoColor.sub)
                        }
                        .fixedSize()
                        KimoSeparator(height: 14)
                    }

                    Text(run.date, format: .dateTime.month().day().hour().minute())
                        .font(.system(size: 13))
                        .monospacedDigit()
                        .foregroundStyle(KimoColor.sub)
                        .fixedSize()
                } else {
                    if job.busy {
                        StatusBadge(job: job).fixedSize()
                        Text(job.project.branch)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(KimoColor.sub)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else if job.loading {
                        PulseDot(color: KimoColor.blue, size: 6)
                        Text("正在读取构建…")
                            .font(.system(size: 13.5))
                            .foregroundStyle(KimoColor.sub)
                    } else {
                        StatusBadge(job: job).fixedSize()
                        Text(job.message ?? (job.project.branch.isEmpty ? "暂无构建记录" : job.project.branch))
                            .font(.system(size: 13, design: job.message == nil && !job.project.branch.isEmpty ? .monospaced : .default))
                            .foregroundStyle(KimoColor.sub)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(job.message ?? "")
                    }
                    Spacer(minLength: 6)
                }

                if !demo, let address = job.api?.address, let url = URL(string: address + (run.map { "\($0.number)/console" } ?? "")) {
                    Link(destination: url) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(linkHovering ? KimoColor.fg : KimoColor.sub)
                            .frame(width: 28, height: 28)
                            .background(
                                linkHovering ? KimoColor.hover : .clear,
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: linkHovering)
                    }
                    .onHover { linkHovering = $0 }
                    .help("在 Jenkins 打开")
                }

                if run != nil {
                    Button {
                        KimoHaptics.tap()
                        withAnimation(KimoMotion.resolve(KimoMotion.morph, reduceMotion: reduceMotion)) {
                            expanded.toggle()
                        }
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                    }
                    .buttonStyle(KimoIconButtonStyle(size: 28))
                    .accessibilityLabel(expanded ? "收起摘要" : "展开摘要")
                    .help(expanded ? "收起摘要" : "展开摘要")
                }
            }
            .lineLimit(1)

            if let run {
                if !run.finished {
                    RunProgress(build: run)
                        .padding(.top, 12)
                }

                if expanded {
                    HStack(spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "person")
                                .font(.system(size: 12.5))
                                .foregroundStyle(KimoColor.dim)
                            Text(run.author ?? "触发人未知")
                                .lineLimit(1)
                                .help(run.author ?? "")
                        }
                        KimoSeparator(height: 12)
                        HStack(spacing: 6) {
                            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                                .font(.system(size: 12.5))
                                .foregroundStyle(KimoColor.dim)
                            Text(run.commit ?? "无提交信息")
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .help(run.commit ?? "")
                        }
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(KimoColor.sub)
                    .padding(.top, 13)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                PipelineStepper(stages: log.source.stages, run: run, jump: jump)
                    .padding(.top, 15)
            } else if job.busy {
                RunProgressIndeterminateBar()
                    .padding(.top, 12)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kimoPanel(cornerRadius: 15, live: isLive, accent: cardAccent)
        .animation(KimoMotion.resolve(KimoMotion.morph, reduceMotion: reduceMotion), value: historical)
        .animation(KimoMotion.resolve(.easeInOut(duration: 0.4), reduceMotion: reduceMotion), value: flashAccent)
        .animation(KimoMotion.resolve(.easeInOut(duration: 0.35), reduceMotion: reduceMotion), value: isLive)
        .onChange(of: run?.status) { oldValue, newValue in
            guard oldValue == "RUNNING", let newValue, newValue != "RUNNING" else { return }
            let color = statusColor(for: newValue)
            KimoHaptics.action()
            flashAccent = color
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1200))
                if flashAccent == color { flashAccent = nil }
            }
        }
    }

    private var historicalLabel: String {
        if let latestNumber = job.current?.number {
            return "正在查看历史 · 最新 #\(latestNumber)"
        }
        return "正在查看历史"
    }
}
