import AppKit
import ImageIO

enum ScreenshotMode: CaseIterable {
    case view, edit

    var title: String { self == .view ? "View" : "Edit" }
}

@MainActor
final class ScreenshotEditor: NSObject, NSWindowDelegate {
    private var windows: [NSWindow: Data] = [:]

    func open(_ png: Data, mode: ScreenshotMode = .edit, pasteboard: NSPasteboard = .general) {
        NSApp.activate(ignoringOtherApps: true)
        if let existing = windows.first(where: { $0.value == png })?.key {
            (existing.contentViewController as? EditorController)?.show(mode)
            existing.makeKeyAndOrderFront(nil)
            return
        }
        guard let source = CGImageSourceCreateWithData(png as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            NSAlert(error: GrabitError.imageProcessingFailed("couldn't open the screenshot")).runModal()
            return
        }
        let controller = EditorController(image: image, pasteboard: pasteboard)
        let window = NSWindow(contentViewController: controller)
        controller.show(mode)
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.minSize = NSSize(width: 620, height: 280)
        window.isReleasedWhenClosed = false
        window.delegate = self
        windows[window] = png
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow { windows[window] = nil }
    }
}

private enum MarkupTool: String, CaseIterable {
    case arrow = "Arrow", square = "Square Blur", round = "Round Blur", text = "Text"
}

