import Foundation

enum GrabitError: LocalizedError {
    case noDisplayFound
    case imageProcessingFailed(String)
    case encodingFailed
    case clipboardWriteFailed
    case fileWriteFailed(URL, Error)

    var errorDescription: String? {
        switch self {
        case .noDisplayFound:
            return "Grabit couldn't find the display to capture."
        case .imageProcessingFailed(let detail):
            return "Grabit couldn't process the capture: \(detail)"
        case .encodingFailed:
            return "Grabit couldn't encode the capture as PNG."
        case .clipboardWriteFailed:
            return "Grabit couldn't copy the capture to the clipboard."
        case .fileWriteFailed(let url, let error):
            return "Grabit couldn't save the capture to \(url.path): \(error.localizedDescription)"
        }
    }
}
