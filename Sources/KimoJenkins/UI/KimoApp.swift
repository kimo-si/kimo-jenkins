import SwiftUI

@main
struct KimoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.openWindow) private var openWindow
    @State private var menu: MenuBarController?
    @State private var store = Workspace(demo: CommandLine.arguments.contains("--demo"))

    var body: some Scene {
        Window("Kimo Jenkins", id: "main") {
            WorkspaceView(store: store) {
                for job in store.jobs { job.connect(nil) }
                store = Workspace(demo: !store.demo)
            }.id(ObjectIdentifier(store))
                .frame(minWidth: 780, minHeight: 510)
                .onChange(of: ObjectIdentifier(store), initial: true) {
                    let open = openWindow
                    delegate.onReopen = {
                        open(id: "main")
                        AppDelegate.activateMainWindow()
                    }
                    guard menu?.store !== store else { return }
                    menu?.remove()
                    menu = MenuBarController(store: store) {
                        open(id: "main")
                        AppDelegate.activateMainWindow()
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 982, height: 642)
        .commands {
            CommandGroup(replacing: .appSettings) {
                OpenSettings(store: store).keyboardShortcut(",")
            }
        }
    }
}
