import Foundation
import ImageIO
import UniformTypeIdentifiers

/// ImageIO needs the final frame count up front. Spool changed frames to an
/// anonymous temporary file instead of retaining a recording's worth of pixels.
final class GIFEncoder {
    private let file: UnsafeMutablePointer<FILE>
    private let handle: FileHandle
    private let options: CaptureSettings
    private var frames: [(tick: Int, offset: UInt64, length: Int)] = []

    init(options: CaptureSettings) throws {
        guard let file = tmpfile() else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        self.file = file
        handle = FileHandle(fileDescriptor: fileno(file), closeOnDealloc: false)
        self.options = options
    }

    deinit { fclose(file) }

    func append(_ image: CGImage, elapsed: TimeInterval) throws {
        let tick = frames.isEmpty ? 0 : Int((elapsed * Double(options.gif.fps)).rounded())
        guard tick > (frames.last?.tick ?? -1), tick < options.gif.duration * options.gif.fps else { return }
        let data = try PNGEncoder.encode(image)
        let offset = try handle.offset()
        try handle.write(contentsOf: data)
        frames.append((tick, offset, data.count))
    }

    func finish(duration: TimeInterval) throws -> Data {
        guard !frames.isEmpty else { throw GrabitError.noFrames }
        let fps = Double(options.gif.fps)
        let count = max(1, Int((min(duration, Double(options.gif.duration)) * fps).rounded()))
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, count, nil)
        else { throw GrabitError.gifEncodingFailed }
        CGImageDestinationSetProperties(destination, [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
        ] as CFDictionary)

        // ScreenCaptureKit sends no new pixels for idle intervals.
        var next = 0
        var current: CGImage?
        for tick in 0..<count {
            try autoreleasepool {
                if next < frames.count, frames[next].tick == tick {
                    let frame = frames[next]
                    try handle.seek(toOffset: frame.offset)
                    guard let bytes = try handle.read(upToCount: frame.length),
                          let source = CGImageSourceCreateWithData(bytes as CFData, nil),
                          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                        throw GrabitError.gifEncodingFailed
                    }
                    current = try BorderRenderer.render(image, width: options.borderWidth, color: options.color.cgColor)
                    next += 1
                }
                guard let current else { throw GrabitError.noFrames }
                // Distribute fractional centiseconds instead of drifting at rates like 30 fps.
                let delay = ((Double(tick + 1) * 100 / fps).rounded() - (Double(tick) * 100 / fps).rounded()) / 100
                CGImageDestinationAddImage(destination, current, [
                    kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]
                ] as CFDictionary)
            }
        }
        guard CGImageDestinationFinalize(destination) else { throw GrabitError.gifEncodingFailed }
        return data as Data
    }
}
