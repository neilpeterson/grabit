import AppKit
import ScreenCaptureKit
import XCTest
@testable import Grabit

final class PermissionManagerTests: XCTestCase {
    @MainActor
    func testPermissionGuidanceSurvivesCountdownAndClearsOnSuccess() {
        let settings = SettingsStore()
        let coordinator = CaptureCoordinator(settings: settings, history: ScreenshotHistory(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)) { 10 })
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
            coordinator.recordingChanged?(.recording)
            XCTAssertNil(item.menu?.item(withTitle: "Record GIF"))
            coordinator.recordingChanged?(.encoding)
            coordinator.recordingChanged?(.idle)
            let targets = item.menu?.item(withTitle: "Record GIF")?.submenu?.items
            XCTAssertEqual(targets?.compactMap { $0.representedObject as? CaptureMode },
                           [.gif, .gifWindow, .gifFullScreen])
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
