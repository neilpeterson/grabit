import AppKit
import XCTest
@testable import Grabit

final class GIFEditorTests: XCTestCase {
    private func recording() throws -> GIFRecording {
        let encoder = try GIFEncoder(options: CaptureSettings())
        for i in 0..<6 {
            let context = try XCTUnwrap(CGContext(data: nil, width: 40, height: 30, bitsPerComponent: 8, bytesPerRow: 0,
                                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(gray: CGFloat(i) / 5, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
            try encoder.append(try XCTUnwrap(context.makeImage()), elapsed: Double(i) / 10)
        }
        return GIFRecording(try encoder.finish(duration: 0.6))
    }

    @MainActor
    private func press(_ key: String, _ modifiers: NSEvent.ModifierFlags = [], in window: NSWindow) throws -> Bool {
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key,
            isARepeat: false, keyCode: 0))
        return window.performKeyEquivalent(with: event)
    }

    /// SwiftUI applies state changes asynchronously, so retry until the shortcut is enabled.
    @MainActor
    private func pressWhenReady(_ key: String, _ modifiers: NSEvent.ModifierFlags = [], in window: NSWindow) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while ContinuousClock.now < deadline {
            if try press(key, modifiers, in: window) { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("Shortcut was never handled")
    }

    @MainActor
    private func waitUntilClosed(_ window: NSWindow) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while window.isVisible, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertFalse(window.isVisible)
    }

    @MainActor
    func testKeyboardDeletesUndoesAndExports() async throws {
        var exported: Data?
        let editor = GIFEditor()
        editor.open(try recording()) { exported = $0 }
        let window = try XCTUnwrap(NSApp.windows.first { $0.title == "Edit GIF" && $0.isVisible })
        defer { if window.isVisible { window.close() } }
        try await pressWhenReady("\u{7f}", in: window)
        try await pressWhenReady("z", .command, in: window)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(try press("\r", in: window), "Nothing to export after undoing the only deletion")
        try await pressWhenReady("\u{7f}", in: window)
        try await pressWhenReady("\r", in: window)
        try await waitUntilClosed(window)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(try XCTUnwrap(exported) as CFData, nil))
        XCTAssertEqual(CGImageSourceGetCount(source), 5)
    }

    @MainActor
    func testDoubleClickJoinsHandlesAndGripMovesBoth() async throws {
        var exported: Data?
        let editor = GIFEditor()
        editor.open(try recording()) { exported = $0 }
        let window = try XCTUnwrap(NSApp.windows.first { $0.title == "Edit GIF" && $0.isVisible })
        defer { if window.isVisible { window.close() } }
        // Wait until the frames have loaded and the timeline is laid out.
        try await pressWhenReady("\u{7f}", in: window)
        try await pressWhenReady("z", .command, in: window)
        try await Task.sleep(for: .milliseconds(200))

        let content = try XCTUnwrap(window.contentView)
        let step = (content.bounds.width - 2 * InterfaceStyle.spacing - 28) / 5
        let track: CGFloat = 71, grip: CGFloat = 48
        func handle(_ frame: Int, last: Bool) -> CGFloat { InterfaceStyle.spacing + CGFloat(frame) * step + (last ? 21 : 7) }
        func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, clicks: Int = 1) async throws {
            window.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: y), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: clicks, pressure: 1)))
            try await Task.sleep(for: .milliseconds(30))
        }
        func drag(from: CGFloat, to: CGFloat, y: CGFloat) async throws {
            try await mouse(.leftMouseDown, from, y)
            try await mouse(.leftMouseDragged, (from + to) / 2, y)
            try await mouse(.leftMouseDragged, to, y)
            try await mouse(.leftMouseUp, to, y)
        }
        func pressLeftArrow() async throws {
            let key = String(UnicodeScalar(UInt16(NSLeftArrowFunctionKey))!)
            window.sendEvent(try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 123)))
            try await Task.sleep(for: .milliseconds(100))
        }
        // Select frames 1-5, join the handles on frame 5, then move both back to frame 3:
        // one frame with the arrow key and one with the grip.
        try await drag(from: handle(0, last: true), to: handle(4, last: true), y: track)
        for clicks in 1...2 {
            try await mouse(.leftMouseDown, handle(4, last: true), track, clicks: clicks)
            try await mouse(.leftMouseUp, handle(4, last: true), track, clicks: clicks)
        }
        try await Task.sleep(for: .milliseconds(100))
        let center = InterfaceStyle.spacing + 14
        try await pressLeftArrow()
        try await drag(from: center + 3 * step, to: center + 2 * step, y: grip)
        try await pressWhenReady("\u{7f}", in: window)
        try await pressWhenReady("\r", in: window)
        try await waitUntilClosed(window)

        let source = try XCTUnwrap(CGImageSourceCreateWithData(try XCTUnwrap(exported) as CFData, nil))
        let grays = try (0..<CGImageSourceGetCount(source)).map { frame in
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, frame, nil))
            let color = try XCTUnwrap(NSBitmapImageRep(cgImage: image).colorAt(x: 20, y: 15)?.usingColorSpace(.sRGB))
            return Int((color.redComponent * 5).rounded())
        }
        XCTAssertEqual(grays, [0, 1, 3, 4, 5], "Only the third frame is removed")
    }

    @MainActor
    func testEscapeClosesWithoutExporting() async throws {
        var exported = false
        let editor = GIFEditor()
        editor.open(try recording()) { _ in exported = true }
        let window = try XCTUnwrap(NSApp.windows.first { $0.title == "Edit GIF" && $0.isVisible })
        defer { if window.isVisible { window.close() } }
        try await pressWhenReady("\u{7f}", in: window)
        try await pressWhenReady("\u{1b}", in: window)
        try await waitUntilClosed(window)
        XCTAssertFalse(exported)
    }
}
