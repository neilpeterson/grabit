import AppKit
import ImageIO

/// One window for looking at, marking up and moving between recent screenshots.
@MainActor
final class ScreenshotEditor: NSObject, NSWindowDelegate {
    private let history: ScreenshotHistory
    private let pasteboard: NSPasteboard
    private var window: NSWindow?
    private var controller: EditorController? { window?.contentViewController as? EditorController }

    init(history: ScreenshotHistory, pasteboard: NSPasteboard = .general) {
        self.history = history
        self.pasteboard = pasteboard
        super.init()
        history.onChange = { [weak self] in self?.historyChanged() }
    }

    /// Show the latest screenshot, keeping any edits in progress on the others.
    func open() {
        guard let latest = history.items.last else { return }
        NSApp.activate(ignoringOtherApps: true)
        if let controller {
            controller.select(latest)
            window?.makeKeyAndOrderFront(nil)
            return
        }
        let controller = EditorController(history: history, pasteboard: pasteboard)
        let window = NSWindow(contentViewController: controller)
        window.title = "Screenshot"
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.contentMinSize = NSSize(width: 680, height: 320)
        InterfaceStyle.apply(controller.toolbar, to: window)
        window.isReleasedWhenClosed = false
        window.delegate = self
        self.window = window
        guard controller.select(latest) else {
            self.window = nil
            return
        }
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    private func historyChanged() {
        if history.items.isEmpty { window?.close() } else { controller?.refresh() }
    }

    func windowWillClose(_ notification: Notification) { window = nil }
}

private enum MarkupTool: String, CaseIterable {
    case arrow = "Arrow", square = "Square Blur", round = "Round Blur", text = "Text"

    var symbol: String {
        switch self {
        case .arrow: "arrow.up.right"
        case .square: "square.dashed"
        case .round: "circle.dashed"
        case .text: "textformat"
        }
    }
}

private extension NSToolbarItem.Identifier {
    static let tools = Self("tools"), undo = Self("undo"), copy = Self("copy")
}

/// Handles window shortcuts directly, so they work wherever the keyboard focus is.
private final class ShortcutView: NSView {
    var onShortcut: ((NSEvent) -> Bool)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        onShortcut?(event) == true || super.performKeyEquivalent(with: event)
    }

    // Arrow keys aren't key equivalents; they arrive here from the canvas.
    override func keyDown(with event: NSEvent) {
        if onShortcut?(event) != true { super.keyDown(with: event) }
    }
}

