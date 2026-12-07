import XCTest
@testable import AetherEditor

final class TimelineTimeRemapRegressionTests: XCTestCase {
    func testRequiredVisualSourceClassificationPreventsPartialComposites() {
        let videoID = UUID()
        let audioID = UUID()
        let video = MediaAsset(id: videoID, originalName: "Video", relativePath: "Media/video.mov", kind: .video)
        let audio = MediaAsset(id: audioID, originalName: "Audio", relativePath: "Media/audio.m4a", kind: .audio)
        let media = [video, audio]

        func layer(_ source: TimelineLayerSource, mediaID: UUID? = nil) -> TimelineLayer {
            TimelineLayer(
                name: source.rawValue,
                trackIndex: 0,
                source: source,
                sourceMediaID: mediaID,
                startFrame: 0,
                durationFrames: 10
            )
        }

        XCTAssertTrue(TimelineFrameCompositor.requiresVisualSource(for: layer(.media, mediaID: videoID), media: media))
        XCTAssertFalse(TimelineFrameCompositor.requiresVisualSource(for: layer(.media, mediaID: audioID), media: media))
        XCTAssertTrue(TimelineFrameCompositor.requiresVisualSource(for: layer(.media, mediaID: UUID()), media: media))
        XCTAssertTrue(TimelineFrameCompositor.requiresVisualSource(for: layer(.shape), media: media))
        XCTAssertTrue(TimelineFrameCompositor.requiresVisualSource(for: layer(.text), media: media))
        XCTAssertTrue(TimelineFrameCompositor.requiresVisualSource(for: layer(.precomposition), media: media))
        XCTAssertTrue(TimelineFrameCompositor.requiresVisualSource(for: layer(.camera), media: media))
        XCTAssertFalse(TimelineFrameCompositor.requiresVisualSource(for: layer(.null), media: media))
        XCTAssertFalse(TimelineFrameCompositor.requiresVisualSource(for: layer(.group), media: media))
        XCTAssertFalse(TimelineFrameCompositor.requiresVisualSource(for: layer(.adjustment), media: media))
    }

    func testOverlappingLayersRemainActiveInStableTrackOrder() {
        let back = TimelineLayer(
            name: "Back", trackIndex: 0, source: .shape,
            startFrame: 0, durationFrames: 30
        )
        let front = TimelineLayer(
            name: "Front", trackIndex: 4, source: .shape,
            startFrame: 8, durationFrames: 12
        )
        let outside = TimelineLayer(
            name: "Outside", trackIndex: 2, source: .shape,
            startFrame: 21, durationFrames: 5
        )
        let hidden = TimelineLayer(
            name: "Hidden", trackIndex: 1, source: .shape,
            startFrame: 0, durationFrames: 30, isVisible: false
        )
        let composition = TimelineComposition(
            name: "Layer overlap", width: 100, height: 100, frameRate: 30,
            durationFrames: 30, layers: [front, outside, hidden, back]
        )

        let active = TimelineFrameScheduler.activeLayers(in: composition, at: 10)
        XCTAssertEqual(active.map(\.id), [back.id, front.id])
    }

    func testOverlappingMediaLayersResolveIndependentSourceFrames() throws {
        let lowerMediaID = UUID()
        let upperMediaID = UUID()
        let lowerClip = TimelineClip(
            mediaID: lowerMediaID, trackIndex: 0, startFrame: 0,
            sourceStartFrame: 10, durationFrames: 20, sourceDurationFrames: 100
        )
        let upperClip = TimelineClip(
            mediaID: upperMediaID, trackIndex: 1, startFrame: 4,
            sourceStartFrame: 80, durationFrames: 10, sourceDurationFrames: 100
        )
        let lowerLayer = TimelineLayer(
            name: "Lower video", trackIndex: 0, source: .media,
            sourceMediaID: lowerMediaID, clips: [lowerClip],
            startFrame: 0, durationFrames: 20
        )
        let upperLayer = TimelineLayer(
            name: "Upper video", trackIndex: 1, source: .media,
            sourceMediaID: upperMediaID, clips: [upperClip],
            startFrame: 4, durationFrames: 10
        )
        let composition = TimelineComposition(
            name: "Independent source clocks", width: 100, height: 100, frameRate: 30,
            durationFrames: 20, layers: [upperLayer, lowerLayer]
        )

        let active = TimelineFrameScheduler.activeLayers(in: composition, at: 6)
        XCTAssertEqual(active.map(\.id), [lowerLayer.id, upperLayer.id])
        XCTAssertEqual(TimelineFrameScheduler.sourceFrame(for: lowerLayer, at: 6), 16)
        XCTAssertEqual(TimelineFrameScheduler.sourceFrame(for: upperLayer, at: 6), 82)
    }

