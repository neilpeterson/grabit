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
        NSWorkspace.shared.open(settingsURL)
    }
}
