import CoreGraphics

enum BorderRenderer {
    /// Returns a new image with a solid border of `width` pixels drawn outside
    /// the original pixels, so each dimension grows by `2 * width` (FR-20).
    static func render(_ image: CGImage, width: Int, color: CGColor, isWindow: Bool = false) throws -> CGImage {
        guard width > 0 else { return image }

        let outWidth = image.width + 2 * width
        let outHeight = image.height + 2 * width

        let colorSpace: CGColorSpace
        if let space = image.colorSpace, space.model == .rgb, space.supportsOutput {
            colorSpace = space
        } else {
            colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        }

        guard let context = CGContext(
            data: nil,
            width: outWidth,
            height: outHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw GrabitError.imageProcessingFailed("couldn't create drawing context")
        }

        context.interpolationQuality = .none
        let inner = CGRect(x: width, y: width, width: image.width, height: image.height)
        context.draw(image, in: inner)
        context.setBlendMode(.destinationOver)
        let bounds = CGRect(x: 0, y: 0, width: outWidth, height: outHeight)
        let clip = CGMutablePath()
        clip.addRect(bounds)
        clip.addRect(inner)
        if isWindow {
            guard let data = context.data else {
                throw GrabitError.imageProcessingFailed("couldn't read window pixels")
            }
            let bytes = data.assumingMemoryBound(to: UInt8.self)
            let stride = context.bytesPerRow
            let path = CGMutablePath()
            for (x, y, dx, dy) in [(0, 0, 1, 1), (image.width, 0, -1, 1),
                                   (image.width, image.height, -1, -1), (0, image.height, 1, -1)] {
                // Bitmap rows start at the top, unlike Quartz drawing coordinates.
                let points = corner(width: image.width, height: image.height) { u, v in
                    let column = width + x + (dx > 0 ? u : -1 - u)
                    let row = width + y + (dy > 0 ? v : -1 - v)
                    return bytes[row * stride + column * 4 + 3]
                }
                let transform = CGAffineTransform(translationX: CGFloat(width + x),
                                                  y: CGFloat(outHeight - width - y))
                    .scaledBy(x: CGFloat(dx), y: CGFloat(-dy))
                // Only let the stroke enter the original image at rounded corners.
                if let first = points.first, let last = points.last, points.count > 1 {
                    clip.addRect(CGRect(x: 0, y: 0, width: ceil(last.x), height: ceil(first.y)),
                                 transform: transform)
                }
                for point in dx == dy ? points : Array(points.reversed()) {
                    let p = point.applying(transform)
                    if path.isEmpty { path.move(to: p) } else { path.addLine(to: p) }
                }
            }
            path.closeSubpath()
            context.addPath(clip)
            context.clip(using: .evenOdd)
            context.setStrokeColor(color)
            context.setLineWidth(CGFloat(width * 2))
            context.addPath(path)
            context.strokePath()
        } else {
            context.addPath(clip)
            context.setFillColor(color)
            context.fillPath(using: .evenOdd)
        }

        guard let output = context.makeImage() else {
            throw GrabitError.imageProcessingFailed("couldn't create bordered image")
        }
        return output
    }

    // Trace each half of the curve along its less steep axis. Partial alpha
    // locates the edge between pixels without assuming a macOS corner radius.
    private static func corner(width: Int, height: Int, alpha: (Int, Int) -> UInt8) -> [CGPoint] {
        guard alpha(0, 0) == 0 else { return [.zero] }
        func half(_ sample: (Int, Int) -> UInt8) -> [CGPoint] {
            let limit = min(width, height) / 2
            guard let end = (0..<limit).first(where: { sample($0, 0) == 255 }) else { return [] }
            var points: [CGPoint] = []
            var j = 0
            for i in stride(from: end, through: 0, by: -1) {
                while j <= i && sample(i, j) == 0 { j += 1 }
                guard j <= i else { break }
                let edge = CGFloat(j + 1) - CGFloat(sample(i, j)) / 255
                guard edge <= CGFloat(i) + 0.5 else { break }
                points.append(CGPoint(x: CGFloat(i) + 0.5, y: edge))
            }
            return points
        }
        let top = half(alpha)
        let side = half { alpha($1, $0) }.map { CGPoint(x: $0.y, y: $0.x) }
        guard !side.isEmpty, !top.isEmpty else { return [.zero] }
        return side + top.reversed()
    }
}
