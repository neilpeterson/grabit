import AppKit
import XCTest
@testable import Grabit

final class MarkupTransformTests: XCTestCase {
    private let pixels = CGSize(width: 320, height: 240)

    func testMovedRotatedTextUsesSameBoundsForHitTestingAndFlattening() throws {
        let frame = CGRect(x: 10, y: 20, width: 160, height: 120)
        let label = try XCTUnwrap(TextAnnotation("TEST", at: CGPoint(x: 30, y: 90), in: frame, pixels: pixels))
        let moved = try XCTUnwrap(Markup.text(label).moved(by: CGSize(width: 80, height: 0), in: pixels))
        let pivot = moved.center
        XCTAssertEqual(pivot.x, label.center.x + 80, accuracy: 0.01)
        let turned = try XCTUnwrap(moved.rotated(from: CGPoint(x: pivot.x, y: pivot.y + 20),
                                                 to: CGPoint(x: pivot.x + 20, y: pivot.y)))
        XCTAssertEqual(turned.center, pivot)
        XCTAssertFalse(turned.contains(label.center, tolerance: 2))
        XCTAssertTrue(turned.contains(CGPoint(x: pivot.x, y: pivot.y + label.size.width * 0.4), tolerance: 2))
        let context = try XCTUnwrap(CGContext(data: nil, width: 320, height: 240, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let output = try MarkupRenderer.render(XCTUnwrap(context.makeImage()), edits: [turned])
        let rep = NSBitmapImageRep(cgImage: output)
        var ink = CGRect.null
        for y in 0..<output.height {
            for x in 0..<output.width where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 {
                ink = ink.union(CGRect(x: x, y: output.height - y - 1, width: 1, height: 1))
            }
        }
        XCTAssertEqual(ink.midX, pivot.x, accuracy: 2)
        XCTAssertEqual(ink.midY, pivot.y, accuracy: 2)
        XCTAssertEqual(ink.height, label.size.width, accuracy: 4)
        XCTAssertEqual(ink.width, label.size.height, accuracy: 4)
    }

    func testBlurMoveClampsToPixelsAndPreservesMask() throws {
        let rect = CGRect(x: 12, y: 15, width: 80, height: 60)
        for shape in [BlurShape.square, .round] {
            let blur = Markup.blur(rect, shape)
            XCTAssertNil(blur.rotated(from: .zero, to: CGPoint(x: 10, y: 20)))
            XCTAssertNil(blur.moved(by: .zero, in: pixels))
            let moved = try XCTUnwrap(blur.moved(by: CGSize(width: 400, height: -9.7), in: pixels))
            XCTAssertEqual(moved.outline.boundingBoxOfPath, CGRect(x: 240, y: 5, width: 80, height: 60))
            XCTAssertEqual(moved.contains(CGPoint(x: 242, y: 7), tolerance: 1), shape == .square)
            XCTAssertFalse(moved.contains(blur.center, tolerance: 1))
        }
    }

    func testArrowRotatesAboutMidpointWithoutChangingStrokeOrLength() throws {
        let arrow = Markup.arrow(CGPoint(x: 20, y: 40), CGPoint(x: 100, y: 40), 5)
        let start = CGPoint(x: 60, y: 60)
        XCTAssertNil(arrow.rotated(from: start, to: start))
        let turned = try XCTUnwrap(arrow.rotated(from: start, to: CGPoint(x: 40, y: 40)))
        guard case let .arrow(a, b, width) = turned else { return XCTFail("Expected arrow") }
        XCTAssertEqual(a.x, 60, accuracy: 0.01)
        XCTAssertEqual(a.y, 0, accuracy: 0.01)
        XCTAssertEqual(b.x, 60, accuracy: 0.01)
        XCTAssertEqual(b.y, 80, accuracy: 0.01)
        XCTAssertEqual(width, 5)
        XCTAssertTrue(turned.contains(CGPoint(x: 60, y: 72), tolerance: 2))
        XCTAssertFalse(turned.contains(CGPoint(x: 90, y: 40), tolerance: 2))
    }
}
