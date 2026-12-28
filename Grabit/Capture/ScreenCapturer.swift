import AppKit
import ScreenCaptureKit

@MainActor
struct ScreenCapturer {
    func capture(_ mode: CaptureMode) async throws -> CGImage {
        let filter: SCContentFilter
        let config = SCStreamConfiguration()
        let size: CGSize
        if mode == .window {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            let picker = WindowPicker(windows: content.windows)
            guard !picker.windows.isEmpty else { throw GrabitError.noWindowFound }
            let selection = try await SelectionOverlay(picker: picker).select()
            guard let window = selection.window else { throw GrabitError.noWindowFound }
            filter = SCContentFilter(desktopIndependentWindow: window)
            config.ignoreShadowsSingleWindow = true
            size = filter.contentRect.size
        } else {
            let screen: NSScreen
            let region: CGRect?
            if mode == .region {
                let selection = try await SelectionOverlay().select()
                screen = selection.screen
                region = selection.region
            } else {
                let mouse = NSEvent.mouseLocation
                guard let current = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) else {
                    throw GrabitError.noDisplayFound
                }
                screen = current
                region = nil
            }
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  let display = content.displays.first(where: { $0.displayID == id }) else {
                throw GrabitError.noDisplayFound
            }
            let ownApps = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
            filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
            if let region { config.sourceRect = region }
            size = region?.size ?? filter.contentRect.size
        }
        let scale = CGFloat(filter.pointPixelScale)
        config.width = Int((size.width * scale).rounded())
        config.height = Int((size.height * scale).rounded())
        config.showsCursor = false
        config.captureResolution = .best
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }
}