private final class EditorController: NSViewController, NSToolbarDelegate {
    private let pasteboard: NSPasteboard
    private let screenshots: ScreenshotHistory
    private let canvas = MarkupCanvas()
    private let strip = ScreenshotStrip()
    private lazy var stripHeight = strip.heightAnchor.constraint(equalToConstant: 0)
    private var current: ScreenshotHistory.Item?
    /// Earlier states of each screenshot's edits, kept until the window closes. The last is the latest.
    private var states: [ScreenshotHistory.Item: [[Markup]]] = [:] {
        didSet { undo.isEnabled = current.flatMap { states[$0] }?.isEmpty == false }
    }
    private var edits: [ScreenshotHistory.Item: [Markup]] = [:]
    private(set) lazy var toolbar: NSToolbar = {
        let toolbar = NSToolbar(identifier: "ScreenshotEditor")
        toolbar.delegate = self
        toolbar.centeredItemIdentifiers = [.tools, .undo]
        return toolbar
    }()
    private lazy var tools: NSToolbarItemGroup = {
        let group = NSToolbarItemGroup(
            itemIdentifier: .tools,
            images: MarkupTool.allCases.map {
                NSImage(systemSymbolName: $0.symbol, accessibilityDescription: $0.rawValue) ?? NSImage()
            },
            selectionMode: .selectOne, labels: MarkupTool.allCases.map(\.rawValue),
            target: self, action: #selector(toolChanged(_:)))
        for (item, tool) in zip(group.subitems, MarkupTool.allCases) { item.toolTip = tool.rawValue }
        group.label = "Tools"
        group.selectedIndex = 0
        return group
    }()
    private lazy var undo: NSToolbarItem = {
        let item = NSToolbarItem.icon(.undo, symbol: "arrow.uturn.backward", label: "Undo", toolTip: "Undo (⌘Z)",
                                      target: self, action: #selector(undoEdit))
        item.isEnabled = false
        return item
    }()
    private lazy var copy = NSToolbarItem.text(.copy, label: "Copy", toolTip: "Copy and close (Return)",
                                               prominent: true, target: self, action: #selector(copyResult))

    init(history: ScreenshotHistory, pasteboard: NSPasteboard) {
        screenshots = history
        self.pasteboard = pasteboard
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let available = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1000, height: 750)
        let root = ShortcutView(frame: NSRect(x: 0, y: 0, width: min(980, available.width * 0.85),
                                              height: min(720, available.height * 0.8)))
        root.onShortcut = { [weak self] in self?.handleShortcut($0) == true }
        view = root
        for child in [canvas, strip] {
            child.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(child)
        }
        strip.clipsToBounds = true
        NSLayoutConstraint.activate([
            canvas.topAnchor.constraint(equalTo: root.topAnchor),
            canvas.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            canvas.bottomAnchor.constraint(equalTo: strip.topAnchor),
            strip.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            strip.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            stripHeight
        ])
        strip.onSelect = { [weak self] in self?.select($0) }
        canvas.onEdit = { [weak self] edits, index in
            guard let self, let current else { return }
            let previous = canvas.edits
            do {
                try canvas.display(edits, selecting: index)
                self.edits[current] = edits
                states[current, default: []].append(previous)
            } catch { presentError(error) }
        }
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(canvas)
    }

    @discardableResult
    func select(_ item: ScreenshotHistory.Item) -> Bool {
        loadViewIfNeeded()
        if item != current {
            guard let source = CGImageSourceCreateWithURL(item.url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                NSAlert(error: GrabitError.imageProcessingFailed("couldn't open the screenshot")).runModal()
                return false
            }
            do { try canvas.load(image, edits: edits[item] ?? []) }
            catch {
                presentError(error)
                return false
            }
            current = item
            undo.isEnabled = states[item]?.isEmpty == false
            view.window?.subtitle = item.date.formatted(date: .abbreviated, time: .shortened)
        }
        refresh()
        return true
    }

    func refresh() {
        let items = screenshots.items
        stripHeight.constant = items.count > 1 ? ScreenshotStrip.height : 0
        strip.isHidden = items.count < 2
        strip.show(items, selected: current)
    }

    private func move(by offset: Int) {
        let items = screenshots.items
        // The current screenshot can drop out of the list when newer ones replace it.
        let index = current.flatMap(items.firstIndex).map { $0 + offset } ?? 0
        if items.indices.contains(index) { select(items[index]) }
    }

    private func handleShortcut(_ event: NSEvent) -> Bool {
        guard view.window?.attachedSheet == nil else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        switch (event.specialKey, modifiers) {
        case (.leftArrow, []):
            move(by: -1)
            return true
        case (.rightArrow, []):
            move(by: 1)
            return true
        default: break
        }
        switch (event.charactersIgnoringModifiers, modifiers) {
        case ("z", .command): undoEdit()
        case ("\u{1b}", []): closeEditor()
        case ("\r", []), ("\u{3}", []): copyResult()
        default: return false
        }
        return true
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, .tools, .undo, .copy]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, .tools, .undo, .flexibleSpace, .copy]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        switch id {
        case .tools: tools
        case .undo: undo
        case .copy: copy
        default: nil
        }
    }

    @objc private func toolChanged(_ sender: NSToolbarItemGroup) {
        canvas.tool = MarkupTool.allCases[sender.selectedIndex]
    }

    @objc private func undoEdit() {
        guard let current, let previous = states[current]?.last else { return }
        do {
            try canvas.display(previous, selecting: nil)
            edits[current] = previous
            states[current]?.removeLast()
        } catch { presentError(error) }
    }

    @objc private func closeEditor() { view.window?.close() }

    @objc private func copyResult() {
        guard let image = canvas.image else { return }
        do {
            try ClipboardWriter.writePNG(PNGEncoder.encode(image), to: pasteboard)
            closeEditor()
        } catch { presentError(error) }
    }
}

private final class MarkupCanvas: NSView {
    private var original: CGImage?
    private(set) var image: CGImage?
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
    private var pixels: CGSize { image.map { CGSize(width: $0.width, height: $0.height) } ?? CGSize(width: 1, height: 1) }
    private var imageFrame: CGRect {
        let inset = 2 * InterfaceStyle.canvasInset
        let scale = min((bounds.width - inset) / pixels.width, (bounds.height - inset) / pixels.height)
        let w = pixels.width * scale, h = pixels.height * scale
        return CGRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
    }

    override var acceptsFirstResponder: Bool { true }

    func load(_ image: CGImage, edits: [Markup]) throws {
        let rendered = try MarkupRenderer.render(image, edits: edits)
        original = image
        self.image = rendered
        self.edits = edits
        resetGesture()
    }

    func display(_ edits: [Markup], selecting index: Int?) throws {
        guard let original else { return }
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
            if preview != nil, backdrop == nil, let original {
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
        InterfaceStyle.canvasColor.setFill()
        bounds.fill()
        guard let image, let context = NSGraphicsContext.current?.cgContext else { return }
        context.draw(preview == nil ? image : backdrop ?? image, in: imageFrame)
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
