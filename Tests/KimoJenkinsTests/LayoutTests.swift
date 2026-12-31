import SwiftUI
import Testing

@testable import KimoJenkins

@MainActor
private func measure(_ content: some View) -> NSSize {
    _ = NSApplication.shared
    let view = NSHostingView(rootView: content)
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 780, height: 510),
        styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    return view.fittingSize
}

private let longName = String(repeating: "feature/customer-service-", count: 8) + "hotfix"

@Test @MainActor func branchPanelStaysAnchoredWhenResultsChange() {
    let job = Job(Simulator.projects[0])
    job.choices = (0..<20).map { "origin/feature/\($0)" }
    let full = measure(BranchList(job: job) {})
    job.choices = [longName]
    let single = measure(BranchList(job: job) {})
    job.choices = []
    let empty = measure(BranchList(job: job) {})
    job.error = String(repeating: "网络错误，请稍后重试。", count: 20)
    let failed = measure(BranchList(job: job) {})
    #expect(full == single)
    #expect(full == empty)
    #expect(full == failed)
    #expect(full.width <= 420 && full.height <= 390)
}

@Test @MainActor func menuPanelKeepsControlsInPlace() {
    let store = Workspace(demo: true)
    defer { for job in store.jobs { job.connect(nil) } }
    for job in store.jobs { job.project.favorite = true }
    let full = measure(QuickPanel(store: store))
    for job in store.jobs { job.project.favorite = false }
    store.jobs[0].project.favorite = true
    let single = measure(QuickPanel(store: store))
    store.jobs[0].project.favorite = false
    let empty = measure(QuickPanel(store: store))
    #expect(full == single)
    #expect(full == empty)
    #expect(full.height <= 520)
}

@Test @MainActor func longProjectAddressesStayInsideEditor() {
    let store = Workspace(demo: true)
    defer { for job in store.jobs { job.connect(nil) } }
    let normal = measure(ProjectEditor(store: store, existing: Job(Simulator.projects[0])))
    let project = Project(name: "demo", path: "job/sandbox/job/" + String(repeating: "app-backend-", count: 30))
    let large = measure(ProjectEditor(store: store, existing: Job(project)))
    #expect(large == normal)
}

@Test @MainActor func accountNameDoesNotMoveSettingsButtons() {
    let store = Workspace(demo: true)
    defer { for job in store.jobs { job.connect(nil) } }
    let normal = measure(Preferences(store: store))
    store.account = Account(username: longName, token: "")
    #expect(measure(Preferences(store: store)) == normal)
}

@Test @MainActor func followingKeepsLastLogLineVisibleAfterResize() throws {
    _ = NSApplication.shared
    let log = LogSession()
    log.append(String(repeating: "测试行\n", count: 40) + "Finished: SUCCESS")
    let view = NSHostingView(rootView: Terminal(log: log, wrap: true, numbers: true))
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 540, height: 290),
        styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    func descendants(_ parent: NSView) -> [NSView] { [parent] + parent.subviews.flatMap { descendants($0) } }
    let documents = descendants(view).compactMap { $0 as? NSTextView }
    let document = try #require(documents.first)
    document.scrollToEndOfDocument(nil)
    window.setContentSize(NSSize(width: 500, height: 160))
    view.layoutSubtreeIfNeeded()
    #expect(document.visibleRect.maxY >= document.bounds.height - 6)
}

@Test @MainActor func menuRowKeepsLongNamesOnOneLine() {
    let store = Workspace(demo: true)
    defer { for job in store.jobs { job.connect(nil) } }
    let job = store.jobs[0]
    job.choices = ["origin/main", "origin/" + longName]
    job.select("origin/main")
    let row = QuickProjectRow(store: store, job: job) {}.frame(width: 388)
    let normal = measure(row)
    job.project.name = longName
    job.select("origin/" + longName)
    #expect(measure(row) == normal)
    #expect(normal.height < 36)
    #expect(job.project.branch == "origin/" + longName)
    #expect(!job.busy)
}

@Test @MainActor func menuStaysOnScreenAndDismissesOnce() async throws {
    _ = NSApplication.shared
    guard let screen = NSScreen.main else { return }
    let store = Workspace(demo: true)
    let panel = MenuBarPanel()
    defer {
        panel.orderOut(nil)
        for job in store.jobs { job.connect(nil) }
    }
    let bounds = screen.visibleFrame
    let anchor = NSRect(x: bounds.maxX - 36, y: bounds.maxY, width: 26, height: 24)
    var closed = 0
    panel.onClose = { closed += 1 }
    panel.present(QuickPanel(store: store), below: anchor, on: screen)
    #expect(bounds.contains(panel.frame))
    #expect(panel.isVisible)
    panel.dismiss()
    panel.dismiss()
    #expect(panel.ignoresMouseEvents)
    for _ in 0..<100 where panel.isVisible { try await Task.sleep(for: .milliseconds(10)) }
    #expect(!panel.isVisible)
    #expect(closed == 1)
}

