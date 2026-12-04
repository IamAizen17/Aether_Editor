import Foundation

struct TimelineAudioSegment: Identifiable, Equatable {
    let id: UUID
    let layerID: UUID
    let mediaID: UUID
    let trackIndex: Int
    let sourceStartFrame: Int
    let destinationStartFrame: Int
    let durationFrames: Int
    let sourceDurationFrames: Int
    let playbackRate: Double
    let volume: Double
    let isMuted: Bool
    let fadeInFrames: Int
    let fadeOutFrames: Int

    var destinationEndFrame: Int { destinationStartFrame + durationFrames }
}

enum TimelineAudioScheduler {
    static func segments(in composition: TimelineComposition, project: EditorProject) -> [TimelineAudioSegment] {
        var result: [TimelineAudioSegment] = []
        for layer in composition.layers where layer.isVisible && layer.source == .media {
            guard let mediaID = layer.sourceMediaID,
                  let asset = project.media.first(where: { $0.id == mediaID }),
                  asset.kind == .audio || asset.kind == .video else { continue }
            let settings = layer.audioSettings ?? TimelineAudioSettings()
            let clips = layer.clips.isEmpty
                ? [TimelineClip(id: layer.id, mediaID: mediaID, trackIndex: layer.trackIndex,
                    startFrame: layer.startFrame, sourceStartFrame: 0, durationFrames: layer.durationFrames)]
                : layer.clips

            for clip in clips {
                guard clip.startFrame < composition.durationFrames else { continue }
                let duration = min(max(clip.durationFrames, 0), composition.durationFrames - clip.startFrame)
                guard duration > 0 else { continue }
                let rate = clip.playbackRate.isFinite ? min(max(clip.playbackRate, 0.05), 16) : 1
                let sourceDurationValue = (Double(duration) * rate).rounded()
                guard sourceDurationValue.isFinite, sourceDurationValue < Double(Int.max) else { continue }
                let fadeIn = min(max(settings.fadeInFrames, 0), duration)
                let fadeOut = min(max(settings.fadeOutFrames, 0), max(duration - fadeIn, 0))
                result.append(TimelineAudioSegment(
                    id: clip.id,
                    layerID: layer.id,
                    mediaID: mediaID,
                    trackIndex: layer.trackIndex,
                    sourceStartFrame: max(clip.sourceStartFrame, 0),
                    destinationStartFrame: max(clip.startFrame, 0),
                    durationFrames: duration,
                    sourceDurationFrames: max(Int(sourceDurationValue), 1),
                    playbackRate: rate,
                    volume: settings.volume.isFinite ? min(max(settings.volume, 0), 4) : 1,
                    isMuted: settings.isMuted,
                    fadeInFrames: fadeIn,
                    fadeOutFrames: fadeOut
                ))
            }
        }
        return result.sorted {
            if $0.destinationStartFrame != $1.destinationStartFrame {
                return $0.destinationStartFrame < $1.destinationStartFrame
            }
            if $0.trackIndex != $1.trackIndex { return $0.trackIndex > $1.trackIndex }
            return $0.id.uuidString < $1.id.uuidString
        }
    }
}
