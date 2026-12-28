import CoreGraphics
import XCTest
@testable import Grabit

final class BorderRendererTests: XCTestCase {
    private let black = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)

    func testOutputGrowsByTwiceTheBorderWidth() throws {
        let image = try makeSolidImage(width: 10, height: 6, red: 255, green: 0, blue: 0)
        let output = try BorderRenderer.render(image, width: 1, color: black)
        XCTAssertEqual(output.width, 12)
        XCTAssertEqual(output.height, 8)

        let wide = try BorderRenderer.render(image, width: 3, color: black)
        XCTAssertEqual(wide.width, 16)
        XCTAssertEqual(wide.height, 12)
    }

    func testEdgesAreBorderColorAndInteriorIsUnchanged() throws {
        let image = try makeSolidImage(width: 4, height: 3, red: 255, green: 0, blue: 0)
        let output = try BorderRenderer.render(image, width: 1, color: black)
        let pixels = try rgbaPixels(of: output)

        for y in 0..<output.height {
            for x in 0..<output.width {
                let isEdge = x == 0 || y == 0 || x == output.width - 1 || y == output.height - 1
                let expected: [UInt8] = isEdge ? [0, 0, 0, 255] : [255, 0, 0, 255]
                XCTAssertEqual(pixels[y][x], expected, "pixel (\(x), \(y))")
            }
        }
    }

    func testZeroWidthReturnsOriginalSize() throws {
        let image = try makeSolidImage(width: 5, height: 5, red: 0, green: 255, blue: 0)
        let output = try BorderRenderer.render(image, width: 0, color: black)
        XCTAssertEqual(output.width, 5)
        XCTAssertEqual(output.height, 5)
    }

    // MARK: - Helpers

    private func makeSolidImage(width: Int, height: Int, red: UInt8, green: UInt8, blue: UInt8) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(context.makeImage())
    }

    private func rgbaPixels(of image: CGImage) throws -> [[[UInt8]]] {
        let bytesPerRow = image.width * 4
        var buffer = [UInt8](repeating: 0, count: bytesPerRow * image.height)
        try buffer.withUnsafeMutableBytes { raw in
            let context = try XCTUnwrap(CGContext(
                data: raw.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: bytesPerRow, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return (0..<image.height).map { y in
            (0..<image.width).map { x in
                let i = y * bytesPerRow + x * 4
                return Array(buffer[i..<i + 4])
            }
        }
    }
}
