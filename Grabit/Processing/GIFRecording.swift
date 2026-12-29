import Foundation
import ImageIO
import UniformTypeIdentifiers

struct GIFTimeline {
    private(set) var frames: [Int]
    private var history: [(range: ClosedRange<Int>, removed: [Int])] = []
    var canUndo: Bool { !history.isEmpty }

    init(count: Int) {
        frames = Array(0..<count)
    }

    mutating func cut(_ range: ClosedRange<Int>) throws {
        guard range.lowerBound >= 0, range.upperBound < frames.count, range.count < frames.count else {
            throw GrabitError.imageProcessingFailed("select frames to cut and leave at least one frame")
        }
        history.append((range, Array(frames[range])))
        frames.removeSubrange(range)
    }

    @discardableResult
    mutating func undo() -> ClosedRange<Int>? {
        guard let edit = history.popLast() else { return nil }
        frames.insert(contentsOf: edit.removed, at: edit.range.lowerBound)
        return edit.range
    }
}

/// Serialize ImageIO access off the main actor, including scrub previews.
actor GIFRecording {
    private let data: Data
    private lazy var source = CGImageSourceCreateWithData(data as CFData, [
        kCGImageSourceShouldCache: false
    ] as CFDictionary)

    init(_ data: Data) {
        self.data = data
    }

    func frameCount() throws -> Int {
        guard let source, CGImageSourceGetCount(source) > 0 else { throw GrabitError.noFrames }
        return CGImageSourceGetCount(source)
    }

    func preview(_ index: Int) throws -> CGImage {
        try Task.checkCancellation()
        guard let source, let image = CGImageSourceCreateThumbnailAtIndex(source, index, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600,
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary) else {
            throw GrabitError.imageProcessingFailed("couldn't preview GIF frame \(index + 1)")
        }
        return image
    }

    func export(_ frames: [Int]) throws -> Data {
        guard let source, !frames.isEmpty else { throw GrabitError.noFrames }
        let result = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            result, UTType.gif.identifier as CFString, frames.count, nil
        ) else { throw GrabitError.gifEncodingFailed }
        let properties = CGImageSourceCopyProperties(source, nil) as? [CFString: Any]
        if let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any],
           let loop = gif[kCGImagePropertyGIFLoopCount] {
            CGImageDestinationSetProperties(destination, [
                kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: loop]
            ] as CFDictionary)
        }
        for index in frames {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let image = CGImageSourceCreateImageAtIndex(source, index, nil),
                      let metadata = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
                      let gif = metadata[kCGImagePropertyGIFDictionary] as? [CFString: Any],
                      let delay = gif[kCGImagePropertyGIFUnclampedDelayTime] ?? gif[kCGImagePropertyGIFDelayTime]
                else { throw GrabitError.gifEncodingFailed }
                CGImageDestinationAddImage(destination, image, [
                    kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]
                ] as CFDictionary)
            }
        }
        guard CGImageDestinationFinalize(destination) else { throw GrabitError.gifEncodingFailed }
        return result as Data
    }
}
