import CoreGraphics

enum BorderRenderer {
    /// Returns a new image with a solid border of `width` pixels drawn outside
    /// the original pixels, so each dimension grows by `2 * width` (FR-20).
    static func render(_ image: CGImage, width: Int, color: CGColor) throws -> CGImage {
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
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw GrabitError.imageProcessingFailed("couldn't create drawing context")
        }

        context.interpolationQuality = .none
        context.setFillColor(color)
        context.fill(CGRect(x: 0, y: 0, width: outWidth, height: outHeight))
        let inner = CGRect(x: width, y: width, width: image.width, height: image.height)
        context.clear(inner)
        context.draw(image, in: inner)

        guard let output = context.makeImage() else {
            throw GrabitError.imageProcessingFailed("couldn't create bordered image")
        }
        return output
    }
}
