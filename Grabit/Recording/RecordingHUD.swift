import AppKit

@MainActor
final class RecordingHUD: NSObject {
    private let panel: NSPanel
    private let stop: () -> Void
    var windowID: CGWindowID { CGWindowID(panel.windowNumber) }

    init(screen: NSScreen, region: CGRect, stop: @escaping () -> Void) {
        self.stop = stop
        let area = screen.visibleFrame
        let bottom = screen.frame.maxY - region.maxY
        let y = bottom >= area.minY + 52 ? bottom - 48 : area.minY + 8
        let x = min(max(area.minX, screen.frame.minX + region.midX - 68), area.maxX - 136)
        panel = NSPanel(contentRect: NSRect(x: x, y: y, width: 136, height: 36),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let button = NSButton(title: "Stop Recording", target: self, action: #selector(stopClicked))
        button.bezelStyle = .rounded
        button.bezelColor = .systemRed
        button.frame = NSRect(x: 0, y: 0, width: 136, height: 36)
        panel.contentView?.addSubview(button)
        panel.orderFrontRegardless()
    }

    @objc private func stopClicked() { stop() }
    func dismiss() { panel.orderOut(nil) }
}
