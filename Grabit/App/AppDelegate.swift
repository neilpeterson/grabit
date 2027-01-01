import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarController: MenuBarController?
    private let settings = SettingsStore()
    private var themeSubscription: AnyCancellable?
    private lazy var hotkeys = HotkeyManager(settings: settings)

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Unit tests run inside the app; don't put an icon in the menu bar for them.
        guard NSClassFromString("XCTestCase") == nil else { return }
        themeSubscription = settings.$value.map(\.theme).removeDuplicates().sink { theme in
            NSApp.appearance = theme.appearance
        }
        let coordinator = CaptureCoordinator(
            settings: settings, history: ScreenshotHistory { [settings] in settings.value.previousScreenshots },
            hotkeys: hotkeys)
        menuBarController = MenuBarController(coordinator: coordinator, settings: settings, hotkeys: hotkeys)
        hotkeys.onCapture = { mode in coordinator.capture(mode) }
        hotkeys.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeys.stop()
    }
}
