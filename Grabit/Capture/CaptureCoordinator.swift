import AppKit

enum CaptureMode: String, CaseIterable {
    case region = "Capture Region"
    case window = "Capture Window"
    case fullScreen = "Capture Full Screen"
    case gif = "Record GIF"
    case gifWindow = "Window"
    case gifFullScreen = "Full Screen"

    var menuTitle: String { self == .gif ? "Region" : rawValue }

    var isGIF: Bool {
        switch self {
        case .gif, .gifWindow, .gifFullScreen: true
        case .region, .window, .fullScreen: false
        }
    }
}

@MainActor
final class CaptureCoordinator {
    private let capturer = ScreenCapturer()
    private let settings: SettingsStore
    private var captureTask: Task<Void, Never>?
    var countdownChanged: ((Int?) -> Void)?
    var accessNeeded: ((Bool) -> Void)?
    let history: ScreenshotHistory
    var openLastScreenshot: (() -> Void)?
    private(set) var lastGIF: GIFRecording?
    var openLastGIF: (() -> Void)?

    enum RecordingState { case idle, recording, encoding }
    var recordingChanged: ((RecordingState) -> Void)?
    private var recorder: GIFRecorder?
    private weak var hotkeys: HotkeyManager?

    init(settings: SettingsStore, history: ScreenshotHistory, hotkeys: HotkeyManager? = nil) {
        self.history = history
        self.settings = settings
        self.hotkeys = hotkeys
    }

    func cancelDelay() {
        captureTask?.cancel()
    }

    func capture(_ mode: CaptureMode, delay override: Int? = nil) {
        if mode.isGIF, let recorder {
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
                if mode == .fullScreen || mode == .gifFullScreen {
                    // Let the menu and countdown disappear before capturing.
                    try await Task.sleep(for: .milliseconds(150))
                }
                let selection = try await capturer.select(mode)
                if mode.isGIF {
                    try await recordGIF(selection)
                    return
                }
                let image = try await capturer.capture(selection)
                accessNeeded?(false)
                try deliver(image, isWindow: mode == .window)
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

    private func recordGIF(_ selection: SelectionOverlay.Selection) async throws {
        let region = try selection.hudRegion()
        let options = settings.value
        let session = try GIFRecorder(options: options)
        recorder = session
        let hud = RecordingHUD(screen: selection.screen, region: region,
                               trackedWindowID: selection.window?.windowID) { session.stop() }
        defer {
            hud.dismiss()
            hotkeys?.releaseEscape()
            recorder = nil
            recordingChanged?(.idle)
        }
        let filter = try await capturer.filter(for: selection, excluding: hud.windowIDs)
        let config = capturer.configuration(for: selection, filter: filter)
        try hotkeys?.registerEscape()
        let gif = try await session.record(filter: filter, configuration: config) {
            accessNeeded?(false)
            recordingChanged?(.recording)
            hud.show()
        } stopped: {
            hud.dismiss()
            hotkeys?.releaseEscape()
            recordingChanged?(.encoding)
        }
        try await deliverGIF(gif, options: options)
    }

    func deliverGIF(_ data: Data, options: CaptureSettings, pasteboard: NSPasteboard = .general,
                    isEdit: Bool = false) async throws {
        let clipboardOnly = options.output == .clipboard
        let directory = clipboardOnly ? FileManager.default.temporaryDirectory : options.directory
        let pattern = clipboardOnly ? "Grabit-\(UUID().uuidString)" : options.pattern
        let writer = FileWriter(directory: directory, formatter: FilenameFormatter(pattern: pattern))
        let url = try await Task.detached(priority: .userInitiated) {
            try writer.write(data, fileExtension: "gif")
        }.value
        if !isEdit { lastGIF = GIFRecording(data) }
        if options.output != .file {
            do {
                try ClipboardWriter.writeGIF(data, url: url, to: pasteboard)
            } catch {
                throw GrabitError.partialOutput("The GIF is available at \(url.path).", error)
            }
        }
        if options.sound { CaptureFeedback.playSound() }
        if options.confirmation {
            CaptureFeedback.showGIF(options.output, preview: data, edit: isEdit ? nil : openLastGIF)
        }
    }

    func deliver(_ image: CGImage, isWindow: Bool = false, pasteboard: NSPasteboard = .general) throws {
        let options = settings.value
        let bordered = try BorderRenderer.render(image, width: options.borderWidth,
                                                 color: options.color.cgColor, isWindow: isWindow)
        let png = try PNGEncoder.encode(bordered)
        // Keep it first so the capture can still be recovered if an output fails.
        let historyResult = Result { try history.add(png) }

        if options.output != .file { try ClipboardWriter.writePNG(png, to: pasteboard) }
        if options.output != .clipboard {
            let writer = FileWriter(directory: options.directory, formatter: FilenameFormatter(pattern: options.pattern))
            do {
                _ = try writer.writePNG(png)
            } catch where options.output == .both {
                throw GrabitError.partialOutput("The screenshot is on the clipboard.", error)
            }
        }
        do { try historyResult.get() } catch {
            throw GrabitError.partialOutput("The screenshot was delivered, but previous screenshots couldn't be updated.", error)
        }
        if options.sound { CaptureFeedback.playSound() }
        if options.confirmation {
            CaptureFeedback.show(options.output, preview: png, edit: openLastScreenshot)
        }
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
