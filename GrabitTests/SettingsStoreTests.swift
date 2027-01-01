import AppKit
import Carbon.HIToolbox
import XCTest
@testable import Grabit

@MainActor
final class SettingsStoreTests: XCTestCase {
    private func isolatedDefaults() throws -> UserDefaults {
        let name = "GrabitTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    func testInitialSettingsAndChangesSurviveReopening() throws {
        let defaults = try isolatedDefaults()
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.value.output, .both)
        XCTAssertTrue(store.value.border)
        XCTAssertEqual(store.value.width, 1)
        XCTAssertEqual(store.value.shortcut(for: .region).display, "⌃⌥⌘4")
        store.value.output = .file
        store.value.directory = URL(fileURLWithPath: "/tmp/screenshots")
        store.value.pattern = "Example {time}"
        store.value.width = 8
        store.value.color = .init(red: 0.4, green: 0.2, blue: 0.1)
        store.value.delay = 5
        store.value.sound = false
        store.value.confirmation = false
        store.value.shortcuts[.window] = Shortcut(code: UInt32(kVK_ANSI_W), modifiers: UInt32(controlKey), key: "w")
        XCTAssertEqual(SettingsStore(defaults: defaults).value, store.value)
        let upgraded = SettingsStore(defaults: defaults)
        XCTAssertEqual(upgraded.value.theme, .system)
        upgraded.value.theme = .dark
        XCTAssertEqual(upgraded.value.gif, GIFSettings())
        XCTAssertEqual(upgraded.value.previousScreenshots, 10)
        upgraded.value.previousScreenshots = 20
        upgraded.value.gif.fps = 15
        upgraded.value.gif.duration = 8
        upgraded.value.gif.limitSize = false
        XCTAssertEqual(SettingsStore(defaults: defaults).value, upgraded.value)
        upgraded.value.theme = .light
        XCTAssertEqual(SettingsStore(defaults: defaults).value.theme, .light)
    }

    func testChangingOutputAndBorderAffectsNextImageWithoutRestart() throws {
        let store = SettingsStore(defaults: try isolatedDefaults())
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let historyDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let coordinator = CaptureCoordinator(settings: store, history: ScreenshotHistory(directory: historyDirectory) { 10 })
        func lastScreenshot() throws -> Data { try Data(contentsOf: XCTUnwrap(coordinator.history.items.last).url) }
        let board = NSPasteboard.withUniqueName()
        defer {
            board.releaseGlobally()
            try? FileManager.default.removeItem(at: directory)
            try? FileManager.default.removeItem(at: historyDirectory)
        }
        let context = try XCTUnwrap(CGContext(data: nil, width: 10, height: 12, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try XCTUnwrap(context.makeImage())
        store.value.sound = false
        store.value.confirmation = false
        store.value.directory = directory
        store.value.pattern = "Sample"
        store.value.output = .clipboard
        store.value.width = 3
        try coordinator.deliver(image, pasteboard: board)
        let data = try XCTUnwrap(board.data(forType: .png))
        XCTAssertEqual(try lastScreenshot(), data)
        XCTAssertEqual(NSBitmapImageRep(data: data)?.pixelsWide, 16)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))

        store.value.output = .file
        store.value.border = false
        try coordinator.deliver(image, pasteboard: board)
        let file = try Data(contentsOf: directory.appendingPathComponent("Sample.png"))
        XCTAssertEqual(try lastScreenshot(), file)
        XCTAssertEqual(NSBitmapImageRep(data: file)?.pixelsWide, 10)
        XCTAssertEqual(board.data(forType: .png), data)

        store.value.output = .both
        try coordinator.deliver(image, pasteboard: board)
        let second = try Data(contentsOf: directory.appendingPathComponent("Sample (1).png"))
        XCTAssertEqual(board.data(forType: .png), second)

        store.value.pattern = "../outside"
        XCTAssertThrowsError(try coordinator.deliver(image, pasteboard: board)) { error in
            guard case GrabitError.partialOutput(_, let cause) = error,
                  case GrabitError.invalidFilename = cause else {
                return XCTFail("Expected a clipboard success and a filename error: \(error)")
            }
        }
        XCTAssertNotNil(board.data(forType: .png))
    }

    func testConflictsLeaveRegisteredShortcutIntact() throws {
        let store = SettingsStore(defaults: try isolatedDefaults())
        let hotkeys = HotkeyManager(settings: store)
        defer { hotkeys.stop() }
        let original = Shortcut(code: UInt32(kVK_ANSI_R), modifiers: UInt32(controlKey | optionKey | shiftKey | cmdKey), key: "r")
        hotkeys.assign(original, to: .region)
        XCTAssertTrue(hotkeys.isActive(.region))
        hotkeys.assign(HotkeyAction.window.defaultShortcut, to: .region)
        XCTAssertNotNil(hotkeys.errors[.region])
        hotkeys.assign(Shortcut(code: UInt32(kVK_ANSI_4), modifiers: UInt32(cmdKey | shiftKey), key: "4"), to: .region)
        XCTAssertNotNil(hotkeys.errors[.region])
        XCTAssertEqual(store.value.shortcut(for: .region), original)
        XCTAssertTrue(hotkeys.isActive(.region))
    }
}
