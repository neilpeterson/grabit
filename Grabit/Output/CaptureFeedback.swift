import AppKit
import ImageIO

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

    static func showGIF(_ output: OutputAction, preview: Data? = nil, edit: (() -> Void)?) {
        show(output, isGIF: true, preview: preview, edit: edit)
    }

    static func show(_ output: OutputAction, isGIF: Bool = false, preview: Data? = nil,
                     edit: (() -> Void)? = nil) {
        dismiss()
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) else { return }
        let text: String = switch output {
        case .both: "Copied and saved"
        case .file: isGIF ? "GIF saved" : "Screenshot saved"
        case .clipboard: "Copied to clipboard"
        }
        var views: [NSView] = [NSTextField(labelWithString: text)]
        if let thumbnail = preview.flatMap(thumbnail) { views.insert(thumbnail, at: 0) }
        if let edit {
            let separator = NSBox()
            separator.boxType = .separator
            separator.heightAnchor.constraint(equalToConstant: 16).isActive = true
            separator.widthAnchor.constraint(equalToConstant: 1).isActive = true
            views.append(separator)
            views.append(HUDButton("Edit") { edit() })
        }
        let content = HUDView(views)
        let size = content.frame.size
        let frame = NSRect(x: (screen.visibleFrame.midX - size.width / 2).rounded(), y: screen.visibleFrame.minY + 48,
                           width: size.width, height: size.height)
        let hud = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        hud.level = .floating
        hud.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hud.ignoresMouseEvents = edit == nil
        hud.backgroundColor = .clear
        hud.isOpaque = false
        hud.hidesOnDeactivate = false
        hud.contentView = content
        panel = hud
        hud.orderFrontRegardless()
        dismissal = Task {
            do { try await Task.sleep(for: .seconds(edit == nil ? 1.4 : 4)) } catch { return }
            dismiss()
        }
    }

    private static func thumbnail(_ data: Data) -> NSView? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 160
              ] as CFDictionary) else { return nil }
        // Keep very wide or tall captures from stretching the confirmation.
        let scale = min(28 / CGFloat(image.height), 56 / CGFloat(image.width))
        let size = CGSize(width: max(8, CGFloat(image.width) * scale), height: max(8, CGFloat(image.height) * scale))
        let view = NSImageView(image: NSImage(cgImage: image, size: size))
        view.imageScaling = .scaleProportionallyUpOrDown
        view.setAccessibilityElement(false)
        view.wantsLayer = true
        view.layer?.cornerRadius = 3
        view.layer?.masksToBounds = true
        view.widthAnchor.constraint(equalToConstant: size.width).isActive = true
        view.heightAnchor.constraint(equalToConstant: size.height).isActive = true
        return view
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
