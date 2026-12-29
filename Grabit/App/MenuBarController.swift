import AppKit
import SwiftUI

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate, NSMenuItemValidation {
    private let statusItem: NSStatusItem
    private let coordinator: CaptureCoordinator

    private let settings: SettingsStore
    private let hotkeys: HotkeyManager
    private var settingsWindow: NSWindow?
    private let editor = ScreenshotEditor()
    private let gifEditor = GIFEditor()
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
        coordinator.openLastScreenshot = { [weak self] mode in self?.openScreenshot(mode) }
        coordinator.openLastGIF = { [weak self] in self?.openLastGIF() }
        coordinator.recordingChanged = { [weak self] state in
            guard let self else { return }
            statusItem.menu?.cancelTracking()
            switch state {
            case .recording:
                statusItem.button?.title = " ● GIF"
                let menu = NSMenu()
                let shortcut = hotkeys.isActive(.gif) ? "    " + settings.value.shortcut(for: .gif).display : ""
                menu.addItem(withTitle: "Stop Recording" + shortcut, action: #selector(stopRecording), keyEquivalent: "").target = self
                statusItem.menu = menu
            case .encoding:
                statusItem.button?.title = " Saving GIF…"
                statusItem.menu = NSMenu()
            case .idle:
                statusItem.button?.title = needsAccess ? " !" : ""
                statusItem.menu = makeMenu()
            }
        }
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
        for mode in ScreenshotMode.allCases {
            let item = menu.addItem(withTitle: "\(mode.title) Last Screenshot…",
                                    action: #selector(openLastScreenshot(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode
        }
        menu.addItem(withTitle: "Edit Last GIF…", action: #selector(openLastGIF), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self

        let quit = NSMenuItem(title: "Quit Grabit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)

        return menu
    }

    private func captureMenu(delay: Int) -> NSMenu {
        let menu = NSMenu()
        let gifMenu = NSMenu()
        if delay == 0 { gifMenu.delegate = self }
        for mode in CaptureMode.allCases {
            let parent = mode.isGIF ? gifMenu : menu
            let item = parent.addItem(withTitle: mode.menuTitle, action: #selector(capture(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode
            item.tag = delay
        }
        menu.addItem(withTitle: HotkeyAction.gif.title, action: nil, keyEquivalent: "").submenu = gifMenu
        return menu
    }

    @objc private func capture(_ sender: NSMenuItem) {
        guard let mode = sender.representedObject as? CaptureMode else { return }
        coordinator.capture(mode, delay: sender.tag == 0 ? nil : sender.tag)
    }

    @objc private func stopRecording() {
        coordinator.capture(.gif)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in menu.items {
            guard let mode = item.representedObject as? CaptureMode,
                  let action = HotkeyAction.allCases.first(where: { $0.mode == mode }) else { continue }
            let suffix = hotkeys.isActive(action) ? "    " + settings.value.shortcut(for: action).display : ""
            item.title = mode.menuTitle + suffix
        }
    }

    @objc private func openLastScreenshot(_ sender: NSMenuItem) {
        guard let mode = sender.representedObject as? ScreenshotMode else { return }
        openScreenshot(mode)
    }

    private func openScreenshot(_ mode: ScreenshotMode) {
        guard let png = coordinator.lastScreenshot else { return }
        CaptureFeedback.dismiss()
        editor.open(png, mode: mode)
    }

    @objc private func openLastGIF() {
        guard let recording = coordinator.lastGIF else { return }
        CaptureFeedback.dismiss()
        gifEditor.open(recording) { [coordinator, settings] data in
            try await coordinator.deliverGIF(data, options: settings.value, isEdit: true)
        }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(openLastScreenshot(_:)): return coordinator.lastScreenshot != nil
        case #selector(openLastGIF): return coordinator.lastGIF != nil
        default: return true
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
