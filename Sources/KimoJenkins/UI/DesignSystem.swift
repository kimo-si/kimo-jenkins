import AppKit
import SwiftUI

// MARK: - Color System (Calibrated Graphite Dark + Cool Porcelain Light)

enum KimoColor {
    static func adaptive(dark: UInt32, light: UInt32, darkAlpha: Double = 1, lightAlpha: Double = 1) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                let hex = isDark ? dark : light
                let alpha = isDark ? darkAlpha : lightAlpha
                return NSColor(
                    srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
                    green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                    blue: CGFloat(hex & 0xFF) / 255.0,
                    alpha: alpha
                )
            }
        )
    }

    static func hex(_ value: UInt32, alpha: Double = 1) -> Color {
        Color(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255.0,
            green: Double((value >> 8) & 0xFF) / 255.0,
            blue: Double(value & 0xFF) / 255.0,
            opacity: alpha
        )
    }

    // Surfaces
    static let bg = adaptive(dark: 0x181A1F, light: 0xFCFCFD)
    static let panel = adaptive(dark: 0x1C1E25, light: 0xF5F6F9)
    static let side = adaptive(dark: 0x22242C, light: 0xEFF1F6)
    static let glass = adaptive(dark: 0x1A1F2D, light: 0xF9FBFF, darkAlpha: 0.92, lightAlpha: 0.96)
    static let inset = adaptive(dark: 0x0B0D13, light: 0xFFFFFF, darkAlpha: 0.30, lightAlpha: 0.68)

    // Typography
    static let fg = adaptive(dark: 0xF2F4F9, light: 0x1C2231)
    static let sub = adaptive(dark: 0xAEB5C5, light: 0x4F596B)
    static let dim = adaptive(dark: 0x858D9E, light: 0x697589)
    static let muted = adaptive(dark: 0x686F81, light: 0x737D8E)

    // Hairlines & Controls
    static let line = adaptive(dark: 0xFFFFFF, light: 0x152142, darkAlpha: 0.08, lightAlpha: 0.08)
    static let stroke = adaptive(dark: 0xFFFFFF, light: 0x152142, darkAlpha: 0.125, lightAlpha: 0.14)
    static let edge = adaptive(dark: 0xFFFFFF, light: 0x112544, darkAlpha: 0.16, lightAlpha: 0.14)
    static let edgeHighlight = adaptive(dark: 0xFFFFFF, light: 0xFFFFFF, darkAlpha: 0.08, lightAlpha: 0.75)
    static let hover = adaptive(dark: 0xFFFFFF, light: 0x23376E, darkAlpha: 0.05, lightAlpha: 0.045)
    static let hover2 = adaptive(dark: 0xFFFFFF, light: 0x23376E, darkAlpha: 0.08, lightAlpha: 0.075)
    static let select = adaptive(dark: 0x739AFF, light: 0x3F70F3, darkAlpha: 0.14, lightAlpha: 0.10)
    static let selectStroke = adaptive(dark: 0x689FFF, light: 0x3F70F3, darkAlpha: 0.18, lightAlpha: 0.18)
    static let segmentActive = adaptive(dark: 0xFFFFFF, light: 0xE6EBFA, darkAlpha: 0.09, lightAlpha: 1.0)
    static let segmentActiveText = adaptive(dark: 0xF2F4F9, light: 0x325FCE)

    // Semantic Accents
    static let blue = adaptive(dark: 0x87ACFF, light: 0x325FCE)
    static let brand = adaptive(dark: 0x537FF6, light: 0x346BEA)
    static let green = adaptive(dark: 0x56D6A4, light: 0x12895F)
    static let amber = adaptive(dark: 0xEEB467, light: 0xA4620D)
    static let red = adaptive(dark: 0xFF8083, light: 0xC93D4B)
    static let purple = adaptive(dark: 0xBC9AF5, light: 0x8452BD)
    static let cyan = adaptive(dark: 0x7DCFEC, light: 0x107C94)

    // Primary & Danger Button Surfaces
    static let primaryTop = hex(0x6995FF)
    static let primaryBottom = hex(0x4374E9)
    static let primaryHoverTop = hex(0x7AA7FF)
    static let primaryHoverBottom = hex(0x5182FA)
    static let dangerSolid = hex(0xDB464F)
    static let dangerHover = hex(0xE6545D)
    static let stopTintFill = adaptive(dark: 0xE26A6A, light: 0xC93D4B, darkAlpha: 0.09, lightAlpha: 0.07)
    static let stopTintHover = adaptive(dark: 0xE26A6A, light: 0xC93D4B, darkAlpha: 0.16, lightAlpha: 0.12)
    static let stopTintStroke = adaptive(dark: 0xE26A6A, light: 0xC93D4B, darkAlpha: 0.28, lightAlpha: 0.26)

    // Ambient Glows
    static let liveBorder = adaptive(dark: 0x6497FF, light: 0x6497FF, darkAlpha: 0.22, lightAlpha: 0.28)
    static let liveGlow = adaptive(dark: 0x5184FF, light: 0x5184FF, darkAlpha: 0.11, lightAlpha: 0.08)
    static let summaryTint = adaptive(dark: 0x599AFF, light: 0x599AFF, darkAlpha: 0.05, lightAlpha: 0.035)
    static let sidebarTint = adaptive(dark: 0x7282C8, light: 0x7282C8, darkAlpha: 0.055, lightAlpha: 0.045)

    // Backdrop scrims
    static let sheetScrim = adaptive(dark: 0x0A1022, light: 0x0A1022, darkAlpha: 0.34, lightAlpha: 0.18)
    static let popoverScrim = Color.black.opacity(0.05)

    static let sheetGradient = LinearGradient(
        colors: [panel, bg],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - Motion Tokens

enum KimoMotion {
    static let hover = Animation.easeOut(duration: 0.12)
    static let quick = Animation.easeOut(duration: 0.16)
    static let press = Animation.spring(response: 0.18, dampingFraction: 0.78)
    static let snappy = Animation.spring(response: 0.24, dampingFraction: 0.84)
    static let panel = Animation.spring(response: 0.28, dampingFraction: 0.82)
    static let morph = Animation.spring(response: 0.32, dampingFraction: 0.80)
    static let smooth = Animation.spring(response: 0.38, dampingFraction: 0.88)
    static let bouncy = Animation.spring(response: 0.34, dampingFraction: 0.66)

    static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

// MARK: - Tactile Feedback

@MainActor
enum KimoHaptics {
    static func tap() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    static func level() {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
    }

    static func action() {
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .default)
    }
}

// MARK: - App Appearance

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }

    var symbol: String {
        switch self {
        case .system: "laptopcomputer"
        case .light: "sun.max.fill"
        case .dark: "moon.stars.fill"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

// MARK: - Terminal Themes

enum TerminalTheme: String, CaseIterable, Identifiable {
    case midnight
    case tokyoNight
    case catppuccin
    case githubDark
    case paperLight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .midnight: "午夜蓝"
        case .tokyoNight: "Tokyo Night"
        case .catppuccin: "Catppuccin"
        case .githubDark: "GitHub Dark"
        case .paperLight: "纸白浅色"
        }
    }

    var isLight: Bool { self == .paperLight }

    var backgroundNS: NSColor {
        switch self {
        case .midnight: NSColor(srgbRed: 0.078, green: 0.094, blue: 0.125, alpha: 1) // #141820
        case .tokyoNight: NSColor(srgbRed: 0.102, green: 0.106, blue: 0.149, alpha: 1) // #1A1B26
        case .catppuccin: NSColor(srgbRed: 0.118, green: 0.118, blue: 0.180, alpha: 1) // #1E1E2E
        case .githubDark: NSColor(srgbRed: 0.051, green: 0.067, blue: 0.090, alpha: 1) // #0D1117
        case .paperLight: NSColor(srgbRed: 0.976, green: 0.980, blue: 0.988, alpha: 1) // #F9FAFC
        }
    }

    var gutterNS: NSColor { backgroundNS }

    var gutterTextNS: NSColor {
        isLight
            ? NSColor(srgbRed: 0.467, green: 0.502, blue: 0.584, alpha: 1) // #778095
            : NSColor(srgbRed: 0.475, green: 0.525, blue: 0.612, alpha: 1) // #79869C
    }

    var gutterDividerNS: NSColor {
        NSColor(srgbRed: 0.533, green: 0.620, blue: 0.710, alpha: isLight ? 0.18 : 0.17) // #889eb52b
    }

    var normalNS: NSColor {
        switch self {
        case .midnight: NSColor(srgbRed: 0.890, green: 0.890, blue: 0.890, alpha: 1) // #E3E3E3
        case .tokyoNight: NSColor(srgbRed: 0.753, green: 0.792, blue: 0.961, alpha: 1) // #C0CAF5
        case .catppuccin: NSColor(srgbRed: 0.804, green: 0.839, blue: 0.957, alpha: 1) // #CDD6F4
        case .githubDark: NSColor(srgbRed: 0.902, green: 0.929, blue: 0.953, alpha: 1) // #E6EDF3
        case .paperLight: NSColor(srgbRed: 0.141, green: 0.161, blue: 0.184, alpha: 1) // #24292F
        }
    }

    var errorNS: NSColor {
        switch self {
        case .midnight: NSColor(srgbRed: 1.0, green: 0.549, blue: 0.529, alpha: 1) // #FF8C87
        case .tokyoNight: NSColor(srgbRed: 0.969, green: 0.463, blue: 0.557, alpha: 1) // #F7768E
        case .catppuccin: NSColor(srgbRed: 0.953, green: 0.545, blue: 0.659, alpha: 1) // #F38BA8
        case .githubDark: NSColor(srgbRed: 1.0, green: 0.482, blue: 0.447, alpha: 1) // #FF7B72
        case .paperLight: NSColor(srgbRed: 0.812, green: 0.133, blue: 0.180, alpha: 1) // #CF222E
        }
    }

    var warningNS: NSColor {
        switch self {
        case .midnight: NSColor(srgbRed: 1.0, green: 0.780, blue: 0.369, alpha: 1) // #FFC75E
        case .tokyoNight: NSColor(srgbRed: 0.878, green: 0.686, blue: 0.408, alpha: 1) // #E0AF68
        case .catppuccin: NSColor(srgbRed: 0.976, green: 0.886, blue: 0.686, alpha: 1) // #F9E2AF
        case .githubDark: NSColor(srgbRed: 0.824, green: 0.600, blue: 0.133, alpha: 1) // #D29922
        case .paperLight: NSColor(srgbRed: 0.604, green: 0.404, blue: 0.0, alpha: 1) // #9A6700
        }
    }

    var successNS: NSColor {
        switch self {
        case .midnight: NSColor(srgbRed: 0.380, green: 0.878, blue: 0.671, alpha: 1) // #61E0AB
        case .tokyoNight: NSColor(srgbRed: 0.620, green: 0.808, blue: 0.416, alpha: 1) // #9ECE6A
        case .catppuccin: NSColor(srgbRed: 0.651, green: 0.890, blue: 0.631, alpha: 1) // #A6E3A1
        case .githubDark: NSColor(srgbRed: 0.247, green: 0.725, blue: 0.314, alpha: 1) // #3FB950
        case .paperLight: NSColor(srgbRed: 0.102, green: 0.498, blue: 0.216, alpha: 1) // #1A7F37
        }
    }

    var stepNS: NSColor {
        switch self {
        case .midnight: NSColor(srgbRed: 0.541, green: 0.761, blue: 1.0, alpha: 1) // #8AC2FF
        case .tokyoNight: NSColor(srgbRed: 0.478, green: 0.635, blue: 0.969, alpha: 1) // #7AA2F7
        case .catppuccin: NSColor(srgbRed: 0.537, green: 0.706, blue: 0.980, alpha: 1) // #89B4FA
        case .githubDark: NSColor(srgbRed: 0.345, green: 0.651, blue: 1.0, alpha: 1) // #58A6FF
        case .paperLight: NSColor(srgbRed: 0.035, green: 0.412, blue: 0.855, alpha: 1) // #0969DA
        }
    }

    var errorRowTintNS: NSColor {
        isLight
            ? NSColor(srgbRed: 0.843, green: 0.271, blue: 0.333, alpha: 0.07)
            : NSColor(srgbRed: 0.843, green: 0.271, blue: 0.333, alpha: 0.09)
    }

    var stepBannerNS: NSColor {
        stepNS.withAlphaComponent(isLight ? 0.06 : 0.07)
    }

    var matchHighlightNS: NSColor {
        NSColor(srgbRed: 1.0, green: 0.737, blue: 0.357, alpha: isLight ? 0.34 : 0.27) // #ffbc5b45
    }

    var activeHighlightNS: NSColor {
        NSColor(srgbRed: 1.0, green: 0.706, blue: 0.333, alpha: 0.95) // #ffb455
    }

    var activeHighlightForegroundNS: NSColor {
        NSColor(srgbRed: 0.082, green: 0.082, blue: 0.082, alpha: 1) // #151515
    }

    var flashHighlightNS: NSColor {
        NSColor(srgbRed: 0.325, green: 0.541, blue: 1.0, alpha: isLight ? 0.16 : 0.18) // #538aff21
    }

    var background: Color { Color(nsColor: backgroundNS) }
    var emptyTextColor: Color { Color(nsColor: gutterTextNS) }
    var swatchNormal: Color { Color(nsColor: normalNS) }
    var swatchAccent: Color { Color(nsColor: stepNS) }
    var swatchSuccess: Color { Color(nsColor: successNS) }
    var swatchError: Color { Color(nsColor: errorNS) }
    var swatchWarning: Color { Color(nsColor: warningNS) }
}

