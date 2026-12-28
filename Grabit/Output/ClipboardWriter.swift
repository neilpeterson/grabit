import AppKit
import UniformTypeIdentifiers

enum ClipboardWriter {
    static func writeGIF(_ data: Data, url: URL, to pasteboard: NSPasteboard) throws {
        let item = NSPasteboardItem()
        guard item.setData(data, forType: .init(UTType.gif.identifier)),
              item.setString(url.absoluteString, forType: .fileURL) else {
            throw GrabitError.clipboardWriteFailed
        }
        pasteboard.clearContents()
        guard pasteboard.writeObjects([item]) else { throw GrabitError.clipboardWriteFailed }
    }

    static func writePNG(_ data: Data, to pasteboard: NSPasteboard) throws {
        pasteboard.clearContents()
        guard pasteboard.setData(data, forType: .png) else {
            throw GrabitError.clipboardWriteFailed
        }
    }
}
