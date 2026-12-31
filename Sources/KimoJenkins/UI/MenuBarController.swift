import SwiftUI

@MainActor
final class MenuBarController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let store: Workspace
    private let openMain: () -> Void
    private var panel: MenuBarPanel?

    init(store: Workspace, openMain: @escaping () -> Void) {
        self.store = store
        self.openMain = openMain
        super.init()
        if let button = item.button {
            button.image = JenkinsLogo.image
            button.imagePosition = .imageLeading
            button.toolTip = store.demo ? "Kimo Jenkins · 离线演示" : "Kimo Jenkins"
            button.target = self
            button.action = #selector(toggle)
            button.sendAction(on: .leftMouseDown)
        }
        updateCount()
    }

    // Preserve the image slot so the status item never shifts when the logo leaves.
    private static let collapseIcon: NSImage = {
        let size = JenkinsLogo.image.size
        let image = NSImage(size: size, flipped: false) { rect in
            let path = NSBezierPath()
            path.move(to: NSPoint(x: rect.midX - 4, y: rect.midY - 2))
            path.line(to: NSPoint(x: rect.midX, y: rect.midY + 2))
            path.line(to: NSPoint(x: rect.midX + 4, y: rect.midY - 2))
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.lineWidth = 1.5
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }()

    private func updateCount() {
        let count = withObservationTracking {
            store.running.count
        } onChange: { [weak self] in
            Task { @MainActor in self?.updateCount() }
        }
        item.button?.title = count == 0 ? "" : " \(count)"
    }

    func remove() {
        panel?.orderOut(nil)
        NSStatusBar.system.removeStatusItem(item)
    }

    @objc func toggle() {
        if let panel {
            if panel.closing { panel.reopen() } else { panel.dismiss() }
            return
        }
        guard let button = item.button, let window = button.window, let screen = window.screen else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let panel = MenuBarPanel()
        self.panel = panel
        // The running count can move the icon while the menu is open.
        panel.logoFrame = { [weak button] in
            guard let button, let window = button.window,
                let image = button.cell?.imageRect(forBounds: button.bounds), !image.isEmpty
            else { return nil }
            return window.convertToScreen(button.convert(image, to: nil))
        }
        panel.onClose = { [weak self, weak panel] in
            guard let self, self.panel === panel else { return }
            self.panel = nil
            self.item.button?.image = JenkinsLogo.image
            self.item.button?.highlight(false)
        }
        let content = QuickPanel(store: store) { [weak self, weak panel] in
            panel?.dismiss()
            self?.openMain()
        }
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            button.image = Self.collapseIcon
        }
        button.highlight(true)
        panel.present(content, below: anchor, on: screen)
    }
}