// MARK: - Surface & Card Modifiers

struct KimoPanelSurface: ViewModifier {
    var cornerRadius: CGFloat = 15
    var live: Bool = false
    var accent: Color? = nil

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(KimoColor.panel)
                    if let accent {
                        shape.fill(
                            RadialGradient(
                                colors: [accent.opacity(0.10), .clear],
                                center: .topLeading,
                                startRadius: 10,
                                endRadius: 340
                            )
                        )
                    } else if live {
                        shape.fill(
                            RadialGradient(
                                colors: [KimoColor.liveGlow, .clear],
                                center: .topLeading,
                                startRadius: 10,
                                endRadius: 360
                            )
                        )
                    } else {
                        shape.fill(
                            LinearGradient(
                                colors: [KimoColor.summaryTint, .clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                }
            }
            .overlay {
                shape.strokeBorder(
                    accent?.opacity(0.36) ?? (live ? KimoColor.liveBorder : KimoColor.line),
                    lineWidth: 1
                )
            }
    }
}

struct KimoFloatingSurface: ViewModifier {
    var cornerRadius: CGFloat = 15
    var shadowRadius: CGFloat = 26
    var shadowY: CGFloat = 12

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(.regularMaterial)
                    shape.fill(KimoColor.glass.opacity(0.68))
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [KimoColor.edge, KimoColor.line],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            }
            .shadow(color: Color.black.opacity(0.28), radius: shadowRadius, y: shadowY)
            .shadow(color: Color.black.opacity(0.10), radius: 5, y: 2)
    }
}

