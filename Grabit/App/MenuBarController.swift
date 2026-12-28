import AppKit
import SwiftUI

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let coordinator: CaptureCoordinator

    private let settings: SettingsStore
    private let hotkeys: HotkeyManager
    private var settingsWindow: NSWindow?
    private var needsAccess = false

    init(coordinator: CaptureCoordinator, settings: SettingsStore, hotkeys: HotkeyManager,
         statusItem: NSStatusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)) {
        self.coordinator = coordinator
        self.settings = settings
        self.hotkeys = hotkeys
        self.statusItem = statusItem
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Grabit")
            image?.isTemplate = true
            button.image = image
        }
        statusItem.menu = makeMenu()
        coordinator.accessNeeded = { [weak self] needed in
            guard let self, needsAccess != needed else { return }
            needsAccess = needed
            statusItem.button?.title = needed ? " !" : ""
            statusItem.button?.toolTip = needed ? "Grabit needs Screen Recording access" : "Grabit"
            statusItem.menu = makeMenu()
        }
        coordinator.countdownChanged = { [weak self] seconds in
            guard let self else { return }
            statusItem.button?.title = seconds.map { " \($0)s" } ?? (needsAccess ? " !" : "")
            if seconds == nil {
                statusItem.menu?.cancelTracking()
                statusItem.menu = makeMenu()
            } else if statusItem.menu?.items.first?.action != #selector(cancelDelay) {
                let menu = NSMenu()
                menu.addItem(withTitle: "Cancel Delayed Capture", action: #selector(cancelDelay), keyEquivalent: "").target = self
                statusItem.menu = menu
            }
        }
    }

    private func makeMenu() -> NSMenu {
        let menu = captureMenu(delay: 0)
        menu.delegate = self
        if needsAccess {
            menu.insertItem(withTitle: "Screen Recording access needed to capture", action: nil, keyEquivalent: "", at: 0)
            menu.insertItem(withTitle: "Open Screen Recording Settings…", action: #selector(openRecordingSettings),
                            keyEquivalent: "", at: 1).target = self
            menu.insertItem(withTitle: "Show This Grabit in Finder", action: #selector(revealApp),
                            keyEquivalent: "", at: 2).target = self
            menu.insertItem(.separator(), at: 3)
        }
        let delayed = NSMenu()
        for delay in CaptureSettings.delays {
            let item = delayed.addItem(withTitle: "\(delay) Seconds", action: nil, keyEquivalent: "")
            item.submenu = captureMenu(delay: delay)
        }
        menu.addItem(withTitle: "Delayed Capture", action: nil, keyEquivalent: "").submenu = delayed

        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self

        let quit = NSMenuItem(title: "Quit Grabit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)

        return menu
    }

    private func captureMenu(delay: Int) -> NSMenu {
        let menu = NSMenu()
        for action in HotkeyAction.allCases {
            guard let mode = action.mode else { continue }
            let item = menu.addItem(withTitle: mode.rawValue, action: #selector(capture(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = action
            item.tag = delay
        }
        return menu
    }

    @objc private func capture(_ sender: NSMenuItem) {
        guard let action = sender.representedObject as? HotkeyAction, let mode = action.mode else { return }
        coordinator.capture(mode, delay: sender.tag == 0 ? nil : sender.tag)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in menu.items {
            guard let action = item.representedObject as? HotkeyAction else { continue }
            let suffix = hotkeys.isActive(action) ? "    " + settings.value.shortcut(for: action).display : ""
            item.title = action.title + suffix
        }
    }

    @objc private func openRecordingSettings() {
        PermissionManager.openSettings()
    }

    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(store: settings, hotkeys: hotkeys)
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Grabit Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func cancelDelay() {
        coordinator.cancelDelay()
    }
}
