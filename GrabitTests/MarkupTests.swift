import AppKit
import XCTest
@testable import Grabit

final class MarkupTests: XCTestCase {
    @MainActor
    private func makeHistory(_ images: [Data]) throws -> ScreenshotHistory {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let history = ScreenshotHistory(directory: directory) { 10 }
        for image in images { try history.add(image) }
        return history
    }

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
    func testConfirmationOffersEditWithoutOpeningAutomatically() throws {
        guard !NSScreen.screens.isEmpty else { throw XCTSkip("Requires a display") }
        var clicked = false
        CaptureFeedback.show(.clipboard) { clicked = true }
        defer { CaptureFeedback.dismiss() }
        let buttons = visibleButtons()
        let edit = try XCTUnwrap(buttons.first { $0.title == "Edit" })
        XCTAssertFalse(buttons.contains { $0.title == "View" })
        XCTAssertFalse(clicked)
        edit.performClick(nil)
        XCTAssertTrue(clicked)

        var openedGIF = false
        CaptureFeedback.showGIF(.both) { openedGIF = true }
        let gifButtons = visibleButtons()
        XCTAssertFalse(gifButtons.contains { $0.title == "View" })
        try XCTUnwrap(gifButtons.first { $0.title == "Edit" }).performClick(nil)
        XCTAssertTrue(openedGIF)
    }

    @MainActor
    func testEditsAndCopiesAtOriginalSize() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let original = try PNGEncoder.encode(stripes())
        try ClipboardWriter.writePNG(original, to: board)
        let changeCount = board.changeCount
        let editor = ScreenshotEditor(history: try makeHistory([original]), pasteboard: board)
        editor.open()
        XCTAssertEqual(board.changeCount, changeCount, "Opening must not touch the clipboard")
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
        let undo = try item("Undo")
        XCTAssertFalse(undo.isEnabled)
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
        let editor = ScreenshotEditor(history: try makeHistory([original]), pasteboard: board)
        editor.open()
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
    func testArrowKeysAndThumbnailsMoveBetweenScreenshotsAndKeepEdits() throws {
        func solid(_ width: Int) throws -> Data {
            let context = try XCTUnwrap(CGContext(data: nil, width: width, height: 80, bitsPerComponent: 8, bytesPerRow: 0,
                                                 space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            return try PNGEncoder.encode(XCTUnwrap(context.makeImage()))
        }
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let history = try makeHistory([solid(100), solid(110), solid(120)])
        let editor = ScreenshotEditor(history: history, pasteboard: board)
        editor.open()
        let window = try XCTUnwrap(NSApp.windows.first { $0.title == "Screenshot" && $0.isVisible })
        defer { if window.isVisible { window.close() } }
        let view = try XCTUnwrap(window.contentView)
        view.layoutSubtreeIfNeeded()
        func thumbnails(in view: NSView) -> [ThumbnailButton] {
            view.subviews.flatMap { ($0 as? ThumbnailButton).map { [$0] } ?? thumbnails(in: $0) }
        }
        func current() -> Int? { thumbnails(in: view).firstIndex(where: \.isCurrent) }
        func press(_ key: Int) throws {
            let text = String(UnicodeScalar(UInt16(key))!)
            // Real arrow keys carry these flags.
            window.sendEvent(try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: [.function, .numericPad], timestamp: 0, windowNumber: window.windowNumber, context: nil,
                characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: key == NSLeftArrowFunctionKey ? 123 : 124)))
        }
        let undo = try XCTUnwrap(window.toolbar?.items.first { $0.label == "Undo" })
        XCTAssertEqual(current(), 2, "Opens on the latest")
        try press(NSRightArrowFunctionKey)
        XCTAssertEqual(current(), 2, "Stops at the newest")

        let canvas = try XCTUnwrap(view.subviews.first)
        for (type, offset) in [(NSEvent.EventType.leftMouseDown, -100.0), (.leftMouseDragged, 100), (.leftMouseUp, 100)] {
            let point = canvas.convert(CGPoint(x: canvas.bounds.midX + offset, y: canvas.bounds.midY), to: nil)
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            switch type {
            case .leftMouseDown: canvas.mouseDown(with: event)
            case .leftMouseDragged: canvas.mouseDragged(with: event)
            default: canvas.mouseUp(with: event)
            }
        }
        XCTAssertTrue(undo.isEnabled)
        try press(NSLeftArrowFunctionKey)
        XCTAssertEqual(current(), 1)
        XCTAssertFalse(undo.isEnabled, "Undo belongs to the screenshot that was edited")
        thumbnails(in: view)[0].performClick(nil)
        XCTAssertEqual(current(), 0)
        try press(NSLeftArrowFunctionKey)
        XCTAssertEqual(current(), 0, "Stops at the oldest")

        try history.add(solid(130))
        XCTAssertEqual(thumbnails(in: view).count, 4)
        XCTAssertEqual(current(), 0, "A new capture must not change what is being edited")

        thumbnails(in: view)[2].performClick(nil)
        XCTAssertTrue(undo.isEnabled, "Edits are kept while the window is open")
        let copy = try XCTUnwrap(window.toolbar?.items.first { $0.label == "Copy" })
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(copy.action), to: copy.target, from: copy))
        let rep = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(board.data(forType: .png))))
        XCTAssertEqual(rep.pixelsWide, 120)
        XCTAssertGreaterThan(try XCTUnwrap(rep.colorAt(x: 60, y: 40)).alphaComponent, 0.5, "The arrow is copied")
        XCTAssertFalse(window.isVisible)

        editor.open()
        let reopened = try XCTUnwrap(NSApp.windows.first { $0.title == "Screenshot" && $0.isVisible })
        try history.removeAll()
        XCTAssertFalse(reopened.isVisible, "Clearing closes the editor")
    }
}