extension View {
    func kimoPanel(cornerRadius: CGFloat = 15, live: Bool = false, accent: Color? = nil) -> some View {
        modifier(KimoPanelSurface(cornerRadius: cornerRadius, live: live, accent: accent))
    }

    func kimoFloating(cornerRadius: CGFloat = 15, shadowRadius: CGFloat = 26, shadowY: CGFloat = 12) -> some View {
        modifier(KimoFloatingSurface(cornerRadius: cornerRadius, shadowRadius: shadowRadius, shadowY: shadowY))
    }

    func glassCard(cornerRadius: CGFloat = 12, accent: Color? = nil, elevated: Bool = false) -> some View {
        modifier(KimoPanelSurface(cornerRadius: cornerRadius, live: elevated, accent: accent))
    }
}

// MARK: - Hairline Separator

struct KimoSeparator: View {
    var height: CGFloat = 16
    var body: some View {
        Rectangle()
            .fill(KimoColor.stroke)
            .frame(width: 1, height: height)
    }
}

// MARK: - Button Styles

struct PressScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.97
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(KimoMotion.resolve(KimoMotion.press, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

struct KimoIconButtonStyle: ButtonStyle {
    var active: Bool = false
    var size: CGFloat = 29
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: size, height: size)
            .foregroundStyle(active ? KimoColor.blue : (hovering ? KimoColor.fg : KimoColor.sub))
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(active ? KimoColor.select : (hovering ? KimoColor.hover : .clear))
            }
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: hovering)
            .animation(KimoMotion.resolve(KimoMotion.press, reduceMotion: reduceMotion), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

struct KimoSecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 32
    var horizontalPadding: CGFloat = 12
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(isEnabled ? KimoColor.fg : KimoColor.dim)
            .padding(.horizontal, horizontalPadding)
            .frame(height: height)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(hovering && isEnabled ? KimoColor.stroke : KimoColor.hover2)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(KimoColor.line, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .scaleEffect(configuration.isPressed && isEnabled && !reduceMotion ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.6)
            .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: hovering)
            .animation(KimoMotion.resolve(KimoMotion.press, reduceMotion: reduceMotion), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

struct KimoPrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 33
    var horizontalPadding: CGFloat = 14
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, horizontalPadding)
            .frame(height: height)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isEnabled
                                ? (hovering
                                    ? [KimoColor.primaryHoverTop, KimoColor.primaryHoverBottom]
                                    : [KimoColor.primaryTop, KimoColor.primaryBottom])
                                : [KimoColor.dim.opacity(0.35), KimoColor.dim.opacity(0.30)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isEnabled ? 0.28 : 0.08),
                                Color.white.opacity(isEnabled ? 0.10 : 0.03),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            }
            .shadow(
                color: isEnabled ? Color(red: 0.03, green: 0.17, blue: 0.55).opacity(hovering ? 0.26 : 0.16) : .clear,
                radius: hovering ? 7 : 3,
                y: hovering ? 3 : 1.5
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .scaleEffect(configuration.isPressed && isEnabled && !reduceMotion ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.58)
            .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: hovering)
            .animation(KimoMotion.resolve(KimoMotion.press, reduceMotion: reduceMotion), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

struct KimoGhostButtonStyle: ButtonStyle {
    var tint: Color = KimoColor.sub
    var hoverTint: Color = KimoColor.fg
    var height: CGFloat = 28
    var horizontalPadding: CGFloat = 8
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(hovering && isEnabled ? hoverTint : tint)
            .padding(.horizontal, horizontalPadding)
            .frame(height: height)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(hovering && isEnabled ? KimoColor.hover : .clear)
            }
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .scaleEffect(configuration.isPressed && isEnabled && !reduceMotion ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.5)
            .animation(KimoMotion.resolve(KimoMotion.hover, reduceMotion: reduceMotion), value: hovering)
            .animation(KimoMotion.resolve(KimoMotion.press, reduceMotion: reduceMotion), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

// MARK: - Custom Brand Switch Toggle Style

struct KimoSwitchToggleStyle: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Button {
                KimoHaptics.tap()
                withAnimation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion)) {
                    configuration.isOn.toggle()
                }
            } label: {
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(configuration.isOn ? KimoColor.brand : KimoColor.adaptive(dark: 0x434956, light: 0xCDD3E0))
                        .frame(width: 36, height: 20)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 16, height: 16)
                        .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
                        .padding(2)
                }
                .opacity(isEnabled ? 1 : 0.48)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isOn ? "开启" : "关闭")
        }
    }
}

