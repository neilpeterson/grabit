import AppKit
import XCTest
@testable import Grabit

final class TextAnnotationTests: XCTestCase {
    private let frame = CGRect(x: 10, y: 20, width: 120, height: 80)
    private let pixels = CGSize(width: 240, height: 160)

    func testIgnoresBlankTextAndClicksOutsideImage() {
        XCTAssertNil(TextAnnotation(" \n ", at: CGPoint(x: 30, y: 40), in: frame, pixels: pixels))
        XCTAssertNil(TextAnnotation("Label", at: .zero, in: frame, pixels: pixels))
    }

    func testFlattenedPNGUsesScaledClickAndLeavesOriginalUntouched() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 240, height: 160, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let original = try XCTUnwrap(context.makeImage())
        let text = try XCTUnwrap(TextAnnotation("Hi", at: CGPoint(x: 40, y: 80), in: frame, pixels: pixels))
        let edited = try MarkupRenderer.render(original, edits: [.text(text)])
        let png = try XCTUnwrap(NSBitmapImageRep(data: PNGEncoder.encode(edited)))
        XCTAssertEqual(png.pixelsWide, 240)
        XCTAssertEqual(png.pixelsHigh, 160)
        func inkBounds(_ image: NSBitmapImageRep) throws -> CGRect {
            var ink = CGRect.null
            for y in 0..<image.pixelsHigh {
                for x in 0..<image.pixelsWide {
                    if try XCTUnwrap(image.colorAt(x: x, y: y)).alphaComponent > 0.5 {
                        ink = ink.union(CGRect(x: x, y: y, width: 1, height: 1))
                    }
                }
            }
            return ink
        }
        // PNG rows run down from the top; the canvas counts up from the bottom.
        let ink = try inkBounds(png)
        XCTAssertEqual(ink.minX, 60, accuracy: 3)
        XCTAssertEqual(ink.minY, 40, accuracy: 3)
        XCTAssertGreaterThan(ink.height, 20)
        XCTAssertTrue(try inkBounds(NSBitmapImageRep(cgImage: original)).isNull)
    }
}
