import AppKit
import ScreenCaptureKit

extension SelectionOverlay.Selection {
    @MainActor
    func hudRegion() throws -> CGRect {
        if let region { return region }
        guard let window else { return CGRect(origin: .zero, size: screen.frame.size) }
        guard let primary = NSScreen.screens.first else { throw GrabitError.noDisplayFound }
        let display = SelectionGeometry.flip(screen.frame, height: primary.frame.height)
        return window.frame.offsetBy(dx: -display.minX, dy: -display.minY)
    }
}

@MainActor
struct ScreenCapturer {
    func select(_ mode: CaptureMode) async throws -> SelectionOverlay.Selection {
        switch mode {
        case .region, .gif:
            let selection = try await SelectionOverlay().select()
            guard selection.region != nil else { throw CancellationError() }
            return selection
        case .window, .gifWindow:
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            let picker = WindowPicker(windows: content.windows)
            guard !picker.windows.isEmpty else { throw GrabitError.noWindowFound }
            let selection = try await SelectionOverlay(picker: picker).select()
            guard selection.window != nil else { throw GrabitError.noWindowFound }
            return selection
        case .fullScreen, .gifFullScreen:
            let mouse = NSEvent.mouseLocation
            guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) else {
                throw GrabitError.noDisplayFound
            }
            return .init(screen: screen, region: nil, window: nil)
        }
    }

    func filter(for selection: SelectionOverlay.Selection, excluding panelIDs: [CGWindowID] = []) async throws -> SCContentFilter {
        if let window = selection.window { return SCContentFilter(desktopIndependentWindow: window) }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let id = selection.screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let display = content.displays.first(where: { $0.displayID == id }) else {
            throw GrabitError.noDisplayFound
        }
        let ownApps = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        if ownApps.isEmpty, !panelIDs.isEmpty {
            let panels = content.windows.filter { panelIDs.contains($0.windowID) }
            guard panels.count == panelIDs.count else {
                throw GrabitError.imageProcessingFailed("couldn't exclude the recording controls")
            }
            return SCContentFilter(display: display, excludingWindows: panels)
        }
        return SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
    }

    static func configuration(contentSize: CGSize, scale: CGFloat, region: CGRect?, isWindow: Bool) -> SCStreamConfiguration {
        let config = SCStreamConfiguration()
        if isWindow {
            config.ignoreShadowsSingleWindow = true
            config.shouldBeOpaque = false
        }
        if let region { config.sourceRect = region }
        let size = region?.size ?? contentSize
        config.width = Int((size.width * scale).rounded())
        config.height = Int((size.height * scale).rounded())
        config.showsCursor = false
        config.captureResolution = .best
        return config
    }

    func configuration(for selection: SelectionOverlay.Selection, filter: SCContentFilter) -> SCStreamConfiguration {
        Self.configuration(contentSize: filter.contentRect.size, scale: CGFloat(filter.pointPixelScale),
                           region: selection.region, isWindow: selection.window != nil)
    }

    func capture(_ selection: SelectionOverlay.Selection) async throws -> CGImage {
        let filter = try await filter(for: selection)
        let config = configuration(for: selection, filter: filter)
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }
}
