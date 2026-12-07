import Foundation

struct TimelineSourceFrameSample: Equatable {
    let lowerFrame: Int
    let upperFrame: Int
    let blendFraction: Double
}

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
        excluding excludedLayerIDs: Set<UUID> = [],
        soloLayerID: UUID? = nil,
        hiddenLayerID: UUID? = nil
    ) -> [TimelineLayer] {
        composition.layers
            .filter {
                $0.isVisible &&
                !excludedLayerIDs.contains($0.id) &&
                (soloLayerID == nil || $0.id == soloLayerID) &&
                $0.id != hiddenLayerID &&
                frame >= $0.startFrame &&
                frame < $0.endFrame &&
                ($0.clips.isEmpty || $0.clips.contains { frame >= $0.startFrame && frame < $0.endFrame })
            }
            .sorted {
                if $0.trackIndex != $1.trackIndex { return $0.trackIndex < $1.trackIndex }
                return $0.id.uuidString < $1.id.uuidString
            }
    }

    static func sourceFrame(for layer: TimelineLayer, at compositionFrame: Int) -> Int? {
        sourceFrameSample(for: layer, at: compositionFrame)?.lowerFrame
    }

    static func sourceFrameSample(for layer: TimelineLayer, at compositionFrame: Int) -> TimelineSourceFrameSample? {
        let localFrame = compositionFrame - layer.startFrame
        guard localFrame >= 0 else { return nil }

        let clip = layer.clips.first(where: {
            compositionFrame >= $0.startFrame && compositionFrame < $0.endFrame
        })
        if !layer.clips.isEmpty && clip == nil { return nil }

        let baseFrame: Int?
        if let clip {
            baseFrame = clip.sourceFrame(atDestinationOffset: compositionFrame - clip.startFrame)
        } else {
            baseFrame = localFrame
        }
        guard let baseFrame else { return nil }

        guard let remap = layer.timeRemapKeyframes, !remap.isEmpty else {
            return TimelineSourceFrameSample(lowerFrame: baseFrame, upperFrame: baseFrame, blendFraction: 0)
        }

        let evaluated = TimelineGraphEngine.evaluate(
            keyframes: remap,
            property: "timeRemap",
            at: localFrame,
            fallback: [Double(baseFrame)]
        )
        guard let sourceValue = evaluated.first, sourceValue.isFinite, sourceValue > -Double(Int.max - 1), sourceValue < Double(Int.max - 1) else {
            return nil
        }
        let maximumSourceFrame: Int
        if let sourceDurationFrames = clip?.sourceDurationFrames {
            maximumSourceFrame = max(sourceDurationFrames - 1, 0)
        } else {
            maximumSourceFrame = Int.max - 2
        }
        let boundedSourceFrame = min(max(sourceValue, 0), Double(maximumSourceFrame))
        if layer.timeRemapInterpolation == .frameBlend {
            let lower = min(max(Int(floor(boundedSourceFrame)), 0), maximumSourceFrame)
            let upper = min(lower + 1, maximumSourceFrame)
            return TimelineSourceFrameSample(
                lowerFrame: lower,
                upperFrame: upper,
                blendFraction: upper == lower ? 0 : boundedSourceFrame - Double(lower)
            )
        }
        let nearest = min(max(Int((boundedSourceFrame + 1e-7).rounded()), 0), maximumSourceFrame)
        return TimelineSourceFrameSample(lowerFrame: nearest, upperFrame: nearest, blendFraction: 0)
    }
}
