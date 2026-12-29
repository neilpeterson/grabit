import ScreenCaptureKit
import XCTest
@testable import Grabit

final class SelectionTests: XCTestCase {
    private let bounds = CGRect(x: 0, y: 0, width: 800, height: 600)

    func testReverseDragSnapsToRetinaPixelsAndFlipsToDisplayCoordinates() {
        let rect = SelectionGeometry.rectangle(from: CGPoint(x: 150.6, y: 200.4),
                                               to: CGPoint(x: 50.1, y: 100.2), bounds: bounds, scale: 2)
        XCTAssertEqual(SelectionGeometry.flip(rect, height: bounds.height),
                       CGRect(x: 50, y: 399.5, width: 100.5, height: 100.5))
    }

    func testDragStopsAtStartingDisplayAndClickIsEmpty() {
        let start = CGPoint(x: 20, y: 40)
        let rect = SelectionGeometry.rectangle(from: start, to: CGPoint(x: -100, y: 750), bounds: bounds, scale: 1)
        XCTAssertEqual(rect, CGRect(x: 0, y: 40, width: 20, height: 560))
        XCTAssertTrue(SelectionGeometry.rectangle(from: start, to: start, bounds: bounds, scale: 1).isEmpty)
    }

    func testWindowAboveAndLeftOfPrimaryDisplay() {
        let window = CGRect(x: -500, y: -300, width: 400, height: 200)
        XCTAssertEqual(SelectionGeometry.flip(window, height: 900),
                       CGRect(x: -500, y: 1000, width: 400, height: 200))
    }

    @MainActor
    func testWindowAndFullDisplayUseUncroppedFilterPixels() {
        let window = ScreenCapturer.configuration(contentSize: CGSize(width: 600.5, height: 400),
                                                  scale: 2, region: nil, isWindow: true)
        XCTAssertTrue(window.ignoreShadowsSingleWindow)
        XCTAssertFalse(window.shouldBeOpaque)
        XCTAssertEqual(window.sourceRect, .zero)
        XCTAssertEqual(window.width, 1201)
        XCTAssertEqual(window.height, 800)

        let display = ScreenCapturer.configuration(contentSize: CGSize(width: 1920, height: 1080),
                                                   scale: 1, region: nil, isWindow: false)
        XCTAssertEqual(display.sourceRect, .zero)
        XCTAssertEqual(display.width, 1920)
        XCTAssertEqual(display.height, 1080)
    }

    @MainActor
    func testRegionKeepsCropInPointsButSizesFramesInPixels() {
        let region = CGRect(x: 12.5, y: 40, width: 100, height: 50.5)
        let config = ScreenCapturer.configuration(contentSize: bounds.size, scale: 2, region: region, isWindow: false)
        XCTAssertEqual(config.sourceRect, region)
        XCTAssertEqual(config.width, 200)
        XCTAssertEqual(config.height, 101)
    }

    @MainActor
    func testEscapeDismissesEverySelectionPanel() async throws {
        guard !NSScreen.screens.isEmpty else { throw XCTSkip("Requires a display") }
        let overlay = SelectionOverlay()
        let existing = Set(NSApp.windows.map(ObjectIdentifier.init))
        let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                   timestamp: 0, windowNumber: 0, context: nil,
                                                   characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                                                   isARepeat: false, keyCode: 53))
        let dismiss = Task { @MainActor in
            let panels = NSApp.windows.filter { !existing.contains(ObjectIdentifier($0)) && $0.level == .screenSaver }
            XCTAssertEqual(panels.count, NSScreen.screens.count)
            panels.first?.keyDown(with: escape)
            if panels.isEmpty { overlay.finish(nil) }
            return panels
        }
        do {
            _ = try await overlay.select()
            XCTFail("Escape should cancel the selection")
        } catch is CancellationError {
            let panels = await dismiss.value
            XCTAssertTrue(panels.allSatisfy { !$0.isVisible })
        }
    }

    @MainActor
    func testCancelledDelayClearsCountdownWithoutCapturing() async throws {
        var updates: [Int?] = []
        let task = Task {
            try await DelayTimer.wait(seconds: 3) { remaining in
                updates.append(remaining)
                if remaining == 3 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        do {
            try await task.value
            XCTFail("Cancelled delay should not proceed to capture")
        } catch is CancellationError {
            XCTAssertEqual(updates, [3, nil])
        }
    }
}
