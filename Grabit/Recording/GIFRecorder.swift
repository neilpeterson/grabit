import CoreImage
import ScreenCaptureKit

// The encoder, firstTime and frameError are confined to the serial output
// queue. Other threads only signal through the thread-safe continuation.
final class GIFRecorder: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.neilpeterson.grabit.frames", qos: .userInitiated)
    private let context = CIContext()
    private let encoder: GIFEncoder
    private let options: CaptureSettings
    private var firstTime: CMTime?
    private var frameError: Error?
    private let stopSignal = AsyncThrowingStream<Void, Error>.makeStream()

    init(options: CaptureSettings) throws {
        self.options = options
        encoder = try GIFEncoder(options: options)
    }

    @MainActor private var stopRequested = false

    @MainActor func stop() {
        stopRequested = true
        stopSignal.continuation.finish()
    }

    @MainActor
    func record(filter: SCContentFilter, region: CGRect, started: () -> Void, stopped: () -> Void) async throws -> Data {
        guard !stopRequested else { throw CancellationError() }
        let scale = CGFloat(filter.pointPixelScale)
        let size = options.gif.frameSize(width: Int((region.width * scale).rounded()),
                                         height: Int((region.height * scale).rounded()), border: options.borderWidth)
        let config = SCStreamConfiguration()
        config.sourceRect = region
        config.width = Int(size.width)
        config.height = Int(size.height)
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(options.gif.fps))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = true
        config.capturesAudio = false
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await stream.startCapture()
        let start = ProcessInfo.processInfo.systemUptime
        started()
        let timeout = Task {
            try await Task.sleep(for: .seconds(options.gif.duration))
            stop()
        }
        var failure: Error?
        do {
            var iterator = stopSignal.stream.makeAsyncIterator()
            _ = try await iterator.next()
        } catch {
            failure = error
        }
        timeout.cancel()
        let duration = ProcessInfo.processInfo.systemUptime - start
        do {
            try await stream.stopCapture()
        } catch {
            throw failure ?? error
        }
        stopped()
        if let failure { throw failure }
        return try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                continuation.resume(with: Result {
                    if let frameError { throw frameError }
                    return try encoder.finish(duration: duration)
                })
            }
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        stopSignal.continuation.finish(throwing: error)
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, frameError == nil, sample.isValid,
              let info = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = info.first?[.status] as? Int, let status = SCFrameStatus(rawValue: raw),
              status == .complete || status == .started, let buffer = sample.imageBuffer else { return }
        do {
            try autoreleasepool {
                let frame = CIImage(cvPixelBuffer: buffer)
                guard let image = context.createCGImage(frame, from: frame.extent) else {
                    throw GrabitError.imageProcessingFailed("couldn't read a recording frame")
                }
                let time = sample.presentationTimeStamp
                guard time.isNumeric else { throw GrabitError.gifEncodingFailed }
                let origin = firstTime ?? time
                firstTime = origin
                try encoder.append(image, elapsed: (time - origin).seconds)
            }
        } catch {
            frameError = error
            stopSignal.continuation.finish(throwing: error)
        }
    }
}
