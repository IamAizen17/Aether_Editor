import XCTest
@testable import AetherEditor

final class TimelineTimeRemapRegressionTests: XCTestCase {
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
        let right = try XCTUnwrap(composition.layers.first(where: { $0.id == rightID }))
        XCTAssertEqual(right.audioSettings?.effects, source.audioSettings?.effects)
        let tracks: [(String, [TimelineKeyframe], [TimelineKeyframe])] = [
            ("opacity", source.keyframes, right.keyframes),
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
            timeRemapInterpolation: .frameBlend, startFrame: 40, durationFrames: 24,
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

        let nested = try XCTUnwrap(TimelineGraphEngine.precompose(
            parent: &parent, selectedLayerIDs: [mediaLayer.id, companion.id], name: "Nested"
        ))
        let nestedMedia = try XCTUnwrap(nested.layers.first(where: { $0.id == mediaLayer.id }))
        XCTAssertEqual(nestedMedia.startFrame, 0)
        XCTAssertEqual(nestedMedia.clips.first?.startFrame, 0)
        XCTAssertEqual(nestedMedia.timeRemapKeyframes?.map(\.frame), [0, 24])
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

