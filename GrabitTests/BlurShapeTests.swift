import AppKit
import XCTest
@testable import Grabit

final class BlurShapeTests: XCTestCase {
    func testRoundBlurSpansWideDragButPreservesCornersUnlikeDefaultBlur() throws {
        let frame = CGRect(x: 0, y: 0, width: 120, height: 80)
        let context = try XCTUnwrap(CGContext(data: nil, width: 120, height: 80, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(frame)
        context.setFillColor(gray: 1, alpha: 1)
        for x in [8, 26, 60] {
            context.fill(CGRect(x: x, y: 0, width: 1, height: 80))
        }
        let image = try XCTUnwrap(context.makeImage())
        let start = CGPoint(x: 100, y: 60), end = CGPoint(x: 20, y: 20)
        let square = try XCTUnwrap(Markup.drag(from: start, to: end, in: frame, pixels: frame.size, blur: true))
        let round = try XCTUnwrap(Markup.drag(from: start, to: end, in: frame, pixels: frame.size,
                                              blur: true, shape: .round))
        for (edit, preservesCorner) in [(square, false), (round, true)] {
            let output = NSBitmapImageRep(cgImage: try MarkupRenderer.render(image, edits: [edit]))
            func brightness(_ x: Int, _ y: Int) throws -> CGFloat {
                try XCTUnwrap(output.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)).redComponent
            }
            XCTAssertGreaterThan(try brightness(8, 40), 0.99)
            XCTAssertLessThan(try brightness(60, 40), 0.9)
            XCTAssertLessThan(try brightness(26, 40), 0.9)
            if preservesCorner {
                XCTAssertGreaterThan(try brightness(26, 23), 0.99)
            } else {
                XCTAssertLessThan(try brightness(26, 23), 0.9)
            }
        }
    }
}
