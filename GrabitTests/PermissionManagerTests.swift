import AppKit
import ScreenCaptureKit
import XCTest
@testable import Grabit

final class PermissionManagerTests: XCTestCase {
    @MainActor
    func testPermissionGuidanceSurvivesCountdownAndClearsOnSuccess() {
        let settings = SettingsStore()
        let coordinator = CaptureCoordinator(settings: settings)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        defer { NSStatusBar.system.removeStatusItem(item) }
        let controller = MenuBarController(coordinator: coordinator, settings: settings,
                                           hotkeys: HotkeyManager(settings: settings), statusItem: item)
        withExtendedLifetime(controller) {
            let original = item.menu?.items.map(\.title)
            coordinator.accessNeeded?(true)
            coordinator.countdownChanged?(3)
            coordinator.countdownChanged?(nil)
            coordinator.accessNeeded?(true)
            XCTAssertEqual(item.button?.title, " !")
            XCTAssertEqual(item.menu?.items.filter { $0.title == "Open Screen Recording Settings…" }.count, 1)
            XCTAssertNotNil(item.menu?.item(withTitle: "Capture Region"))
            coordinator.accessNeeded?(false)
            XCTAssertEqual(item.button?.title, "")
            XCTAssertEqual(item.menu?.items.map(\.title), original)
        }
    }

    @MainActor
    func testOnlyScreenCaptureDenialTriggersSettingsGuidance() {
        let denial = NSError(domain: SCStreamErrorDomain, code: -3801)
        XCTAssertTrue(PermissionManager.isScreenRecordingDenied(denial))
        XCTAssertFalse(PermissionManager.isScreenRecordingDenied(NSError(domain: NSCocoaErrorDomain, code: denial.code)))
        XCTAssertFalse(PermissionManager.isScreenRecordingDenied(NSError(domain: SCStreamErrorDomain, code: -3802)))
    }
}