private final class EditorController: NSViewController {
    private let pasteboard: NSPasteboard
    private let canvas: MarkupCanvas
    private var history: [[Markup]] = []
    private lazy var undo = NSButton(title: "Undo", target: self, action: #selector(undoEdit))
    private lazy var tools = NSSegmentedControl(labels: MarkupTool.allCases.map(\.rawValue), trackingMode: .selectOne,
                                               target: self, action: #selector(toolChanged(_:)))
    private lazy var edit = NSButton(title: "Edit", target: self, action: #selector(startEditing))
    private lazy var cancel = NSButton(title: "Cancel", target: self, action: #selector(closeEditor))
    private lazy var copy = NSButton(title: "Copy", target: self, action: #selector(copyResult))

    init(image: CGImage, pasteboard: NSPasteboard) {
        self.pasteboard = pasteboard
        canvas = MarkupCanvas(image: image)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let available = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1000, height: 750)
        view = NSView(frame: NSRect(x: 0, y: 0, width: min(980, available.width * 0.85),
                                    height: min(720, available.height * 0.8)))
        tools.selectedSegment = 0
        undo.isEnabled = false
        undo.keyEquivalent = "z"
        undo.keyEquivalentModifierMask = .command
        cancel.keyEquivalent = "\u{1b}"
        copy.keyEquivalent = "\r"
        let bar = NSStackView(views: [tools, undo, NSView(), cancel, edit, copy])
        bar.spacing = 10
        for child in [bar, canvas] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            canvas.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 12),
            canvas.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            canvas.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    func show(_ mode: ScreenshotMode) {
        view.window?.title = "\(mode.title) Screenshot"
        tools.isHidden = mode == .view
        undo.isHidden = mode == .view
        copy.isHidden = mode == .view
        edit.isHidden = mode == .edit
        cancel.title = mode == .view ? "Close" : "Cancel"
        canvas.onEdit = mode == .view ? nil : { [weak self] edits, index in
            guard let self else { return }
            let previous = self.canvas.edits
            do {
                try self.canvas.display(edits, selecting: index)
                self.history.append(previous)
                self.undo.isEnabled = true
            } catch { self.presentError(error) }
        }
    }

    @objc private func startEditing() { show(.edit) }

    @objc private func toolChanged(_ sender: NSSegmentedControl) {
        canvas.tool = MarkupTool.allCases[sender.selectedSegment]
    }

    @objc private func undoEdit() {
        guard canvas.onEdit != nil, let previous = history.last else { return }
        do {
            try canvas.display(previous, selecting: nil)
            history.removeLast()
            undo.isEnabled = !history.isEmpty
        } catch { presentError(error) }
    }

    @objc private func closeEditor() { view.window?.close() }

    @objc private func copyResult() {
        guard canvas.onEdit != nil else { return }
        do {
            try ClipboardWriter.writePNG(PNGEncoder.encode(canvas.image), to: pasteboard)
            closeEditor()
        } catch { presentError(error) }
    }
}

private final class MarkupCanvas: NSView {
    private let original: CGImage
    private(set) var image: CGImage
    private(set) var edits: [Markup] = []
    var tool: MarkupTool = .arrow {
        didSet { resetGesture() }
    }
    var onEdit: (([Markup], Int) -> Void)? {
        didSet { resetGesture() }
    }
    private var selected: Int?
    private enum Gesture {
        case draw, move, rotate
    }
    private var gesture: (kind: Gesture, start: CGPoint)?
    private var backdrop: CGImage?
    private var preview: Markup? { didSet { needsDisplay = true } }
    private var pixels: CGSize { CGSize(width: image.width, height: image.height) }
    private var imageFrame: CGRect {
        let scale = min((bounds.width - 32) / pixels.width, (bounds.height - 32) / pixels.height)
        let w = pixels.width * scale, h = pixels.height * scale
        return CGRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
    }

    init(image: CGImage) {
        original = image
        self.image = image
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    func display(_ edits: [Markup], selecting index: Int?) throws {
        image = try MarkupRenderer.render(original, edits: edits)
        self.edits = edits
        resetGesture(selecting: index)
    }

    private func resetGesture(selecting index: Int? = nil) {
        selected = index
        gesture = nil
        backdrop = nil
        preview = nil
        window?.invalidateCursorRects(for: self)
    }

    private var scale: CGFloat { imageFrame.width / pixels.width }

    private func pixel(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - imageFrame.minX) / scale, y: (point.y - imageFrame.minY) / scale)
    }

    private func canvasPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: imageFrame.minX + point.x * scale, y: imageFrame.minY + point.y * scale)
    }

    private func handle(for edit: Markup) -> CGRect? {
        guard let angle = edit.angle else { return nil }
        let center = canvasPoint(edit.center)
        var distance: CGFloat = 28
        if case .text(let text) = edit { distance += text.size.height * scale / 2 }
        for sign: CGFloat in [1, -1] {
            let x = center.x - sign * sin(angle) * distance
            let y = center.y + sign * cos(angle) * distance
            let rect = CGRect(x: x - 10, y: y - 10, width: 20, height: 20)
            if bounds.contains(rect) { return rect }
        }
        // Near a corner both perpendicular positions can fall outside the view.
        let x = center.x + (center.x < bounds.midX ? 28 : -28)
        return CGRect(x: x - 10, y: center.y - 10, width: 20, height: 20)
    }

    override func resetCursorRects() {
        guard onEdit != nil else { return }
        addCursorRect(imageFrame, cursor: tool == .text ? .iBeam : .crosshair)
        if let selected, let rect = handle(for: edits[selected]) { addCursorRect(rect, cursor: .openHand) }
    }

    override func mouseDown(with event: NSEvent) {
        guard onEdit != nil else { return }
        let click = convert(event.locationInWindow, from: nil)
        if let selected, handle(for: edits[selected])?.contains(click) == true {
            gesture = (.rotate, click)
            return
        }
        resetGesture()
        let frame = imageFrame
        guard frame.contains(click), let window else { return }
        if let index = edits.lastIndex(where: { $0.contains(pixel(click), tolerance: 4 / scale) }) {
            selected = index
            gesture = (.move, click)
            return
        }
        guard tool == .text else {
            gesture = (.draw, click)
            return
        }
        let alert = NSAlert()
        alert.messageText = "Add Text"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        field.usesSingleLineMode = true
        field.placeholderString = "Enter text"
        alert.accessoryView = field
        alert.addButton(withTitle: "Add")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self,
                  let annotation = TextAnnotation(field.stringValue, at: click, in: frame, pixels: self.pixels) else { return }
            self.onEdit?(self.edits + [.text(annotation)], self.edits.count)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let gesture else { return }
        let start = gesture.start, end = convert(event.locationInWindow, from: nil)
        if let selected {
            let edit = edits[selected]
            preview = gesture.kind == .rotate
                ? edit.rotated(from: pixel(start), to: pixel(end))
                : edit.moved(by: CGSize(width: (end.x - start.x) / scale, height: (end.y - start.y) / scale),
                             in: pixels)
            // Remove the old mark once, not on every mouse event. As when creating
            // a blur, preview its mask and recompute the actual blur on release.
            if preview != nil, backdrop == nil {
                var remaining = edits
                remaining.remove(at: selected)
                do { backdrop = try MarkupRenderer.render(original, edits: remaining) }
                catch {
                    resetGesture()
                    presentError(error)
                }
            }
        } else {
            preview = Markup.drag(from: start, to: end, in: imageFrame, pixels: pixels, blur: tool != .arrow,
                                  shape: tool == .round ? .round : .square)
        }
    }

    override func mouseUp(with event: NSEvent) {
        mouseDragged(with: event)
        guard let gesture else { return }
        let edit = preview, index = selected
        resetGesture(selecting: index)
        guard let edit else { return }
        var next = edits
        if gesture.kind == .draw {
            next.append(edit)
            onEdit?(next, edits.count)
        } else if let index {
            next[index] = edit
            onEdit?(next, index)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.underPageBackgroundColor.setFill()
        bounds.fill()
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let frame = imageFrame
        context.draw(preview == nil ? image : backdrop ?? image, in: frame)
        if let preview { drawPreview(preview, in: context) }
        if let selected { drawSelection(preview ?? edits[selected], in: context) }
    }

    private func drawSelection(_ edit: Markup, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: imageFrame.minX, y: imageFrame.minY)
        context.scaleBy(x: scale, y: scale)
        context.addPath(edit.outline)
        context.setStrokeColor(NSColor.white.cgColor)
        context.setLineWidth(2 / scale)
        context.strokePath()
        context.addPath(edit.outline)
        context.setStrokeColor(NSColor.black.cgColor)
        context.setLineDash(phase: 0, lengths: [4 / scale, 4 / scale])
        context.setLineWidth(1 / scale)
        context.strokePath()
        context.restoreGState()
        guard let rect = handle(for: edit) else { return }
        context.setFillColor(NSColor.white.cgColor)
        context.fillEllipse(in: rect)
        context.setStrokeColor(NSColor.black.cgColor)
        context.strokeEllipse(in: rect)
        let symbol = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Rotate")
        symbol?.withSymbolConfiguration(.init(paletteColors: [.black]))?.draw(in: rect.insetBy(dx: 3, dy: 3))
    }

    private func drawPreview(_ preview: Markup, in context: CGContext) {
        let frame = imageFrame
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: frame)
        context.translateBy(x: frame.minX, y: frame.minY)
        let scale = frame.width / pixels.width
        context.scaleBy(x: scale, y: scale)
        switch preview {
        case let .arrow(a, b, width):
            MarkupRenderer.arrow(in: context, from: a, to: b, width: width)
        case let .blur(rect, shape):
            context.setFillColor(NSColor.controlAccentColor.withAlphaComponent(0.25).cgColor)
            context.setStrokeColor(NSColor.controlAccentColor.cgColor)
            context.setLineWidth(2 / scale)
            context.addPath(shape.path(in: rect))
            context.drawPath(using: .fillStroke)
        case .text(let annotation):
            annotation.draw(in: context)
        }
    }
}