@Test @MainActor func menuZoomStartsAndEndsInsideLogoAtScreenEdge() async throws {
    _ = NSApplication.shared
    guard let screen = NSScreen.main else { return }
    let bounds = screen.visibleFrame
    let frame = NSRect(x: bounds.maxX - 422, y: bounds.maxY - 360, width: 416, height: 356)
    let logo = NSRect(x: bounds.maxX - 48, y: bounds.maxY + 2, width: 14, height: 20)
    let view = NSView(frame: NSRect(origin: .zero, size: frame.size))
    let motion = try #require(MenuTransition(view: view, frame: frame, logo: logo))
    defer { motion.orderOut(nil) }

    func checkLogo(_ rect: NSRect) {
        #expect(abs(rect.midX - logo.midX) < 0.5)
        #expect(abs(rect.midY - logo.midY) < 0.5)
        #expect(logo.insetBy(dx: -0.5, dy: -0.5).contains(rect))
    }

    var opened = false
    motion.play(opening: true, from: nil) { opened = true }
    checkLogo(motion.visibleFrame)
    for _ in 0..<100 where !opened { try await Task.sleep(for: .milliseconds(10)) }
    #expect(opened)
    #expect(motion.visibleFrame == frame)
    var closed = false
    motion.play(opening: false, from: nil) { closed = true }
    for _ in 0..<100 where !closed { try await Task.sleep(for: .milliseconds(10)) }
    #expect(closed)
    checkLogo(motion.visibleFrame)
}

@Test @MainActor func menuLogoTravelsFromStatusItemToHeaderAndBack() async throws {
    _ = NSApplication.shared
    guard let screen = NSScreen.main else { return }
    let store = Workspace(demo: true)
    let content = QuickPanel(store: store)
    let panel = NSPanel(
        contentRect: NSRect(
            x: screen.visibleFrame.midX, y: screen.visibleFrame.maxY - 360,
            width: 416, height: 356),
        styleMask: [.borderless], backing: .buffered, defer: false)
    let host = NSHostingView(rootView: content)
    panel.contentView = host
    let logo = NSRect(x: panel.frame.midX - 7, y: panel.frame.maxY + 8, width: 14, height: 20)
    defer { for job in store.jobs { job.connect(nil) } }
    let motion = try #require(
        MenuTransition(view: host, frame: panel.frame, logo: logo, header: content.logo.imageView))
    defer { motion.orderOut(nil) }
    var opened = false
    motion.play(opening: true, from: nil) { opened = true }
    #expect(motion.visibleLogoFrame.midY == logo.midY)
    for _ in 0..<100 where !opened { try await Task.sleep(for: .milliseconds(10)) }
    #expect(opened)
    let header = motion.visibleLogoFrame
    #expect(panel.frame.contains(header))
    #expect(abs(header.midX - panel.frame.midX) < 1)
    #expect(header.height > logo.height)
    var closed = false
    motion.play(opening: false, from: nil) { closed = true }
    for _ in 0..<100 where !closed { try await Task.sleep(for: .milliseconds(10)) }
    #expect(closed)
    #expect(abs(motion.visibleLogoFrame.midX - logo.midX) < 0.5)
    #expect(abs(motion.visibleLogoFrame.midY - logo.midY) < 0.5)
    #expect(motion.visibleOpacity == 0)
    #expect(!content.logo.imageView.isHidden)
}

@Test @MainActor func menuRapidReopenRetainsOnlyOneInteractivePanel() async throws {
    _ = NSApplication.shared
    guard let screen = NSScreen.main else { return }
    let store = Workspace(demo: true)
    let panel = MenuBarPanel()
    defer {
        panel.orderOut(nil)
        for job in store.jobs { job.connect(nil) }
    }
    let anchor = NSRect(x: screen.visibleFrame.midX, y: screen.visibleFrame.maxY, width: 30, height: 24)
    var closed = 0
    panel.onClose = { closed += 1 }
    panel.present(QuickPanel(store: store), below: anchor, on: screen)
    try await Task.sleep(for: .milliseconds(140))
    panel.dismiss()
    panel.reopen()
    try await Task.sleep(for: .milliseconds(500))
    #expect(panel.isVisible && !panel.ignoresMouseEvents)
    #expect(panel.alphaValue == 1)
    #expect(closed == 0)
    panel.dismiss()
    for _ in 0..<100 where panel.isVisible { try await Task.sleep(for: .milliseconds(10)) }
    #expect(closed == 1)
}

@Test @MainActor func logArrivalKeepsTabBarInPlace() async throws {
    _ = NSApplication.shared
    let job = Job(Simulator.projects[0])
    let simulator = Simulator()
    let api = Jenkins(project: Simulator.projects[0], connection: JenkinsConnection(server: Simulator.server, account: Account(username: "demo", token: ""),
                      send: { try await simulator.reply($0) }))
    let run = try await api.build(128)
    let log = LogSession()
    func summary() -> some View {
        BuildSummary(job: job, run: run, historical: false, demo: true, log: log, latest: {}, jump: { _ in })
            .frame(width: 510)
    }
    let initialHeight = measure(summary()).height
    log.append("Fetching changes from remote\nBuilding Docker image\nPushing image\nUpdating deployment\n")
    #expect(measure(summary()).height == initialHeight)
}

@Test @MainActor func commandPaletteAndOnboardingMeasureWithinWindowBounds() {
    let store = Workspace(demo: true)
    defer { for job in store.jobs { job.connect(nil) } }
    let paletteSize = measure(CommandPalette(store: store, switchDemo: {}, openBranchPicker: {}, close: {}))
    #expect(paletteSize.width == 540 && paletteSize.height == 392)
    let onboardingSize = measure(OnboardingView(store: store, switchDemo: {}).frame(width: 680, height: 520))
    #expect(onboardingSize.width <= 680 && onboardingSize.height <= 520)
}
