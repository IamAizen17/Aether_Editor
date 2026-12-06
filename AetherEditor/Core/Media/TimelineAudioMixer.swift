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
                if segment.isMuted {
                    parameters.setVolume(0, at: destinationStart)
                } else {
                    let actualDurationFrames = max(
                        Int((CMTimeGetSeconds(destinationDuration) * Double(frameRate)).rounded()),
                        1
                    )
                    let startFrame = segment.destinationStartFrame
                    let endFrame = startFrame + actualDurationFrames
                    var automationFrames = Set([startFrame, endFrame])
                    for keyframe in segment.volumeKeyframes where keyframe.frame > startFrame && keyframe.frame < endFrame {
                        automationFrames.insert(keyframe.frame)
                    }
                    if segment.fadeInFrames > 0 {
                        automationFrames.insert(min(startFrame + segment.fadeInFrames, endFrame))
                    }
                    if segment.fadeOutFrames > 0 {
                        automationFrames.insert(max(endFrame - segment.fadeOutFrames, startFrame))
                    }
                    let baseFrames = automationFrames.sorted()
                    func gain(at frame: Int) -> Float {
                        let animated = TimelineGraphEngine.evaluate(
                            keyframes: segment.volumeKeyframes,
                            property: "audioVolume",
                            at: frame,
                            fallback: [segment.volume]
                        ).first ?? segment.volume
                        let fadeIn = segment.fadeInFrames > 0
                            ? min(max(Double(frame - startFrame) / Double(segment.fadeInFrames), 0), 1)
                            : 1
                        let fadeOut = segment.fadeOutFrames > 0
                            ? min(max(Double(endFrame - frame) / Double(segment.fadeOutFrames), 0), 1)
                            : 1
                        return Float(min(max(animated * fadeIn * fadeOut, 0), 4))
                    }
                    func refine(_ lower: Int, _ upper: Int, depth: Int, into samples: inout Set<Int>) {
                        let span = upper - lower
                        guard span > 1, depth < 12 else { return }
                        let midpoint = lower + span / 2
                        let quarter = lower + span / 4
                        let threeQuarter = lower + (span * 3) / 4
                        let startGain = Double(gain(at: lower))
                        let endGain = Double(gain(at: upper))
                        func linear(_ frame: Int) -> Double {
                            let progress = Double(frame - lower) / Double(span)
                            return startGain + (endGain - startGain) * progress
                        }
                        let deviation = max(
                            abs(Double(gain(at: quarter)) - linear(quarter)),
                            abs(Double(gain(at: midpoint)) - linear(midpoint)),
                            abs(Double(gain(at: threeQuarter)) - linear(threeQuarter))
                        )
                        guard span > 6 || deviation > 0.001 else { return }
                        samples.insert(midpoint)
                        refine(lower, midpoint, depth: depth + 1, into: &samples)
                        refine(midpoint, upper, depth: depth + 1, into: &samples)
                    }

                    var sampledFrames = Set(baseFrames)
                    for pair in zip(baseFrames, baseFrames.dropFirst()) {
                        refine(pair.0, pair.1, depth: 0, into: &sampledFrames)
                    }
                    let orderedFrames = sampledFrames.sorted()
                    if let firstFrame = orderedFrames.first {
                        parameters.setVolume(gain(at: firstFrame), at: CMTime(value: Int64(firstFrame), timescale: frameRate))
                    }
                    for pair in zip(orderedFrames, orderedFrames.dropFirst()) {
                        let (fromFrame, toFrame) = pair
                        guard toFrame > fromFrame else { continue }
                        parameters.setVolumeRamp(
                            fromStartVolume: gain(at: fromFrame),
                            toEndVolume: gain(at: toFrame),
                            timeRange: CMTimeRange(
                                start: CMTime(value: Int64(fromFrame), timescale: frameRate),
                                duration: CMTime(value: Int64(toFrame - fromFrame), timescale: frameRate)
                            )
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
