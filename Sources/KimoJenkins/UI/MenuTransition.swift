import AppKit

/// The real panel stops below the menu bar. A click-through surface spans the gap
/// so the panel can scale all the way into the icon without clipping or relayout.
final class MenuTransition: NSPanel {
    private let snapshot = CALayer()
    private let mark = CALayer()
    private var initialFrame: NSRect?
    private var initialLogo: NSRect?
    private var initialOpacity: CGFloat = 0
    private let menuLogo: NSRect
    private let panelLogo: NSRect
    private let expanded: NSRect
    private let collapsed: NSRect

    init?(view: NSView, frame: NSRect, logo: NSRect, header: NSImageView? = nil) {
        view.layoutSubtreeIfNeeded()
        menuLogo = logo
        if let header {
            guard let window = header.window, !header.bounds.isEmpty else { return nil }
            panelLogo = window.convertToScreen(header.convert(header.bounds, to: nil))
        } else {
            panelLogo = logo
        }
        let hidden = header?.isHidden ?? false
        header?.isHidden = true
        defer { header?.isHidden = hidden }
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let image = bitmap.cgImage else { return nil }

        expanded = frame
        let scale = min(logo.width / frame.width, logo.height / frame.height)
        let size = NSSize(width: frame.width * scale, height: frame.height * scale)
        collapsed = NSRect(
            x: logo.midX - size.width / 2, y: logo.midY - size.height / 2,
            width: size.width, height: size.height)
        let canvas = frame.union(logo).integral.insetBy(dx: -16, dy: -16)
        super.init(
            contentRect: canvas, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        animationBehavior = .none
        level = .popUpMenu
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let surface = NSView(frame: NSRect(origin: .zero, size: canvas.size))
        surface.wantsLayer = true
        contentView = surface
        snapshot.contents = image
        snapshot.bounds = NSRect(origin: .zero, size: frame.size)
        snapshot.shadowOpacity = 0.23
        snapshot.shadowRadius = 10
        snapshot.shadowOffset = CGSize(width: 0, height: -3)
        surface.layer?.addSublayer(snapshot)
        if header != nil {
            mark.contents = JenkinsLogo.image.cgImage(forProposedRect: nil, context: nil, hints: nil)
            mark.contentsGravity = .resizeAspect
            mark.bounds = NSRect(origin: .zero, size: panelLogo.size)
            surface.layer?.addSublayer(mark)
        }
    }

    var visibleFrame: NSRect {
        if let layer = snapshot.presentation() {
            return layer.frame.offsetBy(dx: frame.minX, dy: frame.minY)
        }
        return initialFrame ?? expanded
    }

    var visibleLogoFrame: NSRect {
        if let layer = mark.presentation() {
            return layer.frame.offsetBy(dx: frame.minX, dy: frame.minY)
        }
        return initialLogo ?? menuLogo
    }

    var visibleOpacity: CGFloat {
        snapshot.presentation().map { CGFloat($0.opacity) } ?? initialOpacity
    }

    func play(
        opening: Bool, from current: NSRect?, currentLogo: NSRect? = nil, opacity: CGFloat? = nil,
        completion: @escaping @MainActor () -> Void
    ) {
        let start = current ?? (opening ? collapsed : expanded)
        let logoStart = currentLogo ?? (opening ? menuLogo : panelLogo)
        initialFrame = start
        initialLogo = logoStart
        let steps = opening ? MenuMotion.opening : MenuMotion.closing
        let end = opening ? expanded : collapsed
        let logoEnd = opening ? panelLogo : menuLogo
        let distance = abs(start.width - end.width) / (expanded.width - collapsed.width)
        let duration = (opening ? 0.32 : 0.30) * max(0.18, distance)
        let times = steps.map { NSNumber(value: $0.time) }

        func interpolate(_ a: CGFloat, _ b: CGFloat, _ amount: CGFloat) -> CGFloat {
            a + (b - a) * (opening ? amount : 1 - amount)
        }
        func frames(_ key: String, _ values: [Any]) -> CAKeyframeAnimation {
            let animation = CAKeyframeAnimation(keyPath: key)
            animation.values = values
            animation.keyTimes = times
            animation.duration = duration
            return animation
        }

        let widths = steps.map { interpolate(start.width, end.width, $0.panel) }
        let scales = widths.map { $0 / expanded.width }
        let centers = zip(steps, scales).map { step, scale in
            // While visible, the panel's top edge stays just below the menu bar.
            let x = interpolate(start.midX, end.midX, step.panel)
            let top = interpolate(start.maxY, end.maxY, min(1, step.panel / 0.06))
            return NSPoint(x: x - frame.minX, y: top - scale * expanded.height / 2 - frame.minY)
        }
        initialOpacity = opacity ?? (opening ? 0 : 1)
        let opacityFrames = steps.map { interpolate(initialOpacity, opening ? 1 : 0, $0.opacity) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { Task { @MainActor in completion() } }
        snapshot.position = NSPoint(x: end.midX - frame.minX, y: end.midY - frame.minY)
        let scale = end.width / expanded.width
        snapshot.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        snapshot.opacity = opening ? 1 : 0
        snapshot.add(frames("position", centers.map { NSValue(point: $0) }), forKey: "position")
        snapshot.add(frames("transform.scale", scales), forKey: "zoom")
        snapshot.add(frames("opacity", opacityFrames), forKey: "fade")
        if mark.superlayer != nil {
            let points = steps.map { step in
                NSPoint(
                    x: interpolate(logoStart.midX, logoEnd.midX, step.logo) - frame.minX,
                    y: interpolate(logoStart.midY, logoEnd.midY, step.logo) - frame.minY)
            }
            let sizes = steps.map { interpolate(logoStart.height, logoEnd.height, $0.logoSize) / panelLogo.height }
            mark.position = NSPoint(x: logoEnd.midX - frame.minX, y: logoEnd.midY - frame.minY)
            let logoScale = logoEnd.height / panelLogo.height
            mark.setAffineTransform(CGAffineTransform(scaleX: logoScale, y: logoScale))
            mark.add(frames("position", points.map { NSValue(point: $0) }), forKey: "position")
            mark.add(frames("transform.scale", sizes), forKey: "zoom")
        }
        CATransaction.commit()
        orderFrontRegardless()
    }
}
