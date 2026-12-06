import AVFoundation
import Foundation
import XCTest
@testable import AetherEditor

final class TimelineAudioEffectRendererTests: XCTestCase {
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
        XCTAssertGreaterThan(rendered.length, 0)

        let cachedURL = try await TimelineAudioEffectRenderer.renderSegment(
            sourceURL: sourceURL,
            segment: segment,
            frameRate: 30
        )
        XCTAssertEqual(cachedURL, firstURL)
    }
}
