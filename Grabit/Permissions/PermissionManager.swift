import AppKit
import ScreenCaptureKit

@MainActor
enum PermissionManager {
    private static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!

    static func isScreenRecordingDenied(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == SCStreamErrorDomain && error.code == SCStreamError.Code.userDeclined.rawValue
    }

    static func openSettings() {
        guard NSWorkspace.shared.open(settingsURL) else {
            let alert = NSAlert()
            alert.messageText = "Could not open System Settings"
            alert.informativeText = "Open Privacy & Security → Screen & System Audio Recording to enable Grabit."
            alert.runModal()
            return
        }
    }
}
