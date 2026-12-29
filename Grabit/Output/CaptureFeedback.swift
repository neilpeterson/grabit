import AppKit

@MainActor
enum CaptureFeedback {
    private static var panel: NSPanel?
    private static var dismissal: Task<Void, Never>?

    static func dismiss() {
        dismissal?.cancel()
        dismissal = nil
        panel?.orderOut(nil)
        panel = nil
    }

    static func showGIF(_ output: OutputAction, edit: (() -> Void)?) {
        show(output, isGIF: true, open: edit.map { action in { _ in action() } })
    }

    static func show(_ output: OutputAction, isGIF: Bool = false, open: ((ScreenshotMode) -> Void)? = nil) {
        dismiss()
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) else { return }
        let text: String = switch output {
        case .both: "Copied and saved"
        case .file: isGIF ? "GIF saved" : "Screenshot saved"
        case .clipboard: "Copied to clipboard"
        }
        let modes: [ScreenshotMode] = isGIF ? [.edit] : ScreenshotMode.allCases
        let width: CGFloat = open == nil ? 200 : 180 + CGFloat(modes.count) * 72
        let frame = NSRect(x: screen.visibleFrame.midX - width / 2, y: screen.visibleFrame.minY + 48,
                           width: width, height: 44)
        let hud = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        hud.level = .floating
        hud.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hud.ignoresMouseEvents = open == nil
        hud.backgroundColor = .clear
        hud.isOpaque = false
        hud.hidesOnDeactivate = false
        let label = NSTextField(labelWithString: text)
        label.textColor = .labelColor
        label.alignment = .center
        label.frame = NSRect(x: 0, y: 13, width: open == nil ? 200 : 180, height: 18)
        let background = NSVisualEffectView(frame: NSRect(origin: .zero, size: frame.size))
        background.material = .popover
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 12
        background.layer?.masksToBounds = true
        hud.contentView = background
        background.addSubview(label)
        if let open {
            for (index, mode) in modes.enumerated() {
                let button = FeedbackButton(title: mode.title, target: nil, action: nil)
                button.onClick = { open(mode) }
                button.target = button
                button.action = #selector(FeedbackButton.clicked)
                button.bezelStyle = .rounded
                button.frame = NSRect(x: 174 + index * 72, y: 6, width: 72, height: 32)
                hud.contentView?.addSubview(button)
            }
        }
        panel = hud
        hud.orderFrontRegardless()
        dismissal = Task {
            do { try await Task.sleep(for: .seconds(open == nil ? 1.4 : 4)) } catch { return }
            dismiss()
        }
    }

    private final class FeedbackButton: NSButton {
        var onClick: (() -> Void)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        @objc func clicked() { onClick?() }
    }

    private static let sound: NSSound? = {
        let path = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif"
        return NSSound(contentsOfFile: path, byReference: true) ?? NSSound(named: "Tink")
    }()

    /// Confirmation sound after a capture (FR-25).
    static func playSound() {
        sound?.stop()
        if sound?.play() != true { NSSound.beep() }
    }
}
