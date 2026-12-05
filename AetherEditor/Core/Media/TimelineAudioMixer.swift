import AVFoundation
import Foundation

enum TimelineAudioMixerError: LocalizedError {
    case mediaUnavailable(UUID)
    case compositionTrackUnavailable

    var errorDescription: String? {
        switch self {
        case .mediaUnavailable(let id):
            return "Audio media is missing from the project: \(id.uuidString)."
        case .compositionTrackUnavailable:
            return "Unable to allocate an audio track in the composition."
        }
    }
}

struct TimelineAudioComposition {
    let asset: AVMutableComposition
    let audioMix: AVMutableAudioMix
}

@MainActor
final class TimelineAudioMixer {
    func makePlayerItem(
        project: EditorProject,
        composition: TimelineComposition,
        repository: ProjectRepository,
        soloLayerID: UUID? = nil,
        hiddenLayerID: UUID? = nil
    ) async throws -> AVPlayerItem? {
        guard let mixed = try await makeAudioComposition(
            project: project,
            composition: composition,
            repository: repository,
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID
        ) else {
            return nil
        }
        let playerItem = AVPlayerItem(asset: mixed.asset)
        playerItem.audioMix = mixed.audioMix
        return playerItem
    }

    func makeAudioComposition(
        project: EditorProject,
        composition: TimelineComposition,
        repository: ProjectRepository,
        soloLayerID: UUID? = nil,
        hiddenLayerID: UUID? = nil
    ) async throws -> TimelineAudioComposition? {
        let segments = TimelineAudioScheduler.segments(
            in: composition,
            project: project,
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID
        )
        guard !segments.isEmpty else { return nil }

        let output = AVMutableComposition()
        let frameRate = Int32(TimelineTimebase.normalizedFrameRate(composition.frameRate))
        var sourceAssets: [UUID: (asset: AVURLAsset, tracks: [AVAssetTrack])] = [:]
        var mixParameters: [AVAudioMixInputParameters] = []

        for segment in segments {
            try Task.checkCancellation()
            guard let media = project.media.first(where: { $0.id == segment.mediaID }) else {
                throw TimelineAudioMixerError.mediaUnavailable(segment.mediaID)
            }
            let tracks: [AVAssetTrack]
            if let cached = sourceAssets[segment.mediaID] {
                tracks = cached.tracks
            } else {
                let url = try repository.mediaURL(for: media, projectID: project.id)
                let asset = AVURLAsset(url: url)
                let loaded = try await asset.loadTracks(withMediaType: .audio)
                sourceAssets[segment.mediaID] = (asset, loaded)
                tracks = loaded
            }

            for sourceTrack in tracks {
                try Task.checkCancellation()
                let sourceTimeRange = try await sourceTrack.load(.timeRange)
                guard CMTIME_IS_NUMERIC(sourceTimeRange.start),
                      CMTIME_IS_NUMERIC(sourceTimeRange.duration) else { continue }
                let sourceStart = CMTimeAdd(
                    sourceTimeRange.start,
                    CMTime(value: Int64(segment.sourceStartFrame), timescale: frameRate)
                )
                let sourceEnd = CMTimeRangeGetEnd(sourceTimeRange)
                guard CMTIME_IS_NUMERIC(sourceStart),
                      CMTIME_IS_NUMERIC(sourceEnd),
                      CMTimeCompare(sourceStart, sourceEnd) < 0 else { continue }

                let requestedSourceDuration = CMTime(value: Int64(segment.sourceDurationFrames), timescale: frameRate)
                let availableSourceDuration = CMTimeSubtract(sourceEnd, sourceStart)
                let actualSourceDuration = CMTimeMinimum(requestedSourceDuration, availableSourceDuration)
                guard CMTIME_IS_NUMERIC(actualSourceDuration), CMTimeCompare(actualSourceDuration, .zero) > 0 else {
                    continue
                }

                let destinationStart = CMTime(value: Int64(segment.destinationStartFrame), timescale: frameRate)
                let destinationDuration = CMTimeMultiplyByFloat64(
                    actualSourceDuration,
                    multiplier: 1 / segment.playbackRate
                )
                guard CMTIME_IS_NUMERIC(destinationDuration), CMTimeCompare(destinationDuration, .zero) > 0 else {
                    continue
                }
                guard let destinationTrack = output.addMutableTrack(
                    withMediaType: .audio,
                    preferredTrackID: kCMPersistentTrackID_Invalid
                ) else {
                    throw TimelineAudioMixerError.compositionTrackUnavailable
                }
                let sourceRange = CMTimeRange(start: sourceStart, duration: actualSourceDuration)
                try destinationTrack.insertTimeRange(sourceRange, of: sourceTrack, at: destinationStart)
                destinationTrack.scaleTimeRange(
                    CMTimeRange(start: destinationStart, duration: actualSourceDuration),
                    toDuration: destinationDuration
                )

                let parameters = AVMutableAudioMixInputParameters(track: destinationTrack)
                let gain: Float = segment.isMuted ? 0 : Float(segment.volume)
                if segment.isMuted {
                    parameters.setVolume(0, at: destinationStart)
                } else {
                    let fadeIn = CMTimeMinimum(
                        CMTime(value: Int64(segment.fadeInFrames), timescale: frameRate),
                        destinationDuration
                    )
                    let remaining = CMTimeSubtract(destinationDuration, fadeIn)
                    let fadeOut = CMTimeMinimum(
                        CMTime(value: Int64(segment.fadeOutFrames), timescale: frameRate),
                        remaining
                    )
                    if CMTimeCompare(fadeIn, .zero) > 0 {
                        parameters.setVolume(0, at: destinationStart)
                        parameters.setVolumeRamp(
                            fromStartVolume: 0,
                            toEndVolume: gain,
                            timeRange: CMTimeRange(start: destinationStart, duration: fadeIn)
                        )
                    } else {
                        parameters.setVolume(gain, at: destinationStart)
                    }
                    if CMTimeCompare(fadeOut, .zero) > 0 {
                        let destinationEnd = CMTimeAdd(destinationStart, destinationDuration)
                        let fadeOutStart = CMTimeSubtract(destinationEnd, fadeOut)
                        parameters.setVolumeRamp(
                            fromStartVolume: gain,
                            toEndVolume: 0,
                            timeRange: CMTimeRange(start: fadeOutStart, duration: fadeOut)
                        )
                    }
                }
                mixParameters.append(parameters)
            }
        }

        guard !mixParameters.isEmpty else { return nil }
        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = mixParameters
        return TimelineAudioComposition(asset: output, audioMix: audioMix)
    }
}
