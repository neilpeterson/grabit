import XCTest
@testable import Grabit

final class RecordingHUDTests: XCTestCase {
    @MainActor
    func testFullDisplayRegistersBothPanelsBeforeShowingAndDismissesBoth() throws {
        guard let screen = NSScreen.screens.last else { throw XCTSkip("Requires a display") }
        let hud = RecordingHUD(screen: screen, region: CGRect(origin: .zero, size: screen.frame.size)) {}
        defer { hud.dismiss() }
        let panels = hud.windowIDs.compactMap { NSApp.window(withWindowNumber: Int($0)) }
        XCTAssertEqual(panels.count, 2)
        XCTAssertTrue(panels.allSatisfy { $0.isVisible && $0.ignoresMouseEvents && $0.contentView?.isHidden == true })

        hud.show()
        let outline = try XCTUnwrap(panels.first { $0.ignoresMouseEvents })
        XCTAssertEqual(outline.frame, screen.frame)
        XCTAssertTrue(panels.contains { !$0.ignoresMouseEvents })
        XCTAssertTrue(panels.allSatisfy { $0.contentView?.isHidden == false })
        hud.dismiss()
        hud.dismiss()
        XCTAssertTrue(panels.allSatisfy { !$0.isVisible })
    }

    @MainActor
    func testOutlineFollowsWindowMovementAndResize() async throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("Requires a display") }
        let initial = CGRect(x: screen.frame.minX + 80, y: screen.frame.maxY - 200, width: 160, height: 120)
        let target = NSPanel(contentRect: initial, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        target.orderFrontRegardless()
        defer { target.orderOut(nil) }
        let hud = RecordingHUD(screen: screen, region: CGRect(x: 80, y: 80, width: 160, height: 120),
                               trackedWindowID: CGWindowID(target.windowNumber)) {}
        defer { hud.dismiss() }
        hud.show()
        let panels = hud.windowIDs.compactMap { NSApp.window(withWindowNumber: Int($0)) }
        let outline = try XCTUnwrap(panels.first { $0.ignoresMouseEvents })
        XCTAssertEqual(outline.frame, initial)
        target.setFrame(CGRect(x: initial.minX + 50, y: initial.minY - 60, width: 240, height: 140), display: true)
        let deadline = ContinuousClock.now + .seconds(2)
        while outline.frame != target.frame && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(outline.frame, target.frame)
        XCTAssertEqual(outline.contentView?.isHidden, false)
    }
}
