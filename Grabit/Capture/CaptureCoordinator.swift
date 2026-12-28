import AppKit

enum CaptureMode: String, CaseIterable {
    case region = "Capture Region"
    case window = "Capture Window"
    case fullScreen = "Capture Full Screen"
    case gif = "Record GIF"
}

@MainActor
final class CaptureCoordinator {
    private let capturer = ScreenCapturer()
    private let settings: SettingsStore
    private var captureTask: Task<Void, Never>?
    var countdownChanged: ((Int?) -> Void)?
    var accessNeeded: ((Bool) -> Void)?

    enum RecordingState { case idle, recording, encoding }
    var recordingChanged: ((RecordingState) -> Void)?
    private var recorder: GIFRecorder?
    private weak var hotkeys: HotkeyManager?

    init(settings: SettingsStore, hotkeys: HotkeyManager? = nil) {
        self.settings = settings
        self.hotkeys = hotkeys
    }

    func cancelDelay() {
        captureTask?.cancel()
    }

    func capture(_ mode: CaptureMode, delay override: Int? = nil) {
        if mode == .gif, let recorder {
            recorder.stop()
            return
        }
        guard captureTask == nil else { return }
        let delay = override ?? settings.value.delay
        CaptureFeedback.dismiss()
        captureTask = Task {
            defer { captureTask = nil }
            do {
                if delay > 0 {
                    try await DelayTimer.wait(seconds: delay) { self.countdownChanged?($0) }
                }
                if mode == .gif {
                    try await recordGIF()
                    return
                }
                if mode == .fullScreen {
                    // Let the menu and countdown disappear before taking the shot.
                    try await Task.sleep(for: .milliseconds(150))
                }
                let image = try await capturer.capture(mode)
                accessNeeded?(false)
                try deliver(image)
            } catch is CancellationError {
                return
            } catch where PermissionManager.isScreenRecordingDenied(error) {
                // ScreenCaptureKit can return userDeclined while macOS is still asking.
                accessNeeded?(true)
            } catch {
                showError(error)
            }
        }
    }

    private func recordGIF() async throws {
        let selection = try await SelectionOverlay().select()
        guard let region = selection.region else { throw CancellationError() }
        let options = settings.value
        let session = try GIFRecorder(options: options)
        recorder = session
        let hud = RecordingHUD(screen: selection.screen, region: region) { session.stop() }
        defer {
            hud.dismiss()
            hotkeys?.releaseEscape()
            recorder = nil
            recordingChanged?(.idle)
        }
        let filter = try await capturer.displayFilter(for: selection.screen, excluding: hud.windowID)
        try hotkeys?.registerEscape()
        let gif = try await session.record(filter: filter, region: region) {
            accessNeeded?(false)
            recordingChanged?(.recording)
        } stopped: {
            hud.dismiss()
            hotkeys?.releaseEscape()
            recordingChanged?(.encoding)
        }
        try deliverGIF(gif, options: options)
    }

    func deliverGIF(_ data: Data, options: CaptureSettings, pasteboard: NSPasteboard = .general) throws {
        let clipboardOnly = options.output == .clipboard
        let directory = clipboardOnly ? FileManager.default.temporaryDirectory : options.directory
        let pattern = clipboardOnly ? "Grabit-\(UUID().uuidString)" : options.pattern
        let writer = FileWriter(directory: directory, formatter: FilenameFormatter(pattern: pattern))
        let url = try writer.write(data, fileExtension: "gif")
        if options.output != .file {
            do {
                try ClipboardWriter.writeGIF(data, url: url, to: pasteboard)
            } catch {
                throw GrabitError.partialOutput("The GIF is available at \(url.path).", error)
            }
        }
        if options.sound { CaptureFeedback.playSound() }
        if options.confirmation { CaptureFeedback.show(options.output, isGIF: true) }
    }

    func deliver(_ image: CGImage, pasteboard: NSPasteboard = .general) throws {
        let options = settings.value
        let bordered = try BorderRenderer.render(image, width: options.borderWidth,
                                                 color: options.color.cgColor)
        let png = try PNGEncoder.encode(bordered)

        if options.output != .file { try ClipboardWriter.writePNG(png, to: pasteboard) }
        if options.output != .clipboard {
            let writer = FileWriter(directory: options.directory, formatter: FilenameFormatter(pattern: options.pattern))
            do {
                _ = try writer.writePNG(png)
            } catch where options.output == .both {
                throw GrabitError.partialOutput("The screenshot is on the clipboard.", error)
            }
        }
        if options.sound { CaptureFeedback.playSound() }
        if options.confirmation { CaptureFeedback.show(options.output) }
    }

    private func showError(_ error: Error) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        if case GrabitError.partialOutput = error {
            alert.messageText = "Capture partially completed"
        } else {
            alert.messageText = "Capture failed"
        }
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}

@MainActor
enum DelayTimer {
    static func wait(seconds: Int, update: (Int?) -> Void) async throws {
        defer { update(nil) }
        let start = ContinuousClock.now
        for elapsed in 0..<seconds {
            update(seconds - elapsed)
            try await Task.sleep(until: start + .seconds(elapsed + 1), clock: .continuous)
        }
        try Task.checkCancellation()
    }
}
