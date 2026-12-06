import AVFoundation
import Foundation
import XCTest
@testable import AetherEditor

final class TimelineAudioEffectRendererTests: XCTestCase {
    func testOutputFrameCountConvertsSampleRatesAndPlaybackRate() throws {
        XCTAssertEqual(try TimelineAudioEffectRenderer.outputFrameCount(
            sourceFrameCount: 44_100, sourceSampleRate: 44_100,
            outputSampleRate: 48_000, playbackRate: 1
        ), 48_000)
        XCTAssertEqual(try TimelineAudioEffectRenderer.outputFrameCount(
            sourceFrameCount: 44_100, sourceSampleRate: 44_100,
            outputSampleRate: 48_000, playbackRate: 2
        ), 24_000)
        XCTAssertEqual(try TimelineAudioEffectRenderer.outputFrameCount(
            sourceFrameCount: 44_100, sourceSampleRate: 44_100,
            outputSampleRate: 48_000, playbackRate: 0.5
        ), 96_000)
        XCTAssertThrowsError(try TimelineAudioEffectRenderer.outputFrameCount(
            sourceFrameCount: 0, sourceSampleRate: 44_100,
            outputSampleRate: 48_000, playbackRate: 1
        ))
    }

    func testParametricEQChangesRenderedSignalAndUsesDistinctEffectCache() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AetherAudioEQ-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let sourceURL = root.appendingPathComponent("tone.caf")
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000)!
        buffer.frameLength = 48_000
        let channels = try XCTUnwrap(buffer.floatChannelData)
        for frame in 0..<Int(buffer.frameLength) {
            let sample = Float(sin(Double(frame) * 2 * .pi * 440 / 48_000) * 0.2)
            channels[0][frame] = sample
            channels[1][frame] = sample
        }
        let sourceFile = try AVAudioFile(forWriting: sourceURL, settings: format.settings)
        try sourceFile.write(from: buffer)

        let base = TimelineAudioSegment(
            id: UUID(),
            layerID: UUID(),
            mediaID: UUID(),
            trackIndex: 0,
            sourceStartFrame: 0,
            destinationStartFrame: 0,
            durationFrames: 30,
            sourceDurationFrames: 30,
            playbackRate: 1,
            volume: 1,
            isMuted: false,
            fadeInFrames: 0,
            fadeOutFrames: 0,
            volumeKeyframes: [],
            effects: []
        )
        let dryURL = try await TimelineAudioEffectRenderer.renderSegment(
            sourceURL: sourceURL,
            segment: base,
            frameRate: 30
        )
        let equalized = TimelineAudioSegment(
            id: UUID(),
            layerID: base.layerID,
            mediaID: base.mediaID,
            trackIndex: base.trackIndex,
            sourceStartFrame: base.sourceStartFrame,
            destinationStartFrame: base.destinationStartFrame,
            durationFrames: base.durationFrames,
            sourceDurationFrames: base.sourceDurationFrames,
            playbackRate: base.playbackRate,
            volume: base.volume,
            isMuted: base.isMuted,
            fadeInFrames: base.fadeInFrames,
            fadeOutFrames: base.fadeOutFrames,
            volumeKeyframes: base.volumeKeyframes,
            effects: [
                AudioEffectPackage(
                    kind: .parametricEQ,
                    parameters: [
                        "band1Enabled": 1,
                        "band1Frequency": 440,
                        "band1Bandwidth": 1,
                        "band1BoostCut": -24,
                        "band2Enabled": 0,
                        "band3Enabled": 0
                    ]
                )
            ]
        )
        let effectedURL = try await TimelineAudioEffectRenderer.renderSegment(
            sourceURL: sourceURL,
            segment: equalized,
            frameRate: 30
        )
        XCTAssertNotEqual(dryURL, effectedURL)

        func rms(_ url: URL) throws -> Double {
            let file = try AVAudioFile(forReading: url)
            let capacity = AVAudioFrameCount(min(file.length, 48_000))
            let samples = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: capacity)!
            try file.read(into: samples, frameCount: capacity)
            let channelData = try XCTUnwrap(samples.floatChannelData)
            let count = Int(samples.frameLength)
            let channels = Int(samples.format.channelCount)
            var sum = 0.0
            for channel in 0..<channels {
                for frame in 0..<count {
                    let value = Double(channelData[channel][frame])
                    sum += value * value
                }
            }
            return sqrt(sum / Double(max(count * channels, 1)))
        }

        let dryRMS = try rms(dryURL)
        let effectedRMS = try rms(effectedURL)
        XCTAssertGreaterThan(dryRMS, 0.01)
        XCTAssertLessThan(effectedRMS, dryRMS * 0.8)
    }

    func testAudioUnitEffectRendererProducesCachedPCMForPreviewAndExport() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AetherAudioEffects-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let sourceURL = root.appendingPathComponent("source.caf")
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000)!
        buffer.frameLength = 48_000
        let channels = try XCTUnwrap(buffer.floatChannelData)
        for frame in 0..<Int(buffer.frameLength) {
            let sample = Float(sin(Double(frame) * 2 * .pi * 440 / 48_000) * 0.2)
            channels[0][frame] = sample
            channels[1][frame] = sample
        }
        do {
            let sourceFile = try AVAudioFile(forWriting: sourceURL, settings: format.settings)
            try sourceFile.write(from: buffer)
        }

        let mediaID = UUID()
        let segment = TimelineAudioSegment(
            id: UUID(),
            layerID: UUID(),
            mediaID: mediaID,
            trackIndex: 0,
            sourceStartFrame: 0,
            destinationStartFrame: 0,
            durationFrames: 30,
            sourceDurationFrames: 30,
            playbackRate: 1,
            volume: 0.75,
            isMuted: false,
            fadeInFrames: 0,
            fadeOutFrames: 0,
            volumeKeyframes: [],
            effects: [
                AudioEffectPackage(
                    kind: .reverb,
                    parameters: ["preset": 3, "wetDryMix": 55]
                )
            ]
        )

        let firstURL = try await TimelineAudioEffectRenderer.renderSegment(
            sourceURL: sourceURL,
            segment: segment,
            frameRate: 30
        )
        let rendered = try AVAudioFile(forReading: firstURL)
        XCTAssertEqual(rendered.length, 48_000, "One second of rendered audio must retain its full 48 kHz frame count.")

        let cachedURL = try await TimelineAudioEffectRenderer.renderSegment(
            sourceURL: sourceURL,
            segment: segment,
            frameRate: 30
        )
        XCTAssertEqual(cachedURL, firstURL)
    }
}
