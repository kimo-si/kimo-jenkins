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
        .help("连接与外观设置 ⌘,")
        .disabled(store.authorizing)
    }
}
