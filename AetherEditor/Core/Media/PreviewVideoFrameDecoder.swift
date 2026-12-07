import AVFoundation
import CoreImage
import CoreVideo
import Foundation
import UIKit

actor PreviewVideoFrameDecoder {
    private final class ReaderSession {
        let reader: AVAssetReader
        let output: AVAssetReaderTrackOutput
        let preferredTransform: CGAffineTransform
        var nextFrame: Int

        init(reader: AVAssetReader, output: AVAssetReaderTrackOutput, preferredTransform: CGAffineTransform, nextFrame: Int) {
            self.reader = reader
            self.output = output
            self.preferredTransform = preferredTransform
            self.nextFrame = nextFrame
        }
    }

    private final class DecodedFrameBox: NSObject {
        let pixelBuffer: CVPixelBuffer
        let preferredTransform: CGAffineTransform

        init(pixelBuffer: CVPixelBuffer, preferredTransform: CGAffineTransform) {
            self.pixelBuffer = pixelBuffer
            self.preferredTransform = preferredTransform
        }
    }

    private var sessions: [String: ReaderSession] = [:]
    private var accessOrder: [String] = []
    private var transformedGenerators: [String: AVAssetImageGenerator] = [:]
    private var transformedGeneratorAccessOrder: [String] = []
    private let transformedImageCache: NSCache<NSString, UIImage>
    private let maximumSequentialFrameGap = 75
    private let maximumSessionCount: Int
    private let maximumDecodedFrameCount: Int
    private let maximumDecodedFrameBytes: Int
    private var decodedFrames: [String: DecodedFrameBox] = [:]
    private var decodedFrameCosts: [String: Int] = [:]
    private var decodedFrameAccessOrder: [String] = []
    private var decodedFrameCostBytes = 0
    private(set) var decodedFrameCacheHitCount = 0
    private let context = CIContext(options: [.cacheIntermediates: false])

    init() {
        let lowMemoryDevice = ProcessInfo.processInfo.physicalMemory <= 4 * 1_024 * 1_024 * 1_024
        maximumSessionCount = lowMemoryDevice ? 3 : 4
        maximumDecodedFrameCount = lowMemoryDevice ? 24 : 48
        maximumDecodedFrameBytes = lowMemoryDevice ? 64 * 1_024 * 1_024 : 128 * 1_024 * 1_024
        let imageCache = NSCache<NSString, UIImage>()
        imageCache.countLimit = lowMemoryDevice ? 12 : 24
        imageCache.totalCostLimit = lowMemoryDevice ? 24 * 1_024 * 1_024 : 48 * 1_024 * 1_024
        transformedImageCache = imageCache
    }

    func image(at url: URL, frame: Int, frameRate: Int, maximumSize: CGSize) async -> UIImage? {
        guard frame >= 0, frameRate > 0,
              maximumSize.width.isFinite, maximumSize.height.isFinite,
              maximumSize.width > 0, maximumSize.height > 0 else { return nil }

        let width = max(Int(maximumSize.width.rounded(.up)), 1)
        let height = max(Int(maximumSize.height.rounded(.up)), 1)
        let key = "\(url.standardizedFileURL.path)#\(frameRate)#\(width)x\(height)"
        let cachedFrameKey = "\(key)#frame-\(frame)" as NSString
        if let cachedImage = transformedImageCache.object(forKey: cachedFrameKey) {
            return cachedImage
        }
        if let cached = cachedDecodedFrame(forKey: cachedFrameKey as String) {
            decodedFrameCacheHitCount += 1
            return image(from: cached, maximumSize: maximumSize)
        }

        if let generator = transformedGenerators[key] {
            generator.maximumSize = maximumSize
            guard !Task.isCancelled, let generated = try? await generator.image(at: CMTime(value: Int64(frame), timescale: Int32(frameRate))) else {
                return nil
            }
            touchTransformedGenerator(key)
            let image = UIImage(cgImage: generated.image)
            transformedImageCache.setObject(image, forKey: cachedFrameKey, cost: Self.imageCost(image))
            return image
        }

        var session = sessions[key]
        if let current = session, current.reader.status == .reading,
           frame >= current.nextFrame,
           frame - current.nextFrame <= maximumSequentialFrameGap {
            touch(key)
        } else {
            session?.reader.cancelReading()
            sessions.removeValue(forKey: key)
            accessOrder.removeAll { $0 == key }
            session = try? await makeSession(url: url, frame: frame, frameRate: frameRate, maximumSize: maximumSize)
            if let session {
                if sessions.count >= maximumSessionCount, let oldest = accessOrder.first {
                    sessions.removeValue(forKey: oldest)?.reader.cancelReading()
                    accessOrder.removeFirst()
                }
                sessions[key] = session
                touch(key)
            }
        }
        guard let session else { return nil }
        if session.preferredTransform != .identity {
            session.reader.cancelReading()
            sessions.removeValue(forKey: key)
            accessOrder.removeAll { $0 == key }
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = maximumSize
            if transformedGenerators.count >= maximumSessionCount,
               let oldestKey = transformedGeneratorAccessOrder.first {
                transformedGenerators.removeValue(forKey: oldestKey)?.cancelAllCGImageGeneration()
                transformedGeneratorAccessOrder.removeFirst()
            }
            transformedGenerators[key] = generator
            touchTransformedGenerator(key)
            let presentationTime = CMTime(value: Int64(frame), timescale: Int32(frameRate))
            guard !Task.isCancelled,
                  let generated = try? await withTaskCancellationHandler(
                    operation: { try await generator.image(at: presentationTime) },
                    onCancel: { generator.cancelAllCGImageGeneration() }
                  ) else {
                return nil
            }
            let image = UIImage(cgImage: generated.image)
            transformedImageCache.setObject(image, forKey: cachedFrameKey, cost: Self.imageCost(image))
            return image
        }

        var sampleResult: CMSampleBuffer?
        var decodedFrame = session.nextFrame
        while decodedFrame <= frame {
            // A superseded preview request should stop consuming samples but keep a
            // healthy reader alive for the next nearby frame request.
            guard !Task.isCancelled else { return nil }
            guard session.reader.status == .reading,
                  let sample = session.output.copyNextSampleBuffer() else {
                session.reader.cancelReading()
                sessions.removeValue(forKey: key)
                accessOrder.removeAll { $0 == key }
                return nil
            }

            let seconds = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample))
            guard seconds.isFinite else { continue }
            decodedFrame = max(Int((seconds * Double(frameRate)).rounded()), 0)
            sampleResult = sample
            if let pixelBuffer = CMSampleBufferGetImageBuffer(sample) {
                let frameKey = "\(key)#frame-\(decodedFrame)" as NSString
                let box = DecodedFrameBox(pixelBuffer: pixelBuffer, preferredTransform: session.preferredTransform)
                cacheDecodedFrame(box, forKey: frameKey as String, cost: max(CVPixelBufferGetDataSize(pixelBuffer), 1))
            }
            if decodedFrame >= frame { break }
            session.nextFrame = decodedFrame + 1
        }

        guard let sample = sampleResult, abs(decodedFrame - frame) <= 1,
              let buffer = CMSampleBufferGetImageBuffer(sample) else { return nil }
        session.nextFrame = decodedFrame + 1
        let box = DecodedFrameBox(pixelBuffer: buffer, preferredTransform: session.preferredTransform)
        let actualFrameKey = "\(key)#frame-\(decodedFrame)" as NSString
        cacheDecodedFrame(box, forKey: actualFrameKey as String, cost: max(CVPixelBufferGetDataSize(buffer), 1))
        return image(from: box, maximumSize: maximumSize)
    }

    func cancelAll() {
        for session in sessions.values { session.reader.cancelReading() }
        sessions.removeAll()
        accessOrder.removeAll()
        for generator in transformedGenerators.values { generator.cancelAllCGImageGeneration() }
        transformedGenerators.removeAll()
        transformedGeneratorAccessOrder.removeAll()
        decodedFrames.removeAll(keepingCapacity: false)
        decodedFrameCosts.removeAll(keepingCapacity: false)
        decodedFrameAccessOrder.removeAll(keepingCapacity: false)
        decodedFrameCostBytes = 0
        transformedImageCache.removeAllObjects()
    }

    private func image(from decodedFrame: DecodedFrameBox, maximumSize: CGSize) -> UIImage? {
        guard !Task.isCancelled else { return nil }
        let oriented = CIImage(cvPixelBuffer: decodedFrame.pixelBuffer)
            .transformed(by: decodedFrame.preferredTransform)
        let extent = oriented.extent.standardized
        guard extent.width.isFinite, extent.height.isFinite, extent.width > 0, extent.height > 0 else { return nil }
        let normalized = oriented.transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
        let scale = min(1, maximumSize.width / extent.width, maximumSize.height / extent.height)
        let size = CGSize(
            width: max((extent.width * scale).rounded(.up), 1),
            height: max((extent.height * scale).rounded(.up), 1)
        )
        let bounds = CGRect(origin: .zero, size: size)
        let resized = normalized
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .cropped(to: bounds)
        guard !Task.isCancelled, let cgImage = context.createCGImage(resized, from: bounds) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    private func cachedDecodedFrame(forKey key: String) -> DecodedFrameBox? {
        guard let frame = decodedFrames[key] else { return nil }
        decodedFrameAccessOrder.removeAll { $0 == key }
        decodedFrameAccessOrder.append(key)
        return frame
    }

    private func cacheDecodedFrame(_ frame: DecodedFrameBox, forKey key: String, cost: Int) {
        let boundedCost = max(cost, 1)
        guard boundedCost <= maximumDecodedFrameBytes else { return }

        if let previousCost = decodedFrameCosts.removeValue(forKey: key) {
            decodedFrameCostBytes = max(decodedFrameCostBytes - previousCost, 0)
        }
        decodedFrameAccessOrder.removeAll { $0 == key }
        decodedFrames[key] = frame
        decodedFrameCosts[key] = boundedCost
        decodedFrameAccessOrder.append(key)
        decodedFrameCostBytes += boundedCost

        while decodedFrames.count > maximumDecodedFrameCount || decodedFrameCostBytes > maximumDecodedFrameBytes {
            guard !decodedFrameAccessOrder.isEmpty else { break }
            let oldestKey = decodedFrameAccessOrder.removeFirst()
            decodedFrames.removeValue(forKey: oldestKey)
            if let removedCost = decodedFrameCosts.removeValue(forKey: oldestKey) {
                decodedFrameCostBytes = max(decodedFrameCostBytes - removedCost, 0)
            }
        }
    }

    private func touch(_ key: String) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }

    private func touchTransformedGenerator(_ key: String) {
        transformedGeneratorAccessOrder.removeAll { $0 == key }
        transformedGeneratorAccessOrder.append(key)
    }

    private static func imageCost(_ image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 1 }
        return max(cgImage.bytesPerRow * cgImage.height, 1)
    }

    private func makeSession(url: URL, frame: Int, frameRate: Int, maximumSize: CGSize) async throws -> ReaderSession {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard !Task.isCancelled else { throw CancellationError() }
        guard let track = tracks.first else { throw PreviewVideoDecodeError.videoTrackMissing }
        let duration = try await asset.load(.duration)
        guard !Task.isCancelled else { throw CancellationError() }
        guard duration.isNumeric else { throw PreviewVideoDecodeError.invalidDuration }
        let transform = try await track.load(.preferredTransform)
        guard !Task.isCancelled else { throw CancellationError() }
        let naturalSize = try await track.load(.naturalSize)
        guard !Task.isCancelled else { throw CancellationError() }
        guard naturalSize.width > 0, naturalSize.height > 0 else { throw PreviewVideoDecodeError.invalidDimensions }

        let start = CMTime(value: Int64(frame), timescale: Int32(frameRate))
        let remaining = CMTimeSubtract(duration, start)
        guard CMTimeCompare(remaining, .zero) > 0 else { throw PreviewVideoDecodeError.invalidDuration }

        let oriented = CGRect(origin: .zero, size: naturalSize).applying(transform).standardized
        let scale = min(1, maximumSize.width / max(abs(oriented.width), 1),
                        maximumSize.height / max(abs(oriented.height), 1))
        let scaledSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange),
            kCVPixelBufferWidthKey as String: max(Int((naturalSize.width * scale).rounded(.down)), 1),
            kCVPixelBufferHeightKey as String: max(Int((naturalSize.height * scale).rounded(.down)), 1)
        ]
        let nativeSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
        ]

        func startReader(settings: [String: Any]) throws -> ReaderSession? {
            let reader = try AVAssetReader(asset: asset)
            reader.timeRange = CMTimeRange(start: start, duration: remaining)
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
            output.alwaysCopiesSampleData = false
            guard reader.canAdd(output) else {
                reader.cancelReading()
                return nil
            }
            reader.add(output)
            guard reader.startReading() else {
                reader.cancelReading()
                return nil
            }
            return ReaderSession(
                reader: reader,
                output: output,
                preferredTransform: transform,
                nextFrame: frame
            )
        }

        if let scaled = try? startReader(settings: scaledSettings) { return scaled }
        if let native = try? startReader(settings: nativeSettings) { return native }
        throw PreviewVideoDecodeError.readerStartFailed
    }
}

enum PreviewVideoDecodeError: Error {
    case videoTrackMissing, invalidDuration, invalidDimensions, outputUnavailable, readerStartFailed
}
