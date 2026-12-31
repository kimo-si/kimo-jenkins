import SwiftUI

struct OnboardingView: View {
    let store: Workspace
    let switchDemo: () -> Void
    @State private var floating = false
    @State private var hoveredCard: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            // Subtle ambient radial glow matching mockup .welcome
            RadialGradient(
                colors: [
                    KimoColor.hex(0x5491FF, alpha: scheme == .dark ? 0.14 : 0.08),
                    .clear,
                ],
                center: UnitPoint(x: 0.5, y: 0.34),
                startRadius: 12,
                endRadius: 270
            )
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                // Crisp emblem tile
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 84, height: 84)
                        .shadow(color: KimoColor.hex(0x457BE6, alpha: scheme == .dark ? 0.24 : 0.16), radius: 26, y: 10)

                    Image(nsImage: JenkinsLogo.image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 68, height: 68)
                }
                .offset(y: floating && !reduceMotion ? -4 : 1)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                        floating = true
                    }
                }

                Text("欢迎使用 Kimo Jenkins")
                    .font(.system(size: 25, weight: .semibold))
                    .tracking(-0.6)
                    .foregroundStyle(KimoColor.fg)
                    .padding(.top, 18)

                Text(store.accountError ?? store.server?.address ?? "连接你的 Jenkins 服务器，或先体验离线演示")
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .font(.system(size: 14))
                    .foregroundStyle(store.accountError != nil ? KimoColor.amber : KimoColor.sub)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                    .padding(.top, 7)

                Spacer().frame(height: 22)

                if store.accountError != nil {
                    VStack(spacing: 12) {
                        Button {
                            KimoHaptics.action()
                            Task { await store.authorizeSavedAccount() }
                        } label: {
                            HStack(spacing: 8) {
                                if store.authorizing {
                                    KimoArcSpinner(color: .white, size: 13, lineWidth: 1.8)
                                } else {
                                    Image(systemName: "key.fill")
                                }
                                Text(store.authorizing ? "正在等待钥匙串授权…" : "授权并连接已保存的账号")
                            }
                            .frame(minWidth: 230)
                        }
                        .buttonStyle(KimoPrimaryButtonStyle(height: 38, horizontalPadding: 18))
                        .disabled(store.authorizing)

                        HStack(spacing: 14) {
                            OpenSettings(store: store)
                                .buttonStyle(.link)
                                .foregroundStyle(KimoColor.blue)
                                .disabled(store.authorizing)
                            Text("·").foregroundStyle(KimoColor.dim)
                            Button("体验离线演示", action: switchDemo)
                                .buttonStyle(.link)
                                .foregroundStyle(KimoColor.blue)
                                .disabled(store.authorizing)
                        }
                        .font(.system(size: 13))
                    }
                } else {
                    VStack(spacing: 12) {
                        actionCard(
                            id: "connect",
                            title: "连接 Jenkins",
                            subtitle: "输入服务器地址、用户名和 API Token",
                            symbol: "globe"
                        ) {
                            KimoHaptics.action()
                            store.showSettings = true
                        }

                        actionCard(
                            id: "demo",
                            title: "体验离线演示",
                            subtitle: "无需网络，体验构建、日志与历史回看",
                            symbol: "play.fill"
                        ) {
                            KimoHaptics.action()
                            switchDemo()
                        }
                    }
                }

                Text("实时流式日志   ·   阶段定位   ·   ⌘K 命令面板   ·   终端主题")
                    .font(.system(size: 12.5))
                    .foregroundStyle(KimoColor.dim)
                    .padding(.top, 26)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 34)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func actionCard(
        id: String,
        title: String,
        subtitle: String,
        symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredCard == id
        return Button(action: action) {
            HStack(spacing: 13) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(KimoColor.blue)
                    .frame(width: 40, height: 40)
                    .background(KimoColor.select, in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(KimoColor.fg)
                    Text(subtitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(KimoColor.sub)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(isHovered ? KimoColor.blue : KimoColor.dim)
                    .offset(x: isHovered && !reduceMotion ? 3 : 0)
            }
            .padding(15)
            .frame(width: 388)
            .background(
                isHovered ? KimoColor.hover2 : KimoColor.hover,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isHovered ? KimoColor.blue : KimoColor.stroke, lineWidth: 1)
            }
            .offset(y: isHovered && !reduceMotion ? -2 : 0)
            .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PressScaleStyle(scale: 0.985))
        .onHover { inside in
            hoveredCard = inside ? id : (hoveredCard == id ? nil : hoveredCard)
        }
        .disabled(store.authorizing)
    }
}
