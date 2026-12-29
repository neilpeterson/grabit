import CoreGraphics
import Foundation

extension Markup {
    var center: CGPoint {
        switch self {
        case let .arrow(a, b, _): return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        case let .blur(rect, _): return CGPoint(x: rect.midX, y: rect.midY)
        case .text(let text): return text.center
        }
    }

    var angle: CGFloat? {
        switch self {
        case let .arrow(a, b, _): return atan2(b.y - a.y, b.x - a.x)
        case .text(let text): return text.angle
        case .blur: return nil
        }
    }

    // The outline, hit test and rotation pivot all use bottom-left image pixels.
    var outline: CGPath {
        switch self {
        case let .blur(rect, shape): return shape.path(in: rect)
        case let .arrow(a, b, width):
            let length = hypot(b.x - a.x, b.y - a.y)
            let height = MarkupRenderer.arrowHead(length: length, width: width)
            return orientedBox(width: length, height: height)
        case .text(let text):
            return orientedBox(width: text.size.width, height: text.size.height)
        }
    }

    private func orientedBox(width: CGFloat, height: CGFloat) -> CGPath {
        var transform = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: angle ?? 0)
        return CGPath(rect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height),
                      transform: &transform)
    }

    func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
        let path = outline
        return path.contains(point) || path.copy(strokingWithWidth: 2 * tolerance, lineCap: .round,
                                                 lineJoin: .round, miterLimit: 1).contains(point)
    }

    func moved(by delta: CGSize, in pixels: CGSize) -> Markup? {
        let box = outline.boundingBoxOfPath
        // A rotation can already extend past an edge. Don't jump on the next drag.
        let dx = min(max(0, pixels.width - box.maxX), max(min(0, -box.minX), delta.width))
        let dy = min(max(0, pixels.height - box.maxY), max(min(0, -box.minY), delta.height))
        guard dx != 0 || dy != 0 else { return nil }
        let shift = CGAffineTransform(translationX: dx, y: dy)
        switch self {
        case let .arrow(a, b, width): return .arrow(a.applying(shift), b.applying(shift), width)
        case .text(var text):
            text.center = text.center.applying(shift)
            return .text(text)
        case let .blur(rect, shape):
            guard dx.rounded() != 0 || dy.rounded() != 0 else { return nil }
            return .blur(rect.offsetBy(dx: dx.rounded(), dy: dy.rounded()), shape)
        }
    }

    func rotated(from start: CGPoint, to end: CGPoint) -> Markup? {
        let pivot = center
        guard start != pivot, end != pivot else { return nil }
        let delta = atan2(end.y - pivot.y, end.x - pivot.x) - atan2(start.y - pivot.y, start.x - pivot.x)
        guard abs(delta) > 0.000001 else { return nil }
        switch self {
        case let .arrow(a, b, width):
            let turn = CGAffineTransform(translationX: pivot.x, y: pivot.y)
                .rotated(by: delta).translatedBy(x: -pivot.x, y: -pivot.y)
            return .arrow(a.applying(turn), b.applying(turn), width)
        case .text(var text):
            text.angle += delta
            return .text(text)
        case .blur: return nil
        }
    }
}
