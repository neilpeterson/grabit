import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarController: MenuBarController?
    private let settings = SettingsStore()
    private lazy var hotkeys = HotkeyManager(settings: settings)

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Unit tests run inside the app; don't put an icon in the menu bar for them.
        guard NSClassFromString("XCTestCase") == nil else { return }
        let coordinator = CaptureCoordinator(settings: settings, hotkeys: hotkeys)
        menuBarController = MenuBarController(coordinator: coordinator, settings: settings, hotkeys: hotkeys)
        hotkeys.onCapture = { mode in coordinator.capture(mode) }
        hotkeys.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeys.stop()
    }
}
