import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarController: MenuBarController?
    private let coordinator = CaptureCoordinator()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Unit tests run inside the app; don't put an icon in the menu bar for them.
        guard NSClassFromString("XCTestCase") == nil else { return }
        menuBarController = MenuBarController(coordinator: coordinator)
    }
}
