import AppKit
import ScreenCaptureKit

struct WindowPicker {
    let windows: [SCWindow]

    init(windows: [SCWindow]) {
        // ScreenCaptureKit doesn't promise front-to-back ordering.
        let entries = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        let candidates = windows.filter {
            $0.windowLayer == 0 && $0.owningApplication?.processID != ProcessInfo.processInfo.processIdentifier
        }
        let byID = Dictionary(uniqueKeysWithValues: candidates.map { ($0.windowID, $0) })
        self.windows = entries.compactMap { entry in
            guard let id = entry[kCGWindowNumber as String] as? CGWindowID else { return nil }
            return byID[id]
        }
    }
}

enum SelectionGeometry {
    static func rectangle(from start: CGPoint, to end: CGPoint, bounds: CGRect, scale: CGFloat) -> CGRect {
        func snap(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
        let x = snap(start.x), y = snap(start.y)
        return CGRect(x: x, y: y, width: snap(end.x) - x, height: snap(end.y) - y)
            .standardized.intersection(bounds)
    }

    // AppKit uses a bottom-left origin, ScreenCaptureKit a top-left origin.
    static func flip(_ rect: CGRect, height: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    }
}

@MainActor
final class SelectionOverlay {
    struct Selection {
        let screen: NSScreen
        let region: CGRect?
        let window: SCWindow?
    }

    let picker: WindowPicker?
    private var panels: [SelectionPanel] = []
    private var continuation: CheckedContinuation<Selection, Error>?
    private var screenObserver: NSObjectProtocol?

    init(picker: WindowPicker? = nil) {
        self.picker = picker
    }

    func select() async throws -> Selection {
        guard let primary = NSScreen.screens.first else { throw GrabitError.noDisplayFound }
        defer {
            if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
            panels.forEach { $0.orderOut(nil) }
            panels.removeAll()
        }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            for screen in NSScreen.screens {
                let panel = SelectionPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                           backing: .buffered, defer: false)
                panel.level = .screenSaver
                panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                panel.isOpaque = false
                panel.backgroundColor = .clear
                panel.hasShadow = false
                panel.acceptsMouseMovedEvents = true
                panel.contentView = SelectionView(screen: screen, overlay: self)
                panels.append(panel)
                panel.orderFrontRegardless()
            }
            panels.first?.makeKey()
            if picker != nil { highlight(at: NSEvent.mouseLocation, primaryHeight: primary.frame.height) }
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.finish(nil) }
            }
        }
    }

    @discardableResult
    func highlight(at point: CGPoint, primaryHeight: CGFloat) -> SCWindow? {
        let location = CGPoint(x: point.x, y: primaryHeight - point.y)
        let window = picker?.windows.first { $0.frame.contains(location) }
        for panel in panels {
            guard let view = panel.contentView as? SelectionView else { continue }
            view.selection = window.map {
                panel.convertFromScreen(SelectionGeometry.flip($0.frame, height: primaryHeight))
            }
        }
        return window
    }

    func finish(_ result: Selection?) {
        guard let continuation else { return }
        self.continuation = nil
        if let result {
            continuation.resume(returning: result)
        } else {
            continuation.resume(throwing: CancellationError())
        }
    }
}

private final class SelectionPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { (contentView as? SelectionView)?.overlay?.finish(nil) }
    }
}

private final class SelectionView: NSView {
    weak var overlay: SelectionOverlay?
    private let screen: NSScreen
    private var start: CGPoint?
    var selection: CGRect? { didSet { if oldValue != selection { needsDisplay = true } } }

    init(screen: NSScreen, overlay: SelectionOverlay) {
        self.screen = screen
        self.overlay = overlay
        super.init(frame: CGRect(origin: .zero, size: screen.frame.size))
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect],
                                      owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: overlay?.picker == nil ? .crosshair : .pointingHand)
    }

    override func mouseMoved(with event: NSEvent) {
        guard overlay?.picker != nil, let primary = NSScreen.screens.first else { return }
        overlay?.highlight(at: NSEvent.mouseLocation, primaryHeight: primary.frame.height)
    }

    override func mouseDown(with event: NSEvent) {
        if overlay?.picker == nil { start = event.locationInWindow }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        selection = SelectionGeometry.rectangle(from: start, to: event.locationInWindow,
                                                bounds: bounds, scale: screen.backingScaleFactor)
    }

    override func mouseUp(with event: NSEvent) {
        guard let overlay else { return }
        if overlay.picker != nil {
            guard let primary = NSScreen.screens.first,
                  let window = overlay.highlight(at: NSEvent.mouseLocation, primaryHeight: primary.frame.height) else { return }
            overlay.finish(.init(screen: screen, region: nil, window: window))
        } else {
            mouseDragged(with: event)
            start = nil
            guard let selection, !selection.isEmpty else { return }
            let rect = SelectionGeometry.flip(selection, height: bounds.height)
            overlay.finish(.init(screen: screen, region: rect, window: nil))
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.4).setFill()
        bounds.fill(using: .copy)
        guard let selection, !selection.isEmpty else { return }
        // Fully transparent panel pixels can pass clicks to the underlying app.
        let picking = overlay?.picker != nil
        (picking ? NSColor.controlAccentColor.withAlphaComponent(0.15) : NSColor.white.withAlphaComponent(0.02)).setFill()
        selection.fill(using: .copy)
        // Stroke outside the selection so the outline doesn't cover what will be captured.
        let outline = NSBezierPath(rect: selection.insetBy(dx: -1, dy: -1))
        outline.lineWidth = 2
        NSColor.controlAccentColor.setStroke()
        outline.stroke()
        if !picking { drawSize(of: selection) }
    }

    private func drawSize(of selection: CGRect) {
        let scale = screen.backingScaleFactor
        let label = NSAttributedString(
            string: "\(Int(selection.width * scale)) × \(Int(selection.height * scale)) px",
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
                         .foregroundColor: NSColor.white]
        )
        let text = label.size()
        let size = CGSize(width: ceil(text.width) + 16, height: ceil(text.height) + 8)
        let origin = CGPoint(x: min(max(0, selection.midX - size.width / 2), bounds.width - size.width),
                             y: max(0, selection.minY - size.height - 8))
        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: CGRect(origin: origin, size: size), xRadius: InterfaceStyle.smallRadius,
                     yRadius: InterfaceStyle.smallRadius).fill()
        label.draw(at: CGPoint(x: origin.x + 8, y: origin.y + 4))
    }
}
