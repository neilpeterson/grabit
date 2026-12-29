import AppKit

@MainActor
final class RecordingHUD: NSObject {
    private let panel: NSPanel
    private let outline: NSPanel
    private let trackedWindowID: CGWindowID?
    private var tracking: Task<Void, Never>?
    private let stop: () -> Void
    var windowIDs: [CGWindowID] { [CGWindowID(panel.windowNumber), CGWindowID(outline.windowNumber)] }

    init(screen: NSScreen, region: CGRect, trackedWindowID: CGWindowID? = nil, stop: @escaping () -> Void) {
        self.stop = stop
        self.trackedWindowID = trackedWindowID
        let frame = SelectionGeometry.flip(region, height: screen.frame.height)
            .offsetBy(dx: screen.frame.minX, dy: screen.frame.minY)
        outline = OutlinePanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        let area = screen.visibleFrame
        let y = min(area.maxY - 36, frame.minY >= area.minY + 52 ? frame.minY - 48 : area.minY + 8)
        let x = min(max(area.minX, frame.midX - 68), area.maxX - 136)
        panel = NSPanel(contentRect: NSRect(x: x, y: y, width: 136, height: 36),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        outline.contentView = OutlineView(frame: NSRect(origin: .zero, size: frame.size))
        let button = NSButton(title: "Stop Recording", target: self, action: #selector(stopClicked))
        button.bezelStyle = .rounded
        button.bezelColor = .systemRed
        button.frame = NSRect(x: 0, y: 0, width: 136, height: 36)
        panel.contentView?.addSubview(button)
        // Register both windows for ScreenCaptureKit exclusion before showing any recording UI.
        for window in [outline, panel] {
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = false
            window.hidesOnDeactivate = false
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.contentView?.isHidden = true
            window.orderFrontRegardless()
        }
    }

    func show() {
        panel.contentView?.isHidden = false
        panel.ignoresMouseEvents = false
        guard let trackedWindowID else {
            outline.contentView?.isHidden = false
            return
        }
        tracking = Task { [weak self] in
            while !Task.isCancelled, self != nil {
                self?.updateOutline(for: trackedWindowID)
                do {
                    try await Task.sleep(for: .milliseconds(33))
                } catch {
                    return // Dismissed.
                }
            }
        }
    }

    private func updateOutline(for id: CGWindowID) {
        let windows = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]]
        guard let window = windows?.first, window[kCGWindowIsOnscreen as String] as? Bool == true,
              let bounds = window[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: bounds), !rect.isEmpty,
              let primary = NSScreen.screens.first else {
            outline.contentView?.isHidden = true
            return
        }
        let frame = SelectionGeometry.flip(rect, height: primary.frame.height)
        if outline.frame != frame { outline.setFrame(frame, display: true) }
        outline.contentView?.isHidden = false
    }

    @objc private func stopClicked() { stop() }

    func dismiss() {
        tracking?.cancel()
        tracking = nil
        outline.orderOut(nil)
        panel.orderOut(nil)
    }
}

private final class OutlinePanel: NSPanel {
    // Do not push full-display or partially offscreen outlines below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class OutlineView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        bounds.frame(withWidth: 4)
        NSColor.systemRed.setFill()
        bounds.frame(withWidth: 3)
    }
}
