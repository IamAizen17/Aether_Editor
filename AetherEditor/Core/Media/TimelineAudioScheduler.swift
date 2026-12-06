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
    let volumeKeyframes: [TimelineKeyframe]
    let effects: [AudioEffectPackage]

    var destinationEndFrame: Int {
        let (end, overflow) = max(destinationStartFrame, 0).addingReportingOverflow(max(durationFrames, 0))
        return overflow ? Int.max : end
    }
}

enum TimelineAudioScheduler {
    static func signature(
        in composition: TimelineComposition,
        project: EditorProject,
        soloLayerID: UUID? = nil,
        hiddenLayerID: UUID? = nil
    ) -> String {
        let segments = segments(
            in: composition,
            project: project,
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID
        )
        let mediaIDs = Set(segments.map(\.mediaID))
        let mediaIdentity = project.media
            .filter { mediaIDs.contains($0.id) }
            .sorted { $0.id.uuidString < $1.id.uuidString }
            .map { "\($0.id.uuidString):\($0.relativePath):\($0.kind.rawValue)" }
            .joined(separator: "|")
        let segmentIdentity = segments.map {
            let automation = (try? JSONEncoder().encode($0.volumeKeyframes)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let effects = (try? JSONEncoder().encode($0.effects)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
            return [
                $0.id.uuidString, $0.layerID.uuidString, $0.mediaID.uuidString,
                String($0.trackIndex), String($0.sourceStartFrame), String($0.destinationStartFrame),
                String($0.durationFrames), String($0.sourceDurationFrames), String($0.playbackRate),
                String($0.volume), String($0.isMuted), String($0.fadeInFrames), String($0.fadeOutFrames),
                automation, effects
            ].joined(separator: ":")
        }.joined(separator: "|")
        let payload = "\(project.id.uuidString):\(composition.id.uuidString):\(composition.frameRate):\(composition.durationFrames):\(mediaIdentity):\(segmentIdentity)"
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in payload.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }

    static func segments(
        in composition: TimelineComposition,
        project: EditorProject,
        soloLayerID: UUID? = nil,
        hiddenLayerID: UUID? = nil
    ) -> [TimelineAudioSegment] {
        var result: [TimelineAudioSegment] = []
        var visited = Set<UUID>()
        appendSegments(
            in: composition,
            project: project,
            rootFrameRate: composition.frameRate,
            timeOffset: 0,
            visibleStart: 0,
            visibleEnd: Double(composition.durationFrames) / Double(composition.frameRate),
            inheritedVolume: 1,
            inheritedMute: false,
            inheritedFadeInEndTime: nil,
            inheritedFadeOutStartTime: nil,
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID,
            isWithinSoloScope: false,
            ancestors: &visited,
            into: &result
        )
        return result.sorted {
            if $0.destinationStartFrame != $1.destinationStartFrame {
                return $0.destinationStartFrame < $1.destinationStartFrame
            }
            if $0.trackIndex != $1.trackIndex { return $0.trackIndex > $1.trackIndex }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    private static func containsLayer(
        _ layerID: UUID,
        in composition: TimelineComposition,
        project: EditorProject,
        visited: inout Set<UUID>
    ) -> Bool {
        guard visited.insert(composition.id).inserted else { return false }
        defer { visited.remove(composition.id) }
        if composition.layers.contains(where: { $0.id == layerID }) { return true }
        for layer in composition.layers where layer.source == .precomposition {
            guard let nestedID = layer.precompositionID,
                  let nested = project.compositions.first(where: { $0.id == nestedID }) else { continue }
            if containsLayer(layerID, in: nested, project: project, visited: &visited) { return true }
        }
        return false
    }

    private static func appendSegments(
        in composition: TimelineComposition,
        project: EditorProject,
        rootFrameRate: Int,
        timeOffset: Double,
        visibleStart: Double,
        visibleEnd: Double,
        inheritedVolume: Double,
        inheritedMute: Bool,
        inheritedFadeInEndTime: Double?,
        inheritedFadeOutStartTime: Double?,
        soloLayerID: UUID?,
        hiddenLayerID: UUID?,
        isWithinSoloScope: Bool,
        ancestors: inout Set<UUID>,
        into result: inout [TimelineAudioSegment]
    ) {
        guard rootFrameRate > 0, composition.frameRate > 0,
              !ancestors.contains(composition.id) else { return }
        ancestors.insert(composition.id)
        defer { ancestors.remove(composition.id) }

        let frameRate = Double(composition.frameRate)
        for layer in composition.layers where layer.isVisible {
            guard layer.id != hiddenLayerID else { continue }
            let matchesSolo = layer.id == soloLayerID
            let nestedContainsSolo: Bool
            if let soloLayerID, layer.source == .precomposition,
               let nestedID = layer.precompositionID,
               let nested = project.compositions.first(where: { $0.id == nestedID }) {
                var searchPath = ancestors
                nestedContainsSolo = containsLayer(
                    soloLayerID,
                    in: nested,
                    project: project,
                    visited: &searchPath
                )
            } else {
                nestedContainsSolo = false
            }
            guard soloLayerID == nil || isWithinSoloScope || matchesSolo || nestedContainsSolo else { continue }
            let childSoloScope = isWithinSoloScope || matchesSolo
            let settings = layer.audioSettings ?? TimelineAudioSettings()
            let volume = inheritedVolume * (settings.volume.isFinite ? min(max(settings.volume, 0), 4) : 1)
            let isMuted = inheritedMute || settings.isMuted
            if layer.source == .precomposition, let nestedID = layer.precompositionID,
               let nested = project.compositions.first(where: { $0.id == nestedID }) {
                let nestedStart = timeOffset + Double(layer.startFrame) / frameRate
                let nestedEnd = min(
                    visibleEnd,
                    nestedStart + Double(max(layer.durationFrames, 0)) / frameRate
                )
                guard nestedEnd > max(visibleStart, nestedStart) else { continue }
                let ownFadeInEnd = settings.fadeInFrames > 0
                    ? nestedStart + Double(settings.fadeInFrames) / frameRate
                    : nil
                let ownFadeOutStart = settings.fadeOutFrames > 0
                    ? nestedEnd - Double(settings.fadeOutFrames) / frameRate
                    : nil
                let combinedFadeInEnd = [inheritedFadeInEndTime, ownFadeInEnd].compactMap { $0 }.max()
                let combinedFadeOutStart = [inheritedFadeOutStartTime, ownFadeOutStart].compactMap { $0 }.min()
                appendSegments(
                    in: nested,
                    project: project,
                    rootFrameRate: rootFrameRate,
                    timeOffset: nestedStart,
                    visibleStart: max(visibleStart, nestedStart),
                    visibleEnd: nestedEnd,
                    inheritedVolume: volume,
                    inheritedMute: isMuted,
                    inheritedFadeInEndTime: combinedFadeInEnd,
                    inheritedFadeOutStartTime: combinedFadeOutStart,
                    soloLayerID: soloLayerID,
                    hiddenLayerID: hiddenLayerID,
                    isWithinSoloScope: childSoloScope,
                    ancestors: &ancestors,
                    into: &result
                )
                continue
            }

            guard layer.source == .media,
                  let mediaID = layer.sourceMediaID,
                  let asset = project.media.first(where: { $0.id == mediaID }),
                  asset.kind == .audio || asset.kind == .video else { continue }

            let clips = layer.clips.isEmpty
                ? [TimelineClip(id: layer.id, mediaID: mediaID, trackIndex: layer.trackIndex,
                    startFrame: layer.startFrame, sourceStartFrame: 0, durationFrames: layer.durationFrames)]
                : layer.clips

            for clip in clips {
                guard !clip.reversesPlayback, !clip.holdsSourceFrame,
                      clip.startFrame < composition.durationFrames else { continue }
                let duration = min(
                    max(clip.maximumPlayableDurationFrames, 0),
                    composition.durationFrames - clip.startFrame
                )
                guard duration > 0 else { continue }
                let rate = clip.playbackRate.isFinite ? min(max(clip.playbackRate, 0.05), 16) : 1
                let localStart = Double(clip.startFrame) / frameRate
                let localDuration = Double(duration) / frameRate
                let destinationStartSeconds = timeOffset + localStart
                let destinationEndSeconds = destinationStartSeconds + localDuration
                let clippedStart = max(destinationStartSeconds, visibleStart)
                let clippedEnd = min(destinationEndSeconds, visibleEnd)
                guard clippedEnd > clippedStart else { continue }

                let trimDeltaSeconds = clippedStart - destinationStartSeconds
                let sourceStartSeconds = Double(max(clip.sourceStartFrame, 0)) / frameRate + trimDeltaSeconds * rate
                let destinationStartFrame = max(Int((clippedStart * Double(rootFrameRate)).rounded()), 0)
                let destinationDurationFrames = max(Int(((clippedEnd - clippedStart) * Double(rootFrameRate)).rounded()), 1)
                let sourceStartFrame = max(Int((sourceStartSeconds * Double(rootFrameRate)).rounded()), 0)
                let sourceDurationValue = (Double(destinationDurationFrames) * rate).rounded()
                guard sourceDurationValue.isFinite, sourceDurationValue < Double(Int.max) else { continue }

                let localFadeIn = Double(min(max(settings.fadeInFrames, 0), duration)) / frameRate
                let localFadeOut = Double(min(max(settings.fadeOutFrames, 0), duration)) / frameRate
                let clipFadeInEnd = destinationStartSeconds + localFadeIn
                let clipFadeOutStart = destinationEndSeconds - localFadeOut
                let effectiveFadeInEnd = max(inheritedFadeInEndTime ?? destinationStartSeconds, clipFadeInEnd)
                let effectiveFadeOutStart = min(inheritedFadeOutStartTime ?? destinationEndSeconds, clipFadeOutStart)
                let fadeIn = min(
                    max(Int((max(effectiveFadeInEnd - clippedStart, 0) * Double(rootFrameRate)).rounded()), 0),
                    destinationDurationFrames
                )
                let fadeOut = min(
                    max(Int((max(clippedEnd - effectiveFadeOutStart, 0) * Double(rootFrameRate)).rounded()), 0),
                    max(destinationDurationFrames - fadeIn, 0)
                )

                let volumeKeyframes = (settings.volumeKeyframes ?? []).map { keyframe -> TimelineKeyframe in
                    var mapped = keyframe
                    let localSeconds = Double(layer.startFrame + keyframe.frame) / frameRate
                    mapped.frame = max(Int(((timeOffset + localSeconds) * Double(rootFrameRate)).rounded()), 0)
                    mapped.property = "audioVolume"
                    mapped.values = keyframe.values.map { min(max($0 * inheritedVolume, 0), 4) }
                    return mapped
                }.sorted { $0.frame < $1.frame }

                result.append(TimelineAudioSegment(
                    id: clip.id,
                    layerID: layer.id,
                    mediaID: mediaID,
                    trackIndex: layer.trackIndex,
                    sourceStartFrame: sourceStartFrame,
                    destinationStartFrame: destinationStartFrame,
                    durationFrames: destinationDurationFrames,
                    sourceDurationFrames: max(Int(sourceDurationValue), 1),
                    playbackRate: rate,
                    volume: min(max(volume, 0), 4),
                    isMuted: isMuted,
                    fadeInFrames: fadeIn,
                    fadeOutFrames: fadeOut,
                    volumeKeyframes: volumeKeyframes,
                    effects: settings.effects ?? []
                ))
            }
        }
    }

}
