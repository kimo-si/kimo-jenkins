import SwiftUI

final class MenuBarPanel: NSPanel {
    var onClose: (() -> Void)?
    private(set) var closing = false
    var logoFrame: (() -> NSRect?)?
    private weak var headerLogo: NSImageView?
    private var buttonFrame = NSRect.zero
    private var transition: MenuTransition?
    override var canBecomeKey: Bool { true }

    init() {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .popUpMenu
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        title = "Kimo Jenkins 构建台"
    }

    func present(_ content: QuickPanel, below button: NSRect, on screen: NSScreen) {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let appearanceRaw = UserDefaults.standard.string(forKey: "kimo.appearance") ?? AppAppearance.system.rawValue
        let appearance = AppAppearance(rawValue: appearanceRaw) ?? .system
        // Calibrated panel surface renders faithfully into the MenuTransition snapshot.
        let host = NSHostingView(
            rootView: content
                .background(KimoColor.sheetGradient, in: shape)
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
                .preferredColorScheme(appearance.colorScheme)
                .onExitCommand { [weak self] in self?.dismiss() }
        )
        headerLogo = content.logo.imageView
        host.wantsLayer = true
        contentView = host
        let size = host.fittingSize
        let bounds = screen.visibleFrame.insetBy(dx: 6, dy: 0)
        buttonFrame = button
        let center = logoFrame?()?.midX ?? button.midX
        let x = min(max(center - size.width / 2, bounds.minX), bounds.maxX - size.width)
        setFrame(
            NSRect(x: x, y: button.minY - size.height - 4, width: size.width, height: size.height), display: true)
        alphaValue = 0
        makeKeyAndOrderFront(nil)
        animate(opening: true)
    }

    override func resignKey() {
        super.resignKey()
        if attachedSheet == nil { dismiss() }
    }

    override func cancelOperation(_ sender: Any?) { dismiss() }

    func dismiss() {
        guard !closing, isVisible, attachedSheet == nil else { return }
        closing = true
        ignoresMouseEvents = true
        animate(opening: false)
    }

    func reopen() {
        guard closing else { return }
        closing = false
        ignoresMouseEvents = false
        makeKeyAndOrderFront(nil)
        animate(opening: true)
    }

    private func animate(opening: Bool) {
        let previous = transition
        let current = previous?.visibleFrame
        let currentLogo = previous?.visibleLogoFrame
        let opacity = previous?.visibleOpacity
        defer { previous?.orderOut(nil) }
        transition = nil
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let view = contentView,
            let motion = MenuTransition(
                view: view, frame: frame, logo: logoFrame?() ?? buttonFrame, header: headerLogo)
        {
            transition = motion
            motion.play(opening: opening, from: current, currentLogo: currentLogo, opacity: opacity) {
                [self, weak motion] in
                guard let motion, transition === motion else { return }
                if opening { alphaValue = 1 }
                motion.orderOut(nil)
                transition = nil
                if !opening { finishClosing() }
            }
            alphaValue = 0
        } else {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.1
                animator().alphaValue = opening ? 1 : 0
            } completionHandler: { [self] in
                if !opening { Task { @MainActor in finishClosing() } }
            }
        }
    }

    private func finishClosing() {
        guard closing else { return }
        orderOut(nil)
        onClose?()
    }
}
