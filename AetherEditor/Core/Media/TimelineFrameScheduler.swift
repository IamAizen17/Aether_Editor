import Foundation

enum TimelineFrameScheduler {
    static func nestedCompositionFrame(parentLocalFrame: Int, parentFrameRate: Int, nestedFrameRate: Int, nestedDurationFrames: Int) -> Int {
        let parentTime = TimelineTimebase.seconds(for: max(parentLocalFrame, 0), frameRate: parentFrameRate)
        let nestedFrame = TimelineTimebase.frame(for: parentTime, frameRate: nestedFrameRate)
        return min(nestedFrame, max(nestedDurationFrames - 1, 0))
    }

    static func parentCompositionFrame(nestedFrame: Int, parentFrameRate: Int, nestedFrameRate: Int) -> Int {
        let nestedTime = TimelineTimebase.seconds(for: max(nestedFrame, 0), frameRate: nestedFrameRate)
        return TimelineTimebase.frame(for: nestedTime, frameRate: parentFrameRate)
    }

    static func activeLayers(
        in composition: TimelineComposition,
        at frame: Int,
        excluding excludedLayerIDs: Set<UUID> = []
    ) -> [TimelineLayer] {
        composition.layers
            .filter {
                $0.isVisible &&
                !excludedLayerIDs.contains($0.id) &&
                frame >= $0.startFrame &&
                frame < $0.endFrame
            }
            .sorted {
                if $0.trackIndex != $1.trackIndex { return $0.trackIndex > $1.trackIndex }
                return $0.id.uuidString < $1.id.uuidString
            }
    }

    static func sourceFrame(for layer: TimelineLayer, at compositionFrame: Int) -> Int? {
        let localFrame = compositionFrame - layer.startFrame
        guard localFrame >= 0 else { return nil }
        guard !layer.clips.isEmpty else { return localFrame }
        guard let clip = layer.clips.first(where: {
            compositionFrame >= $0.startFrame && compositionFrame < $0.endFrame
        }) else { return nil }

        let offset = compositionFrame - clip.startFrame
        if clip.holdsSourceFrame {
            return clip.sourceStartFrame
        }

        let scaledOffset = (Double(offset) * clip.playbackRate).rounded()
        guard scaledOffset.isFinite, scaledOffset >= 0, scaledOffset < Double(Int.max) else { return nil }
        let sourceDelta = Int(scaledOffset)
        if clip.reversesPlayback {
            let (sourceFrame, overflow) = clip.sourceStartFrame.subtractingReportingOverflow(sourceDelta)
            guard !overflow, sourceFrame >= 0 else { return nil }
            return sourceFrame
        }

        let (sourceFrame, overflow) = clip.sourceStartFrame.addingReportingOverflow(sourceDelta)
        guard !overflow else { return nil }
        return max(sourceFrame, 0)
    }
}
