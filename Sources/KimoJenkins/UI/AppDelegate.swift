import AppKit
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor var onReopen: (() -> Void)?

    @MainActor var onTerminate: (() -> Void)?

    func applicationWillTerminate(_ notification: Notification) { onTerminate?() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().delegate = self
        let showInDock = UserDefaults.standard.bool(forKey: "kimo.showInDock")
        Self.applyDockPolicy(showInDock)
        Task { @MainActor in
            Self.activateMainWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            onReopen?()
        } else {
            Self.activateMainWindow()
        }
        return true
    }

    @MainActor
    static func applyDockPolicy(_ showInDock: Bool) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        NSApp.setActivationPolicy(showInDock ? .regular : .accessory)
        if showInDock {
            activateMainWindow()
        }
    }

    @MainActor
    static func activateMainWindow() {
        NSApp.activate()
        if let window = NSApp.windows.first(where: { $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
