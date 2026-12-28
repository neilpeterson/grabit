import AppKit
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import Grabit

final class GIFEncoderTests: XCTestCase {
    private func frame(_ white: CGFloat) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: 16, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(gray: white, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 16, height: 8))
        return try XCTUnwrap(context.makeImage())
    }

    func testFiveSecondsIncludesIdleFramesAndLoopsWithBorder() throws {
        let encoder = try GIFEncoder(options: CaptureSettings())
        try encoder.append(frame(1), elapsed: 0)
        try encoder.append(frame(0.5), elapsed: 2)
        let data = try encoder.finish(duration: 5)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertEqual(CGImageSourceGetCount(source), 50)
        let properties = try XCTUnwrap(CGImageSourceCopyProperties(source, nil) as? [CFString: Any])
        let gif = try XCTUnwrap(properties[kCGImagePropertyGIFDictionary] as? [CFString: Any])
        XCTAssertEqual(gif[kCGImagePropertyGIFLoopCount] as? Int, 0)
        for index in 0..<50 {
            let metadata = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any])
            let timing = try XCTUnwrap(metadata[kCGImagePropertyGIFDictionary] as? [CFString: Any])
            XCTAssertEqual(try XCTUnwrap(timing[kCGImagePropertyGIFDelayTime] as? Double), 0.1, accuracy: 0.001)
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, index, nil))
            XCTAssertEqual(image.width, 18)
            XCTAssertEqual(image.height, 10)
            let rep = NSBitmapImageRep(cgImage: image)
            let edge = try XCTUnwrap(rep.colorAt(x: 0, y: 5)?.usingColorSpace(.sRGB))
            let center = try XCTUnwrap(rep.colorAt(x: 8, y: 5)?.usingColorSpace(.sRGB))
            XCTAssertLessThan(edge.redComponent, 0.05)
            XCTAssertEqual(center.redComponent, index < 20 ? 1 : 0.5, accuracy: 0.08)
        }
    }

    func testFrameCapIncludesBorderWithoutUpscaling() {
        var settings = GIFSettings()
        XCTAssertEqual(settings.frameSize(width: 2000, height: 1000, border: 2), CGSize(width: 1276, height: 638))
        XCTAssertEqual(settings.frameSize(width: 80, height: 200, border: 1), CGSize(width: 80, height: 200))
        settings.limitSize = false
        XCTAssertEqual(settings.frameSize(width: 800, height: 2400, border: 1), CGSize(width: 800, height: 2400))
    }

    func testEmptyRecordingFailsAndDurationIsCapped() throws {
        var options = CaptureSettings()
        options.gif.duration = 1
        options.gif.fps = 30
        options.border = false
        let encoder = try GIFEncoder(options: options)
        XCTAssertThrowsError(try encoder.finish(duration: 0))
        try encoder.append(frame(1), elapsed: 0)
        let data = try encoder.finish(duration: 2)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertEqual(CGImageSourceGetCount(source), 30)
        XCTAssertEqual(CGImageSourceCreateImageAtIndex(source, 0, nil)?.width, 16)
    }

    @MainActor
    func testGIFPasteboardHasDataAndFileURL() throws {
        let coordinator = CaptureCoordinator(settings: SettingsStore())
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        var options = CaptureSettings()
        options.sound = false
        options.confirmation = false
        options.directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let encoder = try GIFEncoder(options: options)
        try encoder.append(frame(1), elapsed: 0)
        let data = try encoder.finish(duration: 0.2)
        try coordinator.deliverGIF(data, options: options, pasteboard: board)
        defer { try? FileManager.default.removeItem(at: options.directory) }
        let url = try XCTUnwrap(board.string(forType: .fileURL).flatMap(URL.init(string:)))
        XCTAssertEqual(url.pathExtension, "gif")
        XCTAssertEqual(try Data(contentsOf: url), data)
        XCTAssertEqual(board.data(forType: .init(UTType.gif.identifier)), data)
        options.output = .clipboard
        try coordinator.deliverGIF(data, options: options, pasteboard: board)
        let temporary = try XCTUnwrap(board.string(forType: .fileURL).flatMap(URL.init(string:)))
        defer { try? FileManager.default.removeItem(at: temporary) }
        XCTAssertNotEqual(temporary.deletingLastPathComponent().path, options.directory.path)
        XCTAssertEqual(try Data(contentsOf: temporary), data)
    }
}
