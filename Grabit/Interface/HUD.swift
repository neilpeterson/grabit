import AppKit

/// Rounded, translucent background shared by Grabit's floating controls.
final class HUDView: NSVisualEffectView {
    init(_ views: [NSView]) {
        super.init(frame: .zero)
        material = .popover
        state = .active
        wantsLayer = true
        layer?.cornerRadius = InterfaceStyle.hudRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        let stack = NSStackView(views: views)
        stack.spacing = InterfaceStyle.spacing
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        setFrameSize(fittingSize)
    }

    required init?(coder: NSCoder) { nil }
}

/// A button that responds to the first click while another app is active.
final class HUDButton: NSButton {
    private let onClick: () -> Void

    init(_ title: String, symbol: String? = nil, symbolColor: NSColor = .labelColor, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        self.title = title
        bezelStyle = .rounded
        if let symbol {
            image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(paletteColors: [.white, symbolColor]))
            imagePosition = .imageLeading
            imageHugsTitle = true
        }
        target = self
        action = #selector(clicked)
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    @objc private func clicked() { onClick() }
}
