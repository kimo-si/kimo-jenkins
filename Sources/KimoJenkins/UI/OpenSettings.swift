import SwiftUI

struct OpenSettings: View {
    let store: Workspace
    @Environment(\.openWindow) private var open
    var body: some View {
        Button("设置", systemImage: "gearshape") {
            KimoHaptics.tap()
            open(id: "main")
            AppDelegate.activateMainWindow()
            store.showSettings = true
        }
        .help("连接、外观与 MCP 设置 ⌘,")
        .disabled(store.authorizing)
    }
}
