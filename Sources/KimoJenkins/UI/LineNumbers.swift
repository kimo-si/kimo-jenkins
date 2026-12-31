import AppKit

/// Use logical line starts so a wrapped or filtered row keeps its original number.
final class LineNumbers: NSRulerView {
    var rows: [LogBuffer.Line] = []
    var highlightedLocation: Int? {
        didSet {
            if oldValue != highlightedLocation { needsDisplay = true }
        }
    }
    var theme: TerminalTheme = .midnight {
        didSet {
            if oldValue != theme { needsDisplay = true }
        }
    }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        theme.backgroundNS.setFill()
        bounds.intersection(dirtyRect).fill()

        // Crisp hairline separating the line number gutter from console content
        theme.gutterDividerNS.setFill()
        NSRect(x: bounds.maxX - 1, y: dirtyRect.minY, width: 1, height: dirtyRect.height).fill()

        drawHashMarksAndLabels(in: dirtyRect)
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let view = clientView as? NSTextView, let layout = view.layoutManager,
            let container = view.textContainer, !rows.isEmpty
        else { return }
        let origin = view.textContainerOrigin
        let area = view.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphs = layout.glyphRange(forBoundingRect: area, in: container)
        let visible = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var low = 0
        var high = rows.count
        while low < high {
            let mid = (low + high) / 2
            if rows[mid].range.location < visible.location { low = mid + 1 } else { high = mid }
        }
        let normalAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .regular),
            .foregroundColor: theme.gutterTextNS,
        ]
        let errorAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium),
            .foregroundColor: theme.errorNS.withAlphaComponent(0.88),
        ]
        let highlightedAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold),
            .foregroundColor: theme.stepNS,
        ]

        for row in rows.dropFirst(low) {
            guard row.range.location < visible.upperBound else { break }
            let glyph = layout.glyphIndexForCharacter(at: row.range.location)
            let fragment = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let y = convert(NSPoint(x: 0, y: origin.y + fragment.minY), from: view).y
            let isHighlighted = highlightedLocation == row.range.location

            if isHighlighted {
                theme.stepNS.setFill()
                NSRect(x: 0, y: y - 1, width: 3, height: fragment.height + 2).fill()
            } else if row.kind == .error {
                theme.errorNS.withAlphaComponent(0.75).setFill()
                NSRect(x: 0, y: y, width: 2.5, height: fragment.height).fill()
            }

            let attributes = isHighlighted ? highlightedAttributes : (row.kind == .error ? errorAttributes : normalAttributes)
            let label = String(row.number) as NSString
            let labelSize = label.size(withAttributes: attributes)
            label.draw(
                at: NSPoint(x: bounds.width - labelSize.width - 12, y: y + 1.5),
                withAttributes: attributes)
        }
    }
}
