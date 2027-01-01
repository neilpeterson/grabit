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

    func testCutKeepsFrameOrderTimingAndLoopWithoutAddingBorder() async throws {
        var options = CaptureSettings()
        options.gif.fps = 30
        let encoder = try GIFEncoder(options: options)
        for i in 0..<6 {
            try encoder.append(frame(CGFloat(i) / 5), elapsed: Double(i) / 30)
        }
        let recording = GIFRecording(try encoder.finish(duration: 0.2))
        var timeline = GIFTimeline(count: try await recording.frameCount())
        let preview = try await recording.preview(timeline.frames[5])
        let previewColor = try XCTUnwrap(NSBitmapImageRep(cgImage: preview).colorAt(x: 8, y: 5)?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(previewColor.redComponent, 0.9)
        try timeline.cut(1...3)
        let data = try await recording.export(timeline.frames)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertEqual(CGImageSourceGetCount(source), 3)
        let properties = CGImageSourceCopyProperties(source, nil) as? [CFString: Any]
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        XCTAssertEqual(gif?[kCGImagePropertyGIFLoopCount] as? Int, 0)
        for (index, original) in [0, 4, 5].enumerated() {
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, index, nil))
            XCTAssertEqual(image.width, 18)
            XCTAssertEqual(image.height, 10)
            let color = try XCTUnwrap(NSBitmapImageRep(cgImage: image).colorAt(x: 8, y: 5)?.usingColorSpace(.sRGB))
            XCTAssertEqual(color.redComponent, CGFloat(original) / 5, accuracy: 0.08)
            let metadata = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let timing = metadata?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            XCTAssertEqual(try XCTUnwrap(timing?[kCGImagePropertyGIFUnclampedDelayTime] as? Double),
                           index == 1 ? 0.04 : 0.03, accuracy: 0.001)
        }
        let originalCount = try await recording.frameCount()
        XCTAssertEqual(originalCount, 6)
        timeline.undo()
        for range in [0...5, -1...1, 5...6] {
            XCTAssertThrowsError(try timeline.cut(range))
        }
    }

    func testRepeatedDeletesJoinRemainingFramesAndUndoRestoresSelection() throws {
        var timeline = GIFTimeline(count: 10)
        try timeline.cut(3...5)
        XCTAssertEqual(timeline.frames, [0, 1, 2, 6, 7, 8, 9])
        try timeline.cut(2...4)
        XCTAssertEqual(timeline.frames, [0, 1, 8, 9])
        XCTAssertEqual(timeline.undo(), 2...4)
        XCTAssertEqual(timeline.frames, [0, 1, 2, 6, 7, 8, 9])
        XCTAssertEqual(timeline.undo(), 3...5)
        XCTAssertFalse(timeline.canUndo)
        XCTAssertEqual(timeline.frames, Array(0..<10))
    }

    @MainActor
    func testGIFPasteboardHasDataAndFileURL() async throws {
        let coordinator = CaptureCoordinator(settings: SettingsStore(), history: ScreenshotHistory(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)) { 10 })
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        var options = CaptureSettings()
        options.sound = false
        options.confirmation = false
        options.directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let encoder = try GIFEncoder(options: options)
        try encoder.append(frame(1), elapsed: 0)
        let data = try encoder.finish(duration: 0.2)
        try await coordinator.deliverGIF(data, options: options, pasteboard: board)
        defer { try? FileManager.default.removeItem(at: options.directory) }
        let url = try XCTUnwrap(board.string(forType: .fileURL).flatMap(URL.init(string:)))
        XCTAssertEqual(url.pathExtension, "gif")
        XCTAssertEqual(try Data(contentsOf: url), data)
        XCTAssertEqual(board.data(forType: .init(UTType.gif.identifier)), data)
        let original = try XCTUnwrap(coordinator.lastGIF)
        var timeline = GIFTimeline(count: try await original.frameCount())
        try timeline.cut(0...0)
        let cut = try await original.export(timeline.frames)
        try await coordinator.deliverGIF(cut, options: options, pasteboard: board, isEdit: true)
        let editedURL = try XCTUnwrap(board.string(forType: .fileURL).flatMap(URL.init(string:)))
        XCTAssertNotEqual(editedURL, url)
        XCTAssertEqual(try Data(contentsOf: url), data)
        XCTAssertEqual(try Data(contentsOf: editedURL), cut)
        XCTAssertTrue(coordinator.lastGIF === original)
        options.output = .clipboard
        try await coordinator.deliverGIF(data, options: options, pasteboard: board)
        let temporary = try XCTUnwrap(board.string(forType: .fileURL).flatMap(URL.init(string:)))
        defer { try? FileManager.default.removeItem(at: temporary) }
        XCTAssertNotEqual(temporary.deletingLastPathComponent().path, options.directory.path)
        XCTAssertEqual(try Data(contentsOf: temporary), data)
    }
}
