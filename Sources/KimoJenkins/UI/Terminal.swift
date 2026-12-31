import SwiftUI

struct Terminal: NSViewRepresentable {
    let log: LogSession
    let wrap: Bool
    let numbers: Bool
    var theme: TerminalTheme = .midnight

    final class ConsoleScroll: NSScrollView {
        var lastQuery = ""
        var generation = -1
        var revision = -1
        var navigation = -1
        var lineCount = 0
        var active: NSRange?
        var flashLine: NSRange?
        var flashTask: Task<Void, Never>?
        var wrap: Bool?
        var theme: TerminalTheme = .midnight
        var following = true
        var didScroll: ((Bool) -> Void)?
        private var lastViewport = NSSize.zero

        deinit {
            flashTask?.cancel()
        }

        override func layout() {
            super.layout()
            guard contentSize != lastViewport else { return }
            lastViewport = contentSize
            if following { (documentView as? NSTextView)?.scrollToEndOfDocument(nil) }
        }
        override func scrollWheel(with event: NSEvent) {
            super.scrollWheel(with: event)
            checkPosition()
        }
        override func reflectScrolledClipView(_ cView: NSClipView) {
            super.reflectScrolledClipView(cView)
            verticalRulerView?.needsDisplay = true
            if NSApp.currentEvent?.type == .leftMouseDragged { checkPosition() }
        }
        private func checkPosition() {
            guard let documentView else { return }
            let atEnd = documentView.bounds.height - contentView.bounds.maxY < 6
            if following != atEnd { didScroll?(atEnd) }
        }

        @MainActor
        func triggerFlash(for target: NSRange, in textView: NSTextView, theme: TerminalTheme, isSearchMatch: Bool) {
            guard let layout = textView.layoutManager, let storage = textView.textStorage else { return }
            flashTask?.cancel()
            if let old = flashLine, old.upperBound <= storage.length {
                layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: old)
            }
            let nsString = storage.string as NSString
            guard target.location < nsString.length else { return }
            let lineRange = nsString.lineRange(for: NSRange(location: target.location, length: 0))
            guard lineRange.upperBound <= storage.length else { return }

            flashLine = lineRange
            if let ruler = verticalRulerView as? LineNumbers {
                ruler.highlightedLocation = lineRange.location
            }

            let baseColor = theme.flashHighlightNS
            layout.addTemporaryAttribute(.backgroundColor, value: baseColor, forCharacterRange: lineRange)
            if isSearchMatch, target.upperBound <= storage.length {
                layout.addTemporaryAttribute(.backgroundColor, value: theme.activeHighlightNS, forCharacterRange: target)
                layout.addTemporaryAttribute(
                    .foregroundColor, value: theme.activeHighlightForegroundNS, forCharacterRange: target)
            }

