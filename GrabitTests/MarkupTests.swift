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
    private func visibleButtons() -> [NSButton] {
        func buttons(in view: NSView) -> [NSButton] {
            view.subviews.flatMap { ($0 as? NSButton).map { [$0] } ?? buttons(in: $0) }
        }
        return NSApp.windows.filter(\.isVisible).compactMap(\.contentView).flatMap(buttons)
    }

    @MainActor
    func testConfirmationOffersViewAndEditWithoutOpeningAutomatically() throws {
        guard !NSScreen.screens.isEmpty else { throw XCTSkip("Requires a display") }
        var clicked: ScreenshotMode?
        CaptureFeedback.show(.clipboard) { clicked = $0 }
        defer { CaptureFeedback.dismiss() }
        let buttons = visibleButtons()
        let edit = try XCTUnwrap(buttons.first { $0.title == "Edit" })
        XCTAssertNil(clicked)
        try XCTUnwrap(buttons.first { $0.title == "View" }).performClick(nil)
        XCTAssertEqual(clicked, .view)
        edit.performClick(nil)
        XCTAssertEqual(clicked, .edit)

        var openedGIF = false
        CaptureFeedback.showGIF(.both) { openedGIF = true }
        let gifButtons = visibleButtons()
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
        let window = try XCTUnwrap(NSApp.windows.first { $0.title == "Screenshot" && $0.isVisible })
        defer { if window.isVisible { window.close() } }
        let view = try XCTUnwrap(window.contentView)
        view.layoutSubtreeIfNeeded()
        let canvas = try XCTUnwrap(view.subviews.first)
        func item(_ label: String) throws -> NSToolbarItem {
            try XCTUnwrap(window.toolbar?.items.first { $0.label == label }, "Missing \(label)")
        }
        func click(_ label: String) throws {
            let item = try item(label)
            XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item))
        }
        func press(_ key: String, _ modifiers: NSEvent.ModifierFlags = []) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key,
                charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0))
            XCTAssertTrue(window.performKeyEquivalent(with: event))
        }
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
        XCTAssertFalse(window.toolbar?.items.contains { ["Tools", "Undo", "Copy"].contains($0.label) } ?? true)
        try drag(0)
        try press("\r")
        XCTAssertTrue(window.isVisible)
        XCTAssertEqual(board.data(forType: .png), original)
        try click("Edit")
        XCTAssertFalse(window.toolbar?.items.contains { $0.label == "Edit" } ?? true)
        let undo = try item("Undo")
        XCTAssertFalse(undo.isEnabled, "Dragging in View must not edit")
        view.layoutSubtreeIfNeeded()
        try drag(60)
        try press("z", .command)
        XCTAssertFalse(undo.isEnabled)
        try drag(0)
        XCTAssertTrue(undo.isEnabled)
        let tools = try XCTUnwrap(try item("Tools") as? NSToolbarItemGroup)
        XCTAssertTrue(tools.subitems.allSatisfy { !$0.label.isEmpty && $0.toolTip != nil && $0.image != nil })
        tools.selectedIndex = try XCTUnwrap(tools.subitems.firstIndex { $0.label == "Round Blur" })
        try click("Tools")
        try drag(-50, height: 100)
        try click("Undo")
        XCTAssertTrue(undo.isEnabled, "Undoing the blur should preserve the arrow")
        try drag(0, height: 75, from: 0, to: 0)
        try click("Undo")
        XCTAssertTrue(undo.isEnabled, "Undoing a move should restore the original arrow")
        try drag(0, height: 75, from: 0, to: 0)
        // Swing the rotation handle from above the midpoint to its right.
        try drag(75 + 28, height: -28, from: 0, to: 28)
        XCTAssertEqual(board.data(forType: .png), original)
        try press("\r")
        let data = try XCTUnwrap(board.data(forType: .png))
        let rep = try XCTUnwrap(NSBitmapImageRep(data: data))
        XCTAssertEqual(rep.pixelsWide, 120)
        XCTAssertEqual(rep.pixelsHigh, 80)
        let center = try XCTUnwrap(rep.colorAt(x: 54, y: 40)?.usingColorSpace(.sRGB))
        XCTAssertLessThan(center.redComponent, 0.05, "Moving an arrow must restore the original stripe")
        let scale = min((canvas.bounds.width - 48) / 120, (canvas.bounds.height - 48) / 80)
        let moved = try XCTUnwrap(rep.colorAt(x: 60, y: Int(40 - 125 / scale))?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(moved.redComponent, 0.8)
        XCTAssertLessThan(moved.greenComponent, 0.3)
        XCTAssertFalse(window.isVisible)
    }

    @MainActor
    func testEscapeClosesEditorWithoutCopying() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let original = try PNGEncoder.encode(stripes())
        try ClipboardWriter.writePNG(original, to: board)
        let changeCount = board.changeCount
        let editor = ScreenshotEditor()
        editor.open(original, pasteboard: board)
        let window = try XCTUnwrap(NSApp.windows.first { $0.title == "Screenshot" && $0.isVisible })
        defer { if window.isVisible { window.close() } }
        let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "\u{1b}",
            charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
        window.sendEvent(escape)
        XCTAssertFalse(window.isVisible)
        XCTAssertEqual(board.changeCount, changeCount)
    }

    @MainActor
    func testOpeningEditorLeavesOtherViewersReadOnly() throws {
        let editor = ScreenshotEditor()
        let png = try PNGEncoder.encode(stripes())
        editor.open(png, mode: .view)
        let viewer = try XCTUnwrap(NSApp.windows.first { $0.title == "Screenshot" && $0.isVisible })
        defer { viewer.close() }
        // Trailing bytes make this a different screenshot, so it gets its own window.
        editor.open(png + Data([0]), mode: .edit)
        let second = try XCTUnwrap(NSApp.windows.first { $0.title == "Screenshot" && $0.isVisible && $0 !== viewer })
        defer { second.close() }
        XCTAssertEqual(viewer.toolbar?.items.map(\.label).filter { !$0.isEmpty }, ["Edit"])
        XCTAssertTrue(second.toolbar?.items.contains { $0.label == "Copy" } == true)
    }
}
