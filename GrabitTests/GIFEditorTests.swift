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
