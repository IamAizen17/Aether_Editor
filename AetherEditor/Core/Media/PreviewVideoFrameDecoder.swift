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

    private var sessions: [String: ReaderSession] = [:]
    private var accessOrder: [String] = []
    private let maximumSequentialFrameGap = 12
    private let context = CIContext(options: [.cacheIntermediates: false])

    func image(at url: URL, frame: Int, frameRate: Int, maximumSize: CGSize) async -> UIImage? {
        guard frame >= 0, frameRate > 0, maximumSize.width.isFinite, maximumSize.height.isFinite,
              maximumSize.width > 0, maximumSize.height > 0 else { return nil }
        let width = max(Int(maximumSize.width.rounded(.up)), 1)
        let height = max(Int(maximumSize.height.rounded(.up)), 1)
        let key = "\(url.standardizedFileURL.path)#\(frameRate)#\(width)x\(height)"
        var session = sessions[key]
        if let current = session, current.reader.status == .reading,
           frame >= current.nextFrame, frame - current.nextFrame <= maximumSequentialFrameGap {
            touch(key)
        } else {
            session?.reader.cancelReading()
            sessions.removeValue(forKey: key)
            accessOrder.removeAll { $0 == key }
            session = try? await makeSession(url: url, frame: frame, frameRate: frameRate, maximumSize: maximumSize)
            if let session {
                if sessions.count >= 2, let oldest = accessOrder.first {
                    sessions.removeValue(forKey: oldest)?.reader.cancelReading()
                    accessOrder.removeFirst()
                }
                sessions[key] = session
                touch(key)
            }
        }
        guard let session else { return nil }

        var sampleResult: CMSampleBuffer?
        var decodedFrame = session.nextFrame
        while decodedFrame <= frame {
            guard !Task.isCancelled, session.reader.status == .reading,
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
            if decodedFrame >= frame { break }
            session.nextFrame = decodedFrame + 1
        }
        guard let sample = sampleResult, abs(decodedFrame - frame) <= 1,
              let buffer = CMSampleBufferGetImageBuffer(sample) else { return nil }
        session.nextFrame = decodedFrame + 1

        let oriented = CIImage(cvPixelBuffer: buffer).transformed(by: session.preferredTransform)
        let extent = oriented.extent.standardized
        guard extent.width.isFinite, extent.height.isFinite, extent.width > 0, extent.height > 0 else { return nil }
        let normalized = oriented.transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
        let scale = min(1, maximumSize.width / extent.width, maximumSize.height / extent.height)
        let size = CGSize(width: max((extent.width * scale).rounded(.up), 1),
                          height: max((extent.height * scale).rounded(.up), 1))
        let bounds = CGRect(origin: .zero, size: size)
        let resized = normalized.transformed(by: CGAffineTransform(scaleX: scale, y: scale)).cropped(to: bounds)
        guard !Task.isCancelled, let cgImage = context.createCGImage(resized, from: bounds) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    func cancelAll() {
        for session in sessions.values { session.reader.cancelReading() }
        sessions.removeAll()
        accessOrder.removeAll()
    }

    private func touch(_ key: String) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }

    private func makeSession(url: URL, frame: Int, frameRate: Int, maximumSize: CGSize) async throws -> ReaderSession {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard let track = tracks.first else { throw PreviewVideoDecodeError.videoTrackMissing }
        let duration = try await asset.load(.duration)
        guard duration.isNumeric else { throw PreviewVideoDecodeError.invalidDuration }
        let transform = try await track.load(.preferredTransform)
        let naturalSize = try await track.load(.naturalSize)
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
            guard reader.canAdd(output) else { reader.cancelReading(); return nil }
            reader.add(output)
            guard reader.startReading() else { reader.cancelReading(); return nil }
            return ReaderSession(reader: reader, output: output, preferredTransform: transform, nextFrame: frame)
        }
        if let scaled = try? startReader(settings: scaledSettings), let scaled { return scaled }
        if let native = try? startReader(settings: nativeSettings), let native { return native }
        throw PreviewVideoDecodeError.readerStartFailed
    }
}

enum PreviewVideoDecodeError: Error {
    case videoTrackMissing, invalidDuration, invalidDimensions, outputUnavailable, readerStartFailed
}
