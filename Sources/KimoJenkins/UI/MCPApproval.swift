import SwiftUI

/// Independent of the main window, which may be closed while Kimo lives in the menu bar.
@MainActor
final class MCPApproval {
    private var panel: NSPanel?
    private var pending: CheckedContinuation<Bool, Never>?
    private var timeout: Task<Void, Never>?

    func request(_ summary: String) async -> Bool {
        guard pending == nil, !Task.isCancelled else { return false }
        return await withCheckedContinuation { continuation in
            pending = continuation
            let panel = NSPanel(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
            panel.title = "Kimo Jenkins · MCP 操作确认"
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.level = .floating
            panel.contentView = NSHostingView(
                rootView: VStack(alignment: .leading, spacing: 14) {
                    Label("允许 MCP 客户端执行此操作？", systemImage: "exclamationmark.triangle")
                        .font(.headline)
                    Text(verbatim: summary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    Text("操作可能影响部署和其他用户。30 秒内未确认将自动拒绝。")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Spacer()
                        Button("拒绝") { self.resolve(false) }.keyboardShortcut(.cancelAction)
                        Button("允许一次") { self.resolve(true) }.buttonStyle(.borderedProminent)
                    }
                }.padding(22).frame(width: 420))
            if let size = panel.contentView?.fittingSize { panel.setContentSize(size) }
            self.panel = panel
            panel.center()
            NSApp.activate()
            panel.makeKeyAndOrderFront(nil)
            timeout = Task {
                try? await Task.sleep(for: .seconds(30))
                if !Task.isCancelled { resolve(false) }
            }
        }
    }

    func resolve(_ accepted: Bool) {
        timeout?.cancel()
        panel?.close()
        panel = nil
        pending?.resume(returning: accepted)
        pending = nil
    }
}
