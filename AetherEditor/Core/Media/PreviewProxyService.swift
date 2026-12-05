import AVFoundation
import CoreGraphics
import Foundation

struct PreviewProxyService {
    static let highResolutionMinimumShortSide = 1_080
    static let highBitrateThreshold = 20_000_000.0
    static func shouldGenerate(width: Int, height: Int, estimatedBitrate: Double) -> Bool {
        min(width, height) >= highResolutionMinimumShortSide || (estimatedBitrate.isFinite && estimatedBitrate >= highBitrateThreshold)
    }
    func makeProxy(for media: MediaAsset, projectID: UUID, repository: ProjectRepository) async throws -> String? {
        guard media.kind == .video else { return nil }
        let source = try repository.mediaURL(for: media, projectID: projectID)
        let asset = AVURLAsset(url: source)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard let track = tracks.first else { return nil }
        let size = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let bitrate = try await track.load(.estimatedDataRate)
        let oriented = CGRect(origin: .zero, size: size).applying(transform).standardized
        guard Self.shouldGenerate(width: Int(abs(oriented.width).rounded()), height: Int(abs(oriented.height).rounded()), estimatedBitrate: Double(bitrate)) else { return nil }
        let destination = try repository.previewProxyDestinationURL(for: media, projectID: projectID)
        if FileManager.default.fileExists(atPath: destination.path) { return "Proxies/\(media.id.uuidString).mp4" }
        let preset = AVAssetExportPreset960x540
        guard AVAssetExportSession.exportPresets(compatibleWith: asset).contains(preset),
              let session = AVAssetExportSession(asset: asset, presetName: preset) else { throw PreviewProxyError.exportUnavailable }
        guard session.supportedFileTypes.contains(.mp4) else { throw PreviewProxyError.mp4Unavailable }
        session.outputURL = destination; session.outputFileType = .mp4; session.shouldOptimizeForNetworkUse = true
        do {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    session.exportAsynchronously {
                        switch session.status {
                        case .completed: continuation.resume()
                        case .cancelled: continuation.resume(throwing: CancellationError())
                        default: continuation.resume(throwing: session.error ?? PreviewProxyError.exportFailed)
                        }
                    }
                }
            } onCancel: { session.cancelExport() }
        } catch { try? FileManager.default.removeItem(at: destination); throw error }
        guard FileManager.default.fileExists(atPath: destination.path) else { throw PreviewProxyError.exportFailed }
        return "Proxies/\(media.id.uuidString).mp4"
    }
}
enum PreviewProxyError: Error { case exportUnavailable, mp4Unavailable, exportFailed }
