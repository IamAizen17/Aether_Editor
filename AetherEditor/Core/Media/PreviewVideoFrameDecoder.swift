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
            self.reader = reader; self.output = output; self.preferredTransform = preferredTransform; self.nextFrame = nextFrame
        }
    }
    private var sessions: [String: ReaderSession] = [:]
    private var transformedGenerators: [String: AVAssetImageGenerator] = [:]
    private var accessOrder: [String] = []
    private let context = CIContext(options: [.cacheIntermediates: false])

    func image(at url: URL, frame: Int, frameRate: Int, maximumSize: CGSize) async -> UIImage? {
        guard frame >= 0, frameRate > 0, maximumSize.width.isFinite, maximumSize.height.isFinite,
              maximumSize.width > 0, maximumSize.height > 0 else { return nil }
        let key = "\(url.standardizedFileURL.path)#\(frameRate)"
        let presentationTime = CMTime(value: Int64(frame), timescale: Int32(frameRate))
        if let generator = transformedGenerators[key] {
            generator.maximumSize = maximumSize
            guard !Task.isCancelled,
                  let generated = try? await generator.image(at: presentationTime) else { return nil }
            return UIImage(cgImage: generated.image)
        }
        var session = sessions[key]
        if let current = session, current.reader.status == .reading, frame >= current.nextFrame, frame - current.nextFrame <= 2 {
            accessOrder.removeAll { $0 == key }; accessOrder.append(key)
        } else {
            session?.reader.cancelReading(); sessions.removeValue(forKey: key)
            session = try? await makeSession(url: url, startFrame: frame, frameRate: frameRate)
            if let session {
                if sessions.count >= 2, let oldest = accessOrder.first {
                    sessions.removeValue(forKey: oldest)?.reader.cancelReading(); accessOrder.removeFirst()
                }
                sessions[key] = session; accessOrder.removeAll { $0 == key }; accessOrder.append(key)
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
            if transformedGenerators.count >= 2, let oldestKey = transformedGenerators.keys.first {
                transformedGenerators.removeValue(forKey: oldestKey)?.cancelAllCGImageGeneration()
            }
            transformedGenerators[key] = generator
            guard !Task.isCancelled,
                  let generated = try? await generator.image(at: presentationTime) else { return nil }
            return UIImage(cgImage: generated.image)
        }
        var sampleResult: CMSampleBuffer?
        var decodedFrame = session.nextFrame
        while decodedFrame <= frame {
            guard !Task.isCancelled, session.reader.status == .reading,
                  let sample = session.output.copyNextSampleBuffer() else {
                session.reader.cancelReading(); sessions.removeValue(forKey: key); accessOrder.removeAll { $0 == key }; return nil
            }
            let seconds = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample))
            guard seconds.isFinite else { continue }
            decodedFrame = max(Int((seconds * Double(frameRate)).rounded()), 0)
            sampleResult = sample
            if decodedFrame >= frame { break }
            session.nextFrame = decodedFrame + 1
        }
        guard let sample = sampleResult, abs(decodedFrame - frame) <= 1,
              let buffer = CMSampleBufferGetImageBuffer(sample) else { return nil }
        session.nextFrame = decodedFrame + 1
        let oriented = CIImage(cvPixelBuffer: buffer).transformed(by: session.preferredTransform)
        let extent = oriented.extent.standardized
        guard extent.width > 0, extent.height > 0 else { return nil }
        let normalized = oriented.transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
        let scale = min(maximumSize.width / extent.width, maximumSize.height / extent.height)
        let size = CGSize(width: max((extent.width * scale).rounded(.up), 1), height: max((extent.height * scale).rounded(.up), 1))
        let bounds = CGRect(origin: .zero, size: size)
        let resized = normalized.transformed(by: CGAffineTransform(scaleX: scale, y: scale)).cropped(to: bounds)
        guard let cgImage = context.createCGImage(resized, from: bounds) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    func cancelAll() {
        for session in sessions.values { session.reader.cancelReading() }
        sessions.removeAll()
        for generator in transformedGenerators.values { generator.cancelAllCGImageGeneration() }
        transformedGenerators.removeAll()
        accessOrder.removeAll()
    }

    private func makeSession(url: URL, startFrame: Int, frameRate: Int) async throws -> ReaderSession {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard let track = tracks.first else { throw PreviewVideoDecodeError.videoTrackMissing }
        let duration = try await asset.load(.duration)
        guard duration.isNumeric else { throw PreviewVideoDecodeError.invalidDuration }
        let transform = try await track.load(.preferredTransform)
        let start = CMTime(value: Int64(startFrame), timescale: Int32(frameRate))
        let remaining = CMTimeSubtract(duration, start)
        guard CMTimeCompare(remaining, .zero) > 0 else { throw PreviewVideoDecodeError.invalidDuration }
        let reader = try AVAssetReader(asset: asset); reader.timeRange = CMTimeRange(start: start, duration: remaining)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw PreviewVideoDecodeError.outputUnavailable }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? PreviewVideoDecodeError.readerStartFailed }
        return ReaderSession(reader: reader, output: output, preferredTransform: transform, nextFrame: startFrame)
    }
}
enum PreviewVideoDecodeError: Error { case videoTrackMissing, invalidDuration, outputUnavailable, readerStartFailed }