    func testLayerWithMultipleClipsIsInactiveInsideTimelineGaps() throws {
        let mediaID = UUID()
        let firstClip = TimelineClip(
            mediaID: mediaID, trackIndex: 0, startFrame: 0,
            sourceStartFrame: 12, durationFrames: 5, sourceDurationFrames: 100
        )
        let secondClip = TimelineClip(
            mediaID: mediaID, trackIndex: 0, startFrame: 12,
            sourceStartFrame: 40, durationFrames: 6, sourceDurationFrames: 100
        )
        let segmented = TimelineLayer(
            name: "Segmented video", trackIndex: 0, source: .media,
            sourceMediaID: mediaID, clips: [firstClip, secondClip],
            startFrame: 0, durationFrames: 24
        )
        let overlay = TimelineLayer(
            name: "Overlay", trackIndex: 1, source: .shape,
            startFrame: 0, durationFrames: 24
        )
        let composition = TimelineComposition(
            name: "Clip gaps", width: 100, height: 100, frameRate: 30,
            durationFrames: 24, layers: [segmented, overlay]
        )

        XCTAssertEqual(TimelineFrameScheduler.activeLayers(in: composition, at: 3).map(\.id), [segmented.id, overlay.id])
        XCTAssertEqual(TimelineFrameScheduler.sourceFrame(for: segmented, at: 3), 15)
        XCTAssertEqual(TimelineFrameScheduler.activeLayers(in: composition, at: 8).map(\.id), [overlay.id])
        XCTAssertNil(TimelineFrameScheduler.sourceFrame(for: segmented, at: 8))
        XCTAssertEqual(TimelineFrameScheduler.activeLayers(in: composition, at: 14).map(\.id), [segmented.id, overlay.id])
        XCTAssertEqual(TimelineFrameScheduler.sourceFrame(for: segmented, at: 14), 42)
    }

    func testFrameBlendNeverRequestsPastLastSourceFrame() throws {
        let mediaID = UUID()
        let clip = TimelineClip(
            mediaID: mediaID, trackIndex: 0, startFrame: 5, sourceStartFrame: 0,
            durationFrames: 20, sourceDurationFrames: 30
        )
        let layer = TimelineLayer(
            name: "Boundary Remap", trackIndex: 0, source: .media, sourceMediaID: mediaID,
            clips: [clip],
            timeRemapKeyframes: [
                TimelineKeyframe(frame: 0, property: "timeRemap", values: [-2]),
                TimelineKeyframe(frame: 19, property: "timeRemap", values: [29.5])
            ],
            timeRemapInterpolation: .frameBlend, startFrame: 5, durationFrames: 20
        )

        XCTAssertNil(TimelineFrameScheduler.sourceFrameSample(for: layer, at: 4))
        let belowZero = try XCTUnwrap(TimelineFrameScheduler.sourceFrameSample(for: layer, at: 5))
        XCTAssertEqual(belowZero.lowerFrame, 0)
        XCTAssertEqual(belowZero.upperFrame, 1)
        XCTAssertEqual(belowZero.blendFraction, 0, accuracy: 0.000001)

        let fractionalLast = try XCTUnwrap(TimelineFrameScheduler.sourceFrameSample(for: layer, at: 24))
        XCTAssertEqual(fractionalLast.lowerFrame, 29)
        XCTAssertEqual(fractionalLast.upperFrame, 29)
        XCTAssertEqual(fractionalLast.blendFraction, 0, accuracy: 0.000001)
        XCTAssertNil(TimelineFrameScheduler.sourceFrameSample(for: layer, at: 25))
    }

