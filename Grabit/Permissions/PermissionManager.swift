import AppKit
import CoreGraphics

@MainActor
enum PermissionManager {
    private static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!

    static var hasScreenRecordingAccess: Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Returns true if capture can proceed. Otherwise explains why access is
    /// needed and offers to open System Settings (FR-5, FR-6).
    static func ensureScreenRecordingAccess() -> Bool {
        if hasScreenRecordingAccess { return true }

        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Grabit needs Screen Recording access"
        alert.informativeText = """
        Grabit uses Screen Recording permission to capture your screen. \
        Turn on Grabit in System Settings → Privacy & Security → \
        Screen & System Audio Recording, then try again. You may need to quit and reopen Grabit.
        """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")

        if alert.runModal() == .alertFirstButtonReturn {
            // Adds Grabit to the list in System Settings so the user can turn it on.
            _ = CGRequestScreenCaptureAccess()
            NSWorkspace.shared.open(settingsURL)
        }
        return false
    }
}
