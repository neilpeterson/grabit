import AppKit

enum ClipboardWriter {
    /// Puts PNG data on the general pasteboard (FR-21).
    static func writePNG(_ data: Data) throws {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setData(data, forType: .png) else {
            throw GrabitError.clipboardWriteFailed
        }
    }
}