    func testNonMonotonicRemapEvaluatesSourceFramesWithoutMonotonicAssumptions() throws {
        let mediaID = UUID()
        let clip = TimelineClip(
            mediaID: mediaID, trackIndex: 0, startFrame: 0, sourceStartFrame: 0,
            durationFrames: 12, sourceDurationFrames: 20
        )
        let layer = TimelineLayer(
            name: "Non-Monotonic Remap", trackIndex: 0, source: .media, sourceMediaID: mediaID,
            clips: [clip],
            timeRemapKeyframes: [
                TimelineKeyframe(frame: 0, property: "timeRemap", values: [2]),
                TimelineKeyframe(frame: 5, property: "timeRemap", values: [14]),
                TimelineKeyframe(frame: 10, property: "timeRemap", values: [4])
            ],
            timeRemapInterpolation: .nearest,
            startFrame: 0,
            durationFrames: 12
        )

        XCTAssertEqual(TimelineFrameScheduler.sourceFrame(for: layer, at: 0), 2)
        XCTAssertEqual(TimelineFrameScheduler.sourceFrame(for: layer, at: 5), 14)
        XCTAssertEqual(TimelineFrameScheduler.sourceFrame(for: layer, at: 10), 4)
        XCTAssertEqual(TimelineFrameScheduler.sourceFrame(for: layer, at: 11), 4)
    }

    func testSplitPreservesFractionalBezierEvaluationForLayerLocalTracks() throws {
        let mediaID = UUID()
        let clip = TimelineClip(
            mediaID: mediaID, trackIndex: 0, startFrame: 10, sourceStartFrame: 0,
            durationFrames: 30, sourceDurationFrames: 100
        )
        func curve(_ property: String, from: Double, to: Double) -> [TimelineKeyframe] {
            [
                TimelineKeyframe(frame: 0, property: property, values: [from],
                    easeOutSpeed: [0.4], easeOutInfluence: [0.42]),
                TimelineKeyframe(frame: 30, property: property, values: [to],
                    easeInSpeed: [-0.2], easeInInfluence: [0.31])
            ]
        }
        let source = TimelineLayer(
            name: "Animated", trackIndex: 0, source: .media, sourceMediaID: mediaID,
            clips: [clip],
            keyframes: curve("opacity", from: 0, to: 100),
            timeRemapKeyframes: curve("timeRemap", from: 8, to: 38),
            startFrame: 10, durationFrames: 30,
            effects: [
                TimelineEffect(
                    kind: .brightnessContrast,
                    parameters: ["brightness": 0.1, "contrast": 1],
                    keyframes: curve("brightness", from: 0.1, to: 0.8)
                )
            ],
            audioSettings: TimelineAudioSettings(
                volumeKeyframes: curve("audioVolume", from: 0, to: 1),
                effects: [AudioEffectPackage(kind: .delay, parameters: ["delayTime": 0.3, "feedback": 20])]
            )
        )
        var composition = TimelineComposition(
            name: "Split Regression", width: 100, height: 100, frameRate: 30,
            durationFrames: 60, layers: [source]
        )
        let rightID = try XCTUnwrap(TimelineEngine.splitClipIntoNewLayer(clip.id, at: 23, in: &composition))
        let right: TimelineLayer = try XCTUnwrap(composition.layers.first(where: { $0.id == rightID }))
        XCTAssertEqual(right.audioSettings?.effects, source.audioSettings?.effects)
        let tracks: [(String, [TimelineKeyframe], [TimelineKeyframe])] = [
            ("opacity", source.keyframes, right.keyframes),
            ("brightness", source.effects?.first?.keyframes ?? [], right.effects?.first?.keyframes ?? []),
            ("timeRemap", source.timeRemapKeyframes ?? [], right.timeRemapKeyframes ?? []),
            ("audioVolume", source.audioSettings?.volumeKeyframes ?? [], right.audioSettings?.volumeKeyframes ?? [])
        ]
        for (property, originalKeys, rebasedKeys) in tracks {
            for localFrame in 0...17 {
                let original = TimelineGraphEngine.evaluate(
                    keyframes: originalKeys, property: property, at: localFrame + 13, fallback: [0]
                ).first ?? 0
                let rebased = TimelineGraphEngine.evaluate(
                    keyframes: rebasedKeys, property: property, at: localFrame, fallback: [0]
                ).first ?? 0
                XCTAssertEqual(rebased, original, accuracy: 0.0001, "Track \(property), frame \(localFrame)")
            }
        }
    }

