import Foundation
import Observation

@Observable @MainActor
final class LogSession {
    private(set) var source = LogBuffer()
    private var filtered: LogBuffer?
    var visible: LogBuffer { filtered ?? source }
    var query = "" { didSet { if oldValue != query { updateSearch() } } }
    var filter = false { didSet { if oldValue != filter { updateSearch() } } }
    var scope = LogBuffer.Scope.all { didSet { if oldValue != scope { updateSearch() } } }
    var following = true
    private(set) var matches = [NSRange]()
    private(set) var index = 0
    private(set) var target: NSRange?
    private(set) var revision = 0
    private(set) var generation = 0
    private(set) var navigation = 0

    func reset(to buffer: LogBuffer = LogBuffer()) {
        generation += 1
        source = buffer
        scope = .all
        updateSearch()
        following = true
    }

    func append(_ text: String) {
        guard !text.isEmpty else { return }
        source.append(text)
        revision += 1
        if !query.isEmpty || scope != .all { updateSearch(keepPosition: true) }
    }

    private func updateSearch(keepPosition: Bool = false) {
        let firstHit = matches.isEmpty
        let wasFiltered = filtered != nil
        (matches, filtered) = source.search(query, filter: filter, scope: scope)
        if wasFiltered || filtered != nil { generation += 1 }
        if !keepPosition || firstHit || index >= matches.count {
            index = 0
            target = nil
            if let first = matches.first { jump(first) }
        }
    }

    func move(_ delta: Int) {
        guard !matches.isEmpty else { return }
        index = (index + delta + matches.count) % matches.count
        jump(matches[index])
    }

    func nextIssue(_ ranges: [NSRange]) {
        guard let first = ranges.first else { return }
        let last = target?.location ?? -1
        jump(ranges.first { $0.location > last } ?? first)
    }

    func showStage(_ line: Int) {
        scope = .all
        if filter { filter = false }
        guard source.lines.indices.contains(line - 1) else { return }
        jump(source.lines[line - 1].range)
    }

    func jumpToVisibleLine(_ index: Int) {
        let lines = visible.lines
        guard !lines.isEmpty else { return }
        let clamped = min(max(0, index), lines.count - 1)
        jump(lines[clamped].range)
    }

    private func jump(_ range: NSRange) {
        following = false
        target = range
        navigation += 1
    }
}