// MARK: - Live Status Indicators

/// Restrained steady glowing dot with soft outer halo ring (for sidebar & status badges).
struct PulseDot: View {
    var color: Color = KimoColor.blue
    var size: CGFloat = 7
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(breathing && !reduceMotion ? 0.28 : 0.14))
                .frame(width: size + 7, height: size + 7)
                .scaleEffect(breathing && !reduceMotion ? 1.18 : 0.96)
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .frame(width: size + 8, height: size + 8)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                breathing = true
            }
        }
    }
}

/// Sleek 3/4 rotating arc spinner used exclusively for the active pipeline stage node.
struct KimoArcSpinner: View {
    var color: Color = KimoColor.blue
    var size: CGFloat = 12
    var lineWidth: CGFloat = 1.8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spinning = false

    var body: some View {
        Circle()
            .trim(from: 0.0, to: 0.72)
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(spinning && !reduceMotion ? 360 : 0))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.35).repeatForever(autoreverses: false)) {
                    spinning = true
                }
            }
    }
}

// MARK: - Shimmer Overlay

struct ShimmerOverlay: View {
    var active: Bool = true
    var tint: Color = .white
    var opacity: Double = 0.36
    var duration: Double = 2.4
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1.0

    var body: some View {
        GeometryReader { geo in
            if active && !reduceMotion {
                LinearGradient(
                    colors: [.clear, tint.opacity(opacity), .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(width: max(48, geo.size.width * 0.44))
                .offset(x: phase * geo.size.width)
                .onAppear {
                    phase = -0.8
                    withAnimation(.easeInOut(duration: duration).repeatForever(autoreverses: false)) {
                        phase = 1.4
                    }
                }
            }
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

// MARK: - Shake Effect

struct ShakeEffect: GeometryEffect {
    var amount: CGFloat = 6
    var shakesPerUnit: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(
            CGAffineTransform(translationX: amount * sin(animatableData * .pi * shakesPerUnit), y: 0)
        )
    }
}

// MARK: - Floating Toast Pill

struct KimoToast: View {
    let message: String
    var symbol: String = "checkmark.circle.fill"
    var tint: Color = KimoColor.green

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(KimoColor.fg)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background {
            Capsule()
                .fill(KimoColor.sheetGradient)
        }
        .overlay {
            Capsule()
                .strokeBorder(KimoColor.edge, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.28), radius: 22, y: 10)
        .shadow(color: .black.opacity(0.10), radius: 4, y: 2)
    }
}

// MARK: - Semantic Color Helpers

func statusColor(for status: String?) -> Color {
    switch status {
    case "SUCCESS": KimoColor.green
    case "FAILURE": KimoColor.red
    case "RUNNING": KimoColor.blue
    case "UNSTABLE": KimoColor.amber
    default: KimoColor.dim
    }
}