            flashTask = Task { @MainActor [weak self, weak textView] in
                let fadeSteps: [(UInt64, CGFloat)] = [
                    (420, 0.72),
                    (110, 0.44),
                    (110, 0.20),
                    (110, 0.0),
                ]
                for (delay, factor) in fadeSteps {
                    try? await Task.sleep(for: .milliseconds(delay))
                    guard !Task.isCancelled, let self, let textView,
                        let layout = textView.layoutManager, let storage = textView.textStorage,
                        let flashed = self.flashLine, flashed.upperBound <= storage.length
                    else { return }
                    if factor > 0 {
                        let faded = baseColor.withAlphaComponent(baseColor.alphaComponent * factor)
                        layout.addTemporaryAttribute(.backgroundColor, value: faded, forCharacterRange: flashed)
                    } else {
                        layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: flashed)
                        if let ruler = self.verticalRulerView as? LineNumbers {
                            ruler.highlightedLocation = nil
                        }
                        self.flashLine = nil
                    }
                    if isSearchMatch, let active = self.active, active.upperBound <= storage.length {
                        layout.addTemporaryAttribute(
                            .backgroundColor, value: self.theme.activeHighlightNS, forCharacterRange: active)
                        layout.addTemporaryAttribute(
                            .foregroundColor, value: self.theme.activeHighlightForegroundNS, forCharacterRange: active)
                    }
                }
            }
        }
    }

    func makeNSView(context: Context) -> ConsoleScroll {
        let scroll = ConsoleScroll()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.theme = theme
        let view = NSTextView(frame: scroll.bounds)
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = .width
        view.textContainer?.widthTracksTextView = true
        view.textContainerInset = NSSize(width: 15, height: 15)
        view.insertionPointColor = theme.normalNS
        view.setAccessibilityLabel("构建日志")
        scroll.documentView = view
        let ruler = LineNumbers(scrollView: scroll, orientation: .verticalRuler)
        ruler.clientView = view
        ruler.clipsToBounds = true
        ruler.ruleThickness = 48
        ruler.theme = theme
        scroll.verticalRulerView = ruler
        scroll.hasVerticalRuler = true
        scroll.hasHorizontalRuler = false
        scroll.didScroll = { [weak log] in log?.following = $0 }
        return scroll
    }

    func updateNSView(_ scroll: ConsoleScroll, context: Context) {
        guard let view = scroll.documentView as? NSTextView, let storage = view.textStorage,
            let layout = view.layoutManager, let ruler = scroll.verticalRulerView as? LineNumbers
        else { return }
        let buffer = log.visible
        let themeChanged = scroll.theme != theme
        let reset = scroll.generation != log.generation || themeChanged
        let changed = reset || scroll.revision != log.revision
        let jump = scroll.navigation != log.navigation
        let resized = scroll.wrap != wrap || scroll.rulersVisible != numbers
        let resume = log.following && !scroll.following
        scroll.following = log.following
        if themeChanged {
            scroll.theme = theme
            ruler.theme = theme
            view.insertionPointColor = theme.normalNS
        }
        if resized {
            scroll.rulersVisible = numbers
            scroll.hasHorizontalScroller = !wrap
            view.isHorizontallyResizable = !wrap
            view.autoresizingMask = wrap ? .width : []
            view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            view.textContainer?.widthTracksTextView = wrap
            if wrap {
                scroll.contentView.scroll(to: NSPoint(x: 0, y: scroll.contentView.bounds.minY))
                view.setFrameSize(NSSize(width: scroll.contentSize.width, height: view.frame.height))
            } else {
                view.textContainer?.containerSize = view.maxSize
            }
            scroll.wrap = wrap
        }
        let searched = scroll.lastQuery != log.query
        if changed || jump || searched {
            scroll.lastQuery = log.query
            if reset || searched {
                scroll.flashTask?.cancel()
                scroll.flashLine = nil
                ruler.highlightedLocation = nil
                let fullRange = NSRange(location: 0, length: storage.length)
                layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: fullRange)
                layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: fullRange)
            } else if let active = scroll.active, active.upperBound <= storage.length {
                layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: active)
                layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: active)
            }
            if changed {
                let start = reset ? 0 : max(0, scroll.lineCount - 1)
                let from = buffer.lines.indices.contains(start) ? buffer.lines[start].range.location : 0
                let suffix = (buffer.text as NSString).substring(from: from)
                let paragraph = NSMutableParagraphStyle()
                paragraph.lineSpacing = 6.5
                let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
                let string = NSMutableAttributedString(
                    string: suffix,
                    attributes: [
                        .font: font,
                        .foregroundColor: theme.normalNS,
                        .paragraphStyle: paragraph,
                    ])
                for row in buffer.lines.dropFirst(start) {
                    let localRange = NSRange(location: row.range.location - from, length: row.range.length)
                    let color: NSColor
                    switch row.kind {
                    case .error:
                        color = theme.errorNS
                        string.addAttribute(.backgroundColor, value: theme.errorRowTintNS, range: localRange)
                    case .warning:
                        color = theme.warningNS
                    case .success:
                        color = theme.successNS
                    case .step:
                        color = theme.stepNS
                        string.addAttribute(
                            .font, value: NSFont.monospacedSystemFont(ofSize: 13, weight: .medium),
                            range: localRange)
                    case .normal:
                        continue
                    }
                    string.addAttribute(.foregroundColor, value: color, range: localRange)
                }
                ruler.rows = []
                storage.replaceCharacters(in: NSRange(location: from, length: storage.length - from), with: string)
                ruler.rows = buffer.lines
                ruler.ruleThickness = max(48, CGFloat(String(buffer.lines.last?.number ?? 0).count * 8 + 24))
                scroll.lineCount = buffer.lines.count
                scroll.revision = log.revision
                scroll.generation = log.generation
            }
            let priorTarget = scroll.active
            for hit in log.matches where changed || searched || priorTarget?.intersection(hit) != nil {
                if hit.upperBound <= storage.length {
                    layout.addTemporaryAttribute(
                        .backgroundColor, value: theme.matchHighlightNS, forCharacterRange: hit)
                }
            }
            scroll.navigation = log.navigation
            scroll.active = nil
            if let target = log.target, target.upperBound <= storage.length {
                let isSearchMatch = !log.query.isEmpty && log.matches.contains(target)
                if isSearchMatch {
                    layout.addTemporaryAttribute(
                        .backgroundColor, value: theme.activeHighlightNS, forCharacterRange: target)
                    layout.addTemporaryAttribute(
                        .foregroundColor, value: theme.activeHighlightForegroundNS, forCharacterRange: target)
                } else {
                    layout.addTemporaryAttribute(
                        .backgroundColor, value: theme.flashHighlightNS, forCharacterRange: target)
                }
                scroll.active = target
                if jump {
                    view.scrollRangeToVisible(target)
                    if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                        scroll.triggerFlash(for: target, in: view, theme: theme, isSearchMatch: isSearchMatch)
                    }
                }
            }
        }
        if changed || resized {
            ruler.needsDisplay = true
            if !wrap { view.sizeToFit() }
        }
        if log.following && (changed || resized || resume) { view.scrollToEndOfDocument(nil) }
    }
}
