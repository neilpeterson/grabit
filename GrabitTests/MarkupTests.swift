import AppKit
import XCTest
@testable import Grabit

final class MarkupTests: XCTestCase {
    private func stripes() throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: 120, height: 80, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for x in 0..<120 {
            context.setFillColor(gray: x.isMultiple(of: 2) ? 0 : 1, alpha: 1)
            context.fill(CGRect(x: x, y: 0, width: 1, height: 80))
        }
        return try XCTUnwrap(context.makeImage())
    }

    func testBlurIsConfinedToReverseDragWithScaledAndOffsetPreview() throws {
        let frame = CGRect(x: 10, y: 20, width: 60, height: 40)
        let edit = try XCTUnwrap(Markup.drag(from: CGPoint(x: 60, y: 35), to: CGPoint(x: 20, y: 15),
                                             in: frame, pixels: CGSize(width: 120, height: 80), blur: true))
        let output = try MarkupRenderer.render(stripes(), edits: [edit])
        let rep = NSBitmapImageRep(cgImage: output)
        // NSBitmapImageRep rows count down from the top, unlike the canvas.
        let inside = try XCTUnwrap(rep.colorAt(x: 60, y: 65)?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(inside.redComponent, 0.2)
        XCTAssertLessThan(inside.redComponent, 0.9)
        for point in [(60, 15), (18, 65), (100, 65)] {
            let outside = try XCTUnwrap(rep.colorAt(x: point.0, y: point.1)?.usingColorSpace(.sRGB))
            XCTAssertLessThan(outside.redComponent, 0.01)
        }
    }

    @MainActor
    func testConfirmationOffersViewAndEditWithoutOpeningAutomatically() throws {
        guard !NSScreen.screens.isEmpty else { throw XCTSkip("Requires a display") }
        var clicked: ScreenshotMode?
        CaptureFeedback.show(.clipboard) { clicked = $0 }
        defer { CaptureFeedback.dismiss() }
        let buttons = NSApp.windows.filter(\.isVisible).flatMap { $0.contentView?.subviews ?? [] }
            .compactMap { $0 as? NSButton }
        let edit = try XCTUnwrap(buttons.first { $0.title == "Edit" })
        XCTAssertNil(clicked)
        try XCTUnwrap(buttons.first { $0.title == "View" }).performClick(nil)
        XCTAssertEqual(clicked, .view)
        edit.performClick(nil)
        XCTAssertEqual(clicked, .edit)

        var openedGIF = false
        CaptureFeedback.showGIF(.both) { openedGIF = true }
        let gifButtons = NSApp.windows.filter(\.isVisible).flatMap { $0.contentView?.subviews ?? [] }
            .compactMap { $0 as? NSButton }
        XCTAssertFalse(gifButtons.contains { $0.title == "View" })
        try XCTUnwrap(gifButtons.first { $0.title == "Edit" }).performClick(nil)
        XCTAssertTrue(openedGIF)
    }

    @MainActor
    func testReadOnlyViewCanSwitchToEditingAndCopyAtOriginalSize() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let editor = ScreenshotEditor()
        let original = try PNGEncoder.encode(stripes())
        try ClipboardWriter.writePNG(original, to: board)
        editor.open(original, mode: .view, pasteboard: board)
        let window = try XCTUnwrap(NSApp.windows.first { $0.title == "View Screenshot" })
        defer { if window.isVisible { window.close() } }
        let view = try XCTUnwrap(window.contentView)
        view.layoutSubtreeIfNeeded()
        let bar = try XCTUnwrap(view.subviews.compactMap { $0 as? NSStackView }.first)
        let buttons = bar.views.compactMap { $0 as? NSButton }
        let canvas = try XCTUnwrap(view.subviews.first { $0 !== bar })
        func drag(_ offset: CGFloat, height: CGFloat = 0, from: CGFloat = -100, to: CGFloat = 100) throws {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseDragged, .leftMouseUp] {
                let x = canvas.bounds.midX + (type == .leftMouseDown ? from : to)
                let y = canvas.bounds.midY + offset + (type == .leftMouseDown ? 0 : height)
                let point = canvas.convert(CGPoint(x: x, y: y), to: nil)
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
                switch type {
                case .leftMouseDown: canvas.mouseDown(with: event)
                case .leftMouseDragged: canvas.mouseDragged(with: event)
                default: canvas.mouseUp(with: event)
                }
            }
        }
        let undo = try XCTUnwrap(buttons.first { $0.title == "Undo" })
        try drag(0)
        XCTAssertFalse(undo.isEnabled)
        XCTAssertEqual(board.data(forType: .png), original)
        try XCTUnwrap(buttons.first { $0.title == "Edit" }).performClick(nil)
        XCTAssertEqual(window.title, "Edit Screenshot")
        view.layoutSubtreeIfNeeded()
        try drag(60)
        undo.performClick(nil)
        XCTAssertFalse(undo.isEnabled)
        try drag(0)
        XCTAssertTrue(undo.isEnabled)
        let tools = try XCTUnwrap(bar.views.compactMap { $0 as? NSSegmentedControl }.first)
        let round = try XCTUnwrap((0..<tools.segmentCount).first { tools.label(forSegment: $0)?.contains("Round") == true })
        tools.selectedSegment = round
        XCTAssertTrue(tools.sendAction(tools.action, to: tools.target))
        try drag(-50, height: 100)
        undo.performClick(nil)
        XCTAssertTrue(undo.isEnabled, "Undoing the blur should preserve the arrow")
        try drag(0, height: 75, from: 0, to: 0)
        undo.performClick(nil)
        XCTAssertTrue(undo.isEnabled, "Undoing a move should restore the original arrow")
        try drag(0, height: 75, from: 0, to: 0)
        // Swing the rotation handle from above the midpoint to its right.
        try drag(75 + 28, height: -28, from: 0, to: 28)
        XCTAssertEqual(board.data(forType: .png), original)
        try XCTUnwrap(buttons.first { $0.title == "Copy" }).performClick(nil)
        let data = try XCTUnwrap(board.data(forType: .png))
        let rep = try XCTUnwrap(NSBitmapImageRep(data: data))
        XCTAssertEqual(rep.pixelsWide, 120)
        XCTAssertEqual(rep.pixelsHigh, 80)
        let center = try XCTUnwrap(rep.colorAt(x: 54, y: 40)?.usingColorSpace(.sRGB))
        XCTAssertLessThan(center.redComponent, 0.05, "Moving an arrow must restore the original stripe")
        let scale = min((canvas.bounds.width - 32) / 120, (canvas.bounds.height - 32) / 80)
        let moved = try XCTUnwrap(rep.colorAt(x: 60, y: Int(40 - 125 / scale))?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(moved.redComponent, 0.8)
        XCTAssertLessThan(moved.greenComponent, 0.3)
        XCTAssertFalse(window.isVisible)
    }
}
