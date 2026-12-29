import CoreText
import Foundation

struct TextAnnotation {
    private let line: CTLine
    private let glyphBounds: CGRect
    private let fit: CGFloat
    let size: CGSize
    var center: CGPoint
    var angle: CGFloat = 0

    init?(_ text: String, at click: CGPoint, in frame: CGRect, pixels: CGSize) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !frame.isEmpty, frame.contains(click),
              pixels.width > 0, pixels.height > 0 else { return nil }
        let scale = pixels.width / frame.width
        let anchor = CGPoint(x: (click.x - frame.minX) * scale, y: (click.y - frame.minY) * scale)
        let fontSize = max(8, 20 * scale)
        let string = NSAttributedString(string: trimmed, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 1, green: 0.12, blue: 0.08, alpha: 1),
            NSAttributedString.Key(kCTStrokeColorAttributeName as String): CGColor(gray: 1, alpha: 1),
            NSAttributedString.Key(kCTStrokeWidthAttributeName as String): -3
        ])
        line = CTLineCreateWithAttributedString(string)
        glyphBounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])
            .insetBy(dx: -fontSize * 0.03, dy: -fontSize * 0.03)
        guard !glyphBounds.isEmpty else { return nil }
        // Anchor the top left at the click, shifting inward at the image edges.
        fit = min(1, pixels.width / glyphBounds.width, pixels.height / glyphBounds.height)
        size = CGSize(width: glyphBounds.width * fit, height: glyphBounds.height * fit)
        center = CGPoint(x: min(anchor.x + size.width / 2, pixels.width - size.width / 2),
                         y: max(anchor.y - size.height / 2, size.height / 2))
    }

    func draw(in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: center.x, y: center.y)
        context.rotate(by: angle)
        context.scaleBy(x: fit, y: fit)
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: -glyphBounds.midX, y: -glyphBounds.midY)
        CTLineDraw(line, context)
    }
}
