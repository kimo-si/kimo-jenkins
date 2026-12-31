import Foundation

/// Offsets here are UTF-16 for NSTextView. Jenkins' byte offset stays with the transport.
struct LogBuffer {
    enum Scope: String, CaseIterable {
        case all = "全部日志"
        case summary = "折叠普通日志"
        case warnings = "仅警告"
        case errors = "仅错误"
    }
    enum Kind { case normal, error, warning, success, step }
    struct Line {
        let number: Int
        let range: NSRange
        let kind: Kind
    }
    struct Stage: Identifiable {
        let id: String
        let line: Int
    }
    private(set) var text = ""
    private(set) var lines: [Line] = []
    private(set) var errors: [NSRange] = []
    private(set) var warnings: [NSRange] = []
    private(set) var stages: [Stage] = []
    private var pendingCR = false
    private var length = 0

    mutating func append(_ chunk: String) {
        guard !chunk.isEmpty else { return }
        var addition = chunk
        if pendingCR && addition.first == "\n" { addition.removeFirst() }
        pendingCR = chunk.last == "\r"
        guard !addition.isEmpty else { return }
        // A progressive response can split a word or CRLF pair between reads.
        if let last = lines.last, last.range.upperBound == length {
            addition = (text as NSString).substring(from: last.range.location) + addition
            text.removeSubrange(String.Index(utf16Offset: last.range.location, in: text)..<text.endIndex)
            length = last.range.location
            lines.removeLast()
            if last.kind == .warning { warnings.removeLast() }
            if last.kind == .error { errors.removeLast() }
            if stages.last?.line == last.number { stages.removeLast() }
        }
        var start = addition.startIndex
        for position in addition.indices where addition[position].isNewline {
            addLine(String(addition[start..<position]), newline: true)
            start = addition.index(after: position)
        }
        if start < addition.endIndex { addLine(String(addition[start...]), newline: false) }
    }

    private static let errorPattern = try! NSRegularExpression(
        pattern: #"\b(?:error|fatal|failure|failed|aborted)\b|exception\b"#)
    private static let warningPattern = try! NSRegularExpression(pattern: #"\bwarn(?:ing)?\b"#)

    private mutating func addLine(_ value: String, newline: Bool) {
        let range = NSRange(location: length, length: value.utf16.count)
        let key = value.lowercased()
        let stage = Self.stage(key)
        let kind: Kind
        let keyRange = NSRange(location: 0, length: key.utf16.count)
        if Self.errorPattern.firstMatch(in: key, range: keyRange) != nil {
            kind = .error
        } else if Self.warningPattern.firstMatch(in: key, range: keyRange) != nil {
            kind = .warning
        } else if key.contains("success") || key.contains("✓") || key.contains("检查成功") {
            kind = .success
        } else {
            kind = stage == nil ? .normal : .step
        }
        let line = lines.count + 1
        if let stage, !stages.contains(where: { $0.id == stage }) {
            stages.append(Stage(id: stage, line: line))
        }
        storeLine(value, range: range, number: line, kind: kind, newline: newline)
    }

    private mutating func storeLine(_ value: String, range: NSRange, number: Int, kind: Kind, newline: Bool) {
        if kind == .error { errors.append(range) }
        if kind == .warning { warnings.append(range) }
        lines.append(Line(number: number, range: range, kind: kind))
        text += value
        if newline { text += "\n" }
        length = range.upperBound + (newline ? 1 : 0)
    }

    // These are navigation anchors, never a prediction of stage success.
    private static func stage(_ line: String) -> String? {
        if line.hasPrefix("checking out") || line.hasPrefix("fetching changes")
            || line.hasPrefix("cloning repository")
        {
            return "拉取代码"
        }
        if line.hasPrefix("building docker") || line.contains("开始构建镜像") { return "构建镜像" }
        if line.hasPrefix("pushing image") || line.hasPrefix("copying blob") { return "推送镜像" }
        if line.hasPrefix("updating deployment") || line.hasPrefix("开始部署") { return "部署" }
        if line.hasPrefix("开始检查") || line.hasPrefix("waiting for deployment") { return "服务检查" }
        return nil
    }

    func search(_ query: String, filter: Bool, scope: Scope = .all) -> (matches: [NSRange], filtered: LogBuffer?) {
        guard !query.isEmpty || scope != .all else { return ([], nil) }
        let matchingOnly = filter && !query.isEmpty
        let selecting = matchingOnly || scope != .all
        let anchors = Set(stages.map(\.line))
        let source = text as NSString
        var matches = [NSRange]()
        var output = LogBuffer()
        for line in lines {
            switch scope {
            case .all: break
            case .errors: guard line.kind == .error else { continue }
            case .warnings: guard line.kind == .warning else { continue }
            case .summary:
                guard line.kind != .normal || anchors.contains(line.number) || line.number == lines.count else {
                    continue
                }
            }
            var remaining = line.range
            let offset = selecting ? output.length - line.range.location : 0
            var found = false
            while !query.isEmpty && remaining.length > 0 {
                let hit = source.range(of: query, options: .caseInsensitive, range: remaining)
                guard hit.location != NSNotFound, hit.length > 0 else { break }
                found = true
                matches.append(NSRange(location: hit.location + offset, length: hit.length))
                remaining = NSRange(location: hit.upperBound, length: line.range.upperBound - hit.upperBound)
            }
            if selecting && (!matchingOnly || found) {
                let range = NSRange(location: output.length, length: line.range.length)
                output.storeLine(
                    source.substring(with: line.range), range: range, number: line.number, kind: line.kind,
                    newline: true)
            }
        }
        return (matches, selecting ? output : nil)
    }
}
