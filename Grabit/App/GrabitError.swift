import Foundation

enum GrabitError: LocalizedError {
    case noDisplayFound
    case noWindowFound
    case imageProcessingFailed(String)
    case encodingFailed
    case gifEncodingFailed
    case noFrames
    case invalidFilename
    case clipboardWriteFailed
    case fileWriteFailed(URL, Error)
    case partialOutput(String, Error)

    var errorDescription: String? {
        switch self {
        case .noDisplayFound:
            return "Grabit couldn't find the display to capture."
        case .noWindowFound:
            return "No windows are available to capture. Open a window and try again."
        case .imageProcessingFailed(let detail):
            return "Grabit couldn't process the capture: \(detail)"
        case .encodingFailed:
            return "Grabit couldn't encode the capture as PNG."
        case .gifEncodingFailed:
            return "Grabit couldn't encode the GIF. Try a smaller region or a shorter recording."
        case .noFrames:
            return "Recording ended before a frame arrived. Try recording for longer."
        case .invalidFilename:
            return "Choose a filename in Settings → Output with up to 180 bytes, no leading dot, slash, colon or control characters."
        case .clipboardWriteFailed:
            return "Grabit couldn't copy the capture to the clipboard."
        case .fileWriteFailed(let url, let error):
            return "Grabit couldn't save the capture to \(url.path): \(error.localizedDescription)"
        case .partialOutput(let success, let error):
            return "\(success) \(error.localizedDescription)"
        }
    }
}