    func testPrecomposePreservesSourceMappingAndLayerLocalTimeRemap() throws {
        let mediaID = UUID()
        let mediaLayer = TimelineLayer(
            name: "Retimed Media", trackIndex: 0, source: .media, sourceMediaID: mediaID,
            clips: [TimelineClip(
                mediaID: mediaID, trackIndex: 0, startFrame: 40, sourceStartFrame: 3,
                durationFrames: 24, sourceDurationFrames: 80
            )],
            timeRemapKeyframes: [
                TimelineKeyframe(frame: 0, property: "timeRemap", values: [3]),
                TimelineKeyframe(frame: 24, property: "timeRemap", values: [30],
                    easeInSpeed: [0], easeInInfluence: [0.35])
            ],
            timeRemapInterpolation: .frameBlend,
            startFrame: 40, durationFrames: 24,
            effects: [
                TimelineEffect(
                    kind: .brightnessContrast,
                    parameters: ["brightness": 0.2, "contrast": 1],
                    keyframes: [
                        TimelineKeyframe(frame: 0, property: "brightness", values: [0.2]),
                        TimelineKeyframe(frame: 24, property: "brightness", values: [0.9])
                    ]
                )
            ],
            audioSettings: TimelineAudioSettings(
                volumeKeyframes: [
                    TimelineKeyframe(frame: 0, property: "audioVolume", values: [1]),
                    TimelineKeyframe(frame: 24, property: "audioVolume", values: [0.5])
                ],
                effects: [AudioEffectPackage(kind: .reverb, parameters: ["preset": 3, "wetDryMix": 40])]
            )
        )
        let companion = TimelineLayer(name: "Companion", trackIndex: 1, source: .shape,
            startFrame: 44, durationFrames: 20)
        var parent = TimelineComposition(name: "Parent", width: 100, height: 100,
            frameRate: 30, durationFrames: 100, layers: [mediaLayer, companion])

        let nested: TimelineComposition = try XCTUnwrap(TimelineGraphEngine.precompose(
            parent: &parent, selectedLayerIDs: [mediaLayer.id, companion.id], name: "Nested"
        ))
        let nestedMedia: TimelineLayer = try XCTUnwrap(nested.layers.first(where: { $0.id == mediaLayer.id }))
        XCTAssertEqual(nestedMedia.startFrame, 0)
        XCTAssertEqual(nestedMedia.clips.first?.startFrame, 0)
        XCTAssertEqual(nestedMedia.timeRemapKeyframes?.map(\.frame), [0, 24])
        XCTAssertEqual(nestedMedia.effects?.first?.keyframes?.map(\.frame), [0, 24])
        XCTAssertEqual(nestedMedia.audioSettings?.effects, mediaLayer.audioSettings?.effects)
        XCTAssertEqual(nestedMedia.audioSettings?.volumeKeyframes?.map(\.frame), [0, 24])

        for parentFrame in 40...63 {
            let nestedFrame = parentFrame - 40
            let before = TimelineFrameScheduler.sourceFrameSample(for: mediaLayer, at: parentFrame)
            let after = TimelineFrameScheduler.sourceFrameSample(for: nestedMedia, at: nestedFrame)
            XCTAssertEqual(after?.lowerFrame, before?.lowerFrame)
            XCTAssertEqual(after?.upperFrame, before?.upperFrame)
            XCTAssertEqual(after?.blendFraction ?? -1, before?.blendFraction ?? -2, accuracy: 0.000001)
        }
    }
}

