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

    static func show(_ output: OutputAction, isGIF: Bool = false) {
        dismiss()
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) else { return }
        let text: String = switch output {
        case .both: "Copied and saved"
        case .file: isGIF ? "GIF saved" : "Screenshot saved"
        case .clipboard: "Copied to clipboard"
        }
        let frame = NSRect(x: screen.visibleFrame.midX - 100, y: screen.visibleFrame.minY + 48,
                           width: 200, height: 44)
        let hud = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        hud.level = .floating
        hud.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hud.ignoresMouseEvents = true
        hud.backgroundColor = .clear
        hud.isOpaque = false
        hud.hidesOnDeactivate = false
        let label = NSTextField(labelWithString: text)
        label.textColor = .white
        label.alignment = .center
        label.frame = NSRect(x: 0, y: 13, width: 200, height: 18)
        hud.contentView?.wantsLayer = true
        hud.contentView?.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.8).cgColor
        hud.contentView?.layer?.cornerRadius = 12
        hud.contentView?.addSubview(label)
        panel = hud
        hud.orderFrontRegardless()
        dismissal = Task {
            do { try await Task.sleep(for: .seconds(1.4)) } catch { return }
            dismiss()
        }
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
