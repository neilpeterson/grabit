import AppKit

/// Runs the capture pipeline: trigger → capture → border → output.
@MainActor
final class CaptureCoordinator {
    private let capturer = ScreenCapturer()
    private let fileWriter = FileWriter()
    private var isCapturing = false

    // Fixed until Settings exist (M3).
    private let borderWidth = 1
    private let borderColor = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)

    func captureFullScreen() {
        guard !isCapturing, PermissionManager.ensureScreenRecordingAccess() else { return }
        isCapturing = true

        Task {
            defer { isCapturing = false }
            do {
                // Let the menu finish closing so it isn't in the shot.
                try await Task.sleep(for: .milliseconds(150))
                let image = try await capturer.captureDisplayUnderMouse()
                try deliver(image)
            } catch is CancellationError {
                return
            } catch {
                showError(error)
            }
        }
    }

    private func deliver(_ image: CGImage) throws {
        let bordered = try BorderRenderer.render(image, width: borderWidth, color: borderColor)
        let png = try PNGEncoder.encode(bordered)

        try ClipboardWriter.writePNG(png)
        _ = try fileWriter.writePNG(png)
        CaptureFeedback.playSound()
    }

    private func showError(_ error: Error) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Capture failed"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
