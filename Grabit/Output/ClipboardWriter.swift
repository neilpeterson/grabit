import AppKit

enum ClipboardWriter {
    static func writePNG(_ data: Data, to pasteboard: NSPasteboard) throws {
        pasteboard.clearContents()
        guard pasteboard.setData(data, forType: .png) else {
            throw GrabitError.clipboardWriteFailed
        }
    }
}
