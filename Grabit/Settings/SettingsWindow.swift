import SwiftUI

/// Settings with standard toolbar tabs. The window resizes to fit the selected pane.
final class SettingsTabs: NSTabViewController {
    private let hotkeys: HotkeyManager

    init(store: SettingsStore, history: ScreenshotHistory, hotkeys: HotkeyManager) {
        self.hotkeys = hotkeys
        super.init(nibName: nil, bundle: nil)
        tabStyle = .toolbar
        add("General", "gearshape", GeneralSettings(store: store))
        add("Capture", "camera", CaptureSettingsPane(store: store, history: history))
        add("Border", "square.dashed", BorderSettings(store: store))
        add("Output", "folder", OutputSettings(store: store))
        add("GIF", "film", GIFSettingsPane(store: store))
        add("Hotkeys", "keyboard", HotkeySettings(store: store, hotkeys: hotkeys))
        add("About", "info.circle", AboutSettings())
    }

    required init?(coder: NSCoder) { nil }

    private func add(_ title: String, _ symbol: String, _ pane: some View) {
        let host = NSHostingController(rootView: pane.formStyle(.grouped)
            .frame(width: 500).fixedSize(horizontal: false, vertical: true))
        host.sizingOptions = .preferredContentSize
        host.title = title
        let item = NSTabViewItem(viewController: host)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        addTabViewItem(item)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        fitWindow()
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        hotkeys.cancelRecording()
        fitWindow()
    }

    override func preferredContentSizeDidChange(for viewController: NSViewController) {
        super.preferredContentSizeDidChange(for: viewController)
        fitWindow()
    }

    private func fitWindow() {
        guard let window = view.window, tabViewItems.indices.contains(selectedTabViewItemIndex),
              let pane = tabViewItems[selectedTabViewItemIndex].viewController else { return }
        let size = pane.preferredContentSize
        guard size.width > 0, size.height > 0 else { return }
        var frame = window.frameRect(forContentRect: CGRect(origin: .zero, size: size))
        frame.origin = CGPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        if frame != window.frame { window.setFrame(frame, display: true) }
    }
}

/// Help text shown under a group of settings.
struct SettingsNote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
    }
}

struct SettingsError: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.red)
    }
}
