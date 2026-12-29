import CoreImage

enum BlurShape {
    case square, round

    func path(in rect: CGRect) -> CGPath {
        switch self {
        case .square: return CGPath(rect: rect, transform: nil)
        case .round: return CGPath(ellipseIn: rect, transform: nil)
        }
    }
}

enum Markup {
    case arrow(CGPoint, CGPoint, CGFloat)
    case blur(CGRect, BlurShape)
    case text(TextAnnotation)

    static func drag(from start: CGPoint, to end: CGPoint, in frame: CGRect,
                     pixels: CGSize, blur: Bool, shape: BlurShape = .square) -> Markup? {
        guard !frame.isEmpty, frame.contains(start) else { return nil }
        let scale = pixels.width / frame.width
        func point(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(pixels.width, max(0, (p.x - frame.minX) * scale)),
                    y: min(pixels.height, max(0, (p.y - frame.minY) * scale)))
        }
        let a = point(start), b = point(end)
        let rect = CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y).standardized
        if blur {
            guard rect.width >= 1, rect.height >= 1 else { return nil }
            return .blur(rect.integral, shape)
        }
        guard hypot(rect.width, rect.height) >= 3 * scale else { return nil }
        return .arrow(a, b, max(2, 4 * scale))
    }
}

enum MarkupRenderer {
    private static let ci = CIContext()

    static func render(_ image: CGImage, edits: [Markup]) throws -> CGImage {
        guard !edits.isEmpty else { return image }
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let space = image.colorSpace ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: image.width, height: image.height,
                                     bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw GrabitError.imageProcessingFailed("couldn't create an editing canvas")
        }
        context.draw(image, in: bounds)
        for edit in edits {
            switch edit {
            case let .arrow(a, b, width):
                arrow(in: context, from: a, to: b, width: width)
            case .text(let annotation):
                annotation.draw(in: context)
            case let .blur(selection, shape):
                let rect = selection.intersection(bounds)
                guard !rect.isEmpty, let snapshot = context.makeImage() else {
                    throw GrabitError.imageProcessingFailed("invalid blur area")
                }
                let blurred = CIImage(cgImage: snapshot).cropped(to: rect).clampedToExtent()
                    .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 16])
                guard let patch = ci.createCGImage(blurred, from: rect) else {
                    throw GrabitError.imageProcessingFailed("couldn't blur the selected area")
                }
                context.saveGState()
                context.addPath(shape.path(in: selection))
                context.clip()
                context.setBlendMode(.copy)
                context.draw(patch, in: rect)
                context.restoreGState()
            }
        }
        guard let result = context.makeImage() else {
            throw GrabitError.imageProcessingFailed("couldn't render the edits")
        }
        return result
    }

    static func arrowHead(length: CGFloat, width: CGFloat) -> CGFloat {
        min(width * 4, length * 0.6)
    }

    static func arrow(in context: CGContext, from start: CGPoint, to tip: CGPoint, width: CGFloat) {
        let dx = tip.x - start.x, dy = tip.y - start.y
        let length = hypot(dx, dy)
        let head = arrowHead(length: length, width: width)
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: start.x, y: start.y)
        context.rotate(by: atan2(dy, dx))
        let red = CGColor(srgbRed: 1, green: 0.12, blue: 0.08, alpha: 1)
        context.setStrokeColor(red)
        context.setFillColor(red)
        context.setLineWidth(min(width, head / 2))
        context.setLineCap(.round)
        context.move(to: .zero)
        context.addLine(to: CGPoint(x: length - head, y: 0))
        context.strokePath()
        context.move(to: CGPoint(x: length, y: 0))
        context.addLine(to: CGPoint(x: length - head, y: head / 2))
        context.addLine(to: CGPoint(x: length - head, y: -head / 2))
        context.fillPath()
    }
}
