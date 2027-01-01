import AppKit
import ImageIO

/// Thumbnails of previous screenshots, oldest to newest, along the bottom of the editor.
final class ScreenshotStrip: NSView {
    static let height: CGFloat = 72
    private let stack = NSStackView()
    private let scroll = NSScrollView()
    private var buttons: [ScreenshotHistory.Item: ThumbnailButton] = [:]
    var onSelect: ((ScreenshotHistory.Item) -> Void)?

    init() {
        super.init(frame: .zero)
        setAccessibilityLabel("Previous screenshots")
        setAccessibilityRole(.group)
        stack.spacing = InterfaceStyle.spacing
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        let document = NSView()
        scroll.documentView = document
        let separator = NSBox()
        separator.boxType = .separator
        document.addSubview(stack)
        for view in [scroll, separator, stack, document] { view.translatesAutoresizingMaskIntoConstraints = false }
        addSubview(scroll)
        addSubview(separator)
        NSLayoutConstraint.activate([
            separator.topAnchor.constraint(equalTo: topAnchor),
            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: separator.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            document.bottomAnchor.constraint(equalTo: scroll.contentView.bottomAnchor),
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.widthAnchor.constraint(greaterThanOrEqualTo: scroll.contentView.widthAnchor),
            stack.centerXAnchor.constraint(equalTo: document.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: document.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: document.leadingAnchor, constant: InterfaceStyle.spacing)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func show(_ items: [ScreenshotHistory.Item], selected: ScreenshotHistory.Item?) {
        for (item, button) in buttons where !items.contains(item) {
            button.removeFromSuperview()
            buttons[item] = nil
        }
        for (index, item) in items.enumerated() {
            let button = buttons[item] ?? ThumbnailButton(item) { [weak self] in self?.onSelect?(item) }
            buttons[item] = button
            if button.superview == nil { stack.insertArrangedSubview(button, at: min(index, stack.arrangedSubviews.count)) }
            button.isCurrent = item == selected
        }
        layoutSubtreeIfNeeded()
        revealCurrent()
    }

    override func setFrameSize(_ size: NSSize) {
        let resized = size.width != frame.width
        super.setFrameSize(size)
        guard resized else { return }
        // Thumbnails are positioned in the layout pass that follows.
        DispatchQueue.main.async { [weak self] in self?.revealCurrent() }
    }

    private func revealCurrent() {
        guard let button = buttons.values.first(where: \.isCurrent) else { return }
        button.scrollToVisible(button.bounds.insetBy(dx: -InterfaceStyle.spacing, dy: 0))
    }
}

final class ThumbnailButton: NSButton {
    private let onClick: () -> Void
    var isCurrent = false {
        didSet {
            needsDisplay = true
            setAccessibilityValue(isCurrent ? "Current" : nil)
        }
    }

    init(_ item: ScreenshotHistory.Item, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        title = ""
        isBordered = false
        imagePosition = .imageOnly
        imageScaling = .scaleProportionallyDown
        // Keep keyboard focus on the canvas so the arrow keys keep working after a click.
        refusesFirstResponder = true
        wantsLayer = true
        layer?.cornerRadius = InterfaceStyle.smallRadius
        layer?.masksToBounds = true
        let date = item.date.formatted(date: .abbreviated, time: .shortened)
        toolTip = date
        setAccessibilityLabel("Screenshot, \(date)")
        widthAnchor.constraint(equalToConstant: 76).isActive = true
        heightAnchor.constraint(equalToConstant: 48).isActive = true
        target = self
        action = #selector(clicked)
        Task { [weak self] in
            let image = await Task.detached(priority: .userInitiated) { Self.thumbnail(item.url) }.value
            self?.image = image.map { NSImage(cgImage: $0, size: CGSize(width: $0.width / 2, height: $0.height / 2)) }
                ?? NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Couldn't load")
        }
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        InterfaceStyle.canvasColor.setFill()
        bounds.fill()
        super.draw(dirtyRect)
        let width: CGFloat = isCurrent ? 3 : 1
        let radius = InterfaceStyle.smallRadius - width / 2
        let border = NSBezierPath(roundedRect: bounds.insetBy(dx: width / 2, dy: width / 2), xRadius: radius, yRadius: radius)
        border.lineWidth = width
        (isCurrent ? NSColor.controlAccentColor : .separatorColor).setStroke()
        border.stroke()
    }

    @objc private func clicked() { onClick() }

    private nonisolated static func thumbnail(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 152
        ] as CFDictionary)
    }
}
