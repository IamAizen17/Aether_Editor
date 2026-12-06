import AVFoundation
import Foundation

enum TimelineAudioEffectRenderError: LocalizedError {
    case cacheDirectoryUnavailable
    case sourceRangeUnavailable
    case engineStartFailed(String)
    case renderProducedNoAudio
    case renderTimedOut
    case renderFailed

    var errorDescription: String? {
        switch self {
        case .cacheDirectoryUnavailable:
            return "The audio effect cache directory is unavailable."
        case .sourceRangeUnavailable:
            return "The selected source audio range is unavailable."
        case .engineStartFailed(let message):
            return "The audio effect engine could not start: \(message)"
        case .renderProducedNoAudio:
            return "The audio effect renderer produced no audio frames."
        case .renderTimedOut:
            return "The audio effect renderer could not advance its offline audio graph."
        case .renderFailed:
            return "The audio effect renderer reported an Audio Unit processing error."
        }
    }
}

enum TimelineAudioEffectRenderer {
    static func renderSegment(
        sourceURL: URL,
        segment: TimelineAudioSegment,
        frameRate: Int
    ) async throws -> URL {
        let fileManager = FileManager.default
        guard let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            throw TimelineAudioEffectRenderError.cacheDirectoryUnavailable
        }
        let directory = caches.appendingPathComponent("AetherAudioEffects", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let attributes = try? fileManager.attributesOfItem(atPath: sourceURL.path)
        let sourceSize = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        let modifiedAt = (attributes?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let sourceIdentity = "\(sourceURL.path)|\(sourceSize)|\(modifiedAt)"
        let sourceHash = hash(sourceIdentity)
        let extractedURL = directory.appendingPathComponent("source-\(sourceHash).m4a")
        let extractedIsValid = fileManager.fileExists(atPath: extractedURL.path)
            && ((try? fileManager.attributesOfItem(atPath: extractedURL.path)[.size] as? NSNumber)?.intValue ?? 0) > 0
        if !extractedIsValid {
            try? fileManager.removeItem(at: extractedURL)
            do {
                try await AudioExtractionService().extractAudio(from: sourceURL, to: extractedURL)
            } catch {
                try? fileManager.removeItem(at: extractedURL)
                throw error
            }
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let effectData = try encoder.encode(segment.effects)
        let keyframeData = try encoder.encode(segment.volumeKeyframes)
        let renderIdentity = [
            sourceIdentity,
            segment.id.uuidString,
            String(segment.sourceStartFrame),
            String(segment.sourceDurationFrames),
            String(segment.destinationStartFrame),
            String(segment.durationFrames),
            String(segment.playbackRate),
            String(segment.volume),
            String(segment.isMuted),
            String(segment.fadeInFrames),
            String(segment.fadeOutFrames),
            String(frameRate),
            "audio-effect-renderer-v3",
            String(data: effectData, encoding: .utf8) ?? "",
            String(data: keyframeData, encoding: .utf8) ?? ""
        ].joined(separator: "|")
        let outputURL = directory.appendingPathComponent("processed-\(hash(renderIdentity)).caf")
        if fileManager.fileExists(atPath: outputURL.path),
           ((try? fileManager.attributesOfItem(atPath: outputURL.path)[.size] as? NSNumber)?.intValue ?? 0) > 0 {
            return outputURL
        }

        do {
            try await Task.detached(priority: .userInitiated) {
                try Self.render(
                    extractedURL: extractedURL,
                    outputURL: outputURL,
                    segment: segment,
                    frameRate: TimelineTimebase.normalizedFrameRate(frameRate)
                )
            }.value
        } catch {
            try? fileManager.removeItem(at: outputURL)
            throw error
        }
        return outputURL
    }

    static func outputFrameCount(
        sourceFrameCount: Int64,
        sourceSampleRate: Double,
        outputSampleRate: Double,
        playbackRate: Double
    ) throws -> Int {
        guard sourceFrameCount > 0, sourceSampleRate.isFinite, sourceSampleRate > 0,
              outputSampleRate.isFinite, outputSampleRate > 0,
              playbackRate.isFinite, playbackRate > 0 else {
            throw TimelineAudioEffectRenderError.sourceRangeUnavailable
        }
        let outputCount = ceil(Double(sourceFrameCount) * outputSampleRate / sourceSampleRate / playbackRate)
        guard outputCount.isFinite, outputCount >= 1, outputCount < Double(Int.max) else {
            throw TimelineAudioEffectRenderError.sourceRangeUnavailable
        }
        return Int(outputCount)
    }

    private static func render(
        extractedURL: URL,
        outputURL: URL,
        segment: TimelineAudioSegment,
        frameRate: Int
    ) throws {
        let sourceFile = try AVAudioFile(forReading: extractedURL)
        let inputFormat = sourceFile.processingFormat
        let sampleRate = inputFormat.sampleRate
        guard sampleRate.isFinite, sampleRate > 0, sourceFile.length > 0 else {
            throw TimelineAudioEffectRenderError.sourceRangeUnavailable
        }

        let startSeconds = Double(max(segment.sourceStartFrame, 0)) / Double(frameRate)
        let durationSeconds = Double(max(segment.sourceDurationFrames, 0)) / Double(frameRate)
        let startFrame = AVAudioFramePosition((startSeconds * sampleRate).rounded(.down))
        guard startFrame >= 0, startFrame < sourceFile.length else {
            throw TimelineAudioEffectRenderError.sourceRangeUnavailable
        }
        let requestedCount = max(Int64((durationSeconds * sampleRate).rounded(.up)), 1)
        let availableCount = sourceFile.length - startFrame
        let sourceCount = AVAudioFrameCount(min(min(requestedCount, availableCount), Int64(UInt32.max)))
        guard sourceCount > 0 else { throw TimelineAudioEffectRenderError.sourceRangeUnavailable }

        let playbackRate = min(max(segment.playbackRate.isFinite ? segment.playbackRate : 1, 0.05), 16)
        let outputFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 48_000,
            channels: 2,
            interleaved: false
        )!
        // Preserve the segment's timeline duration rather than the decoded packet
        // duration. Lossy source containers can omit encoder priming/padding frames;
        // the renderer pads that shortfall so preview and export stay frame-aligned.
        let outputFrameCount = try Self.outputFrameCount(
            sourceFrameCount: requestedCount,
            sourceSampleRate: sampleRate,
            outputSampleRate: outputFormat.sampleRate,
            playbackRate: playbackRate
        )
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)

        var effectSource: AVAudioNode = player
        if abs(playbackRate - 1) > 0.0001 {
            let timePitch = AVAudioUnitTimePitch()
            timePitch.rate = Float(playbackRate)
            engine.attach(timePitch)
            engine.connect(player, to: timePitch, format: inputFormat)
            effectSource = timePitch
        }
        TimelineAudioEffectGraph.connectLayer(
            source: effectSource,
            effects: segment.effects,
            engine: engine,
            format: outputFormat
        )

        do {
            try engine.enableManualRenderingMode(
                .offline,
                format: outputFormat,
                maximumFrameCount: 2_048
            )
            engine.prepare()
            try engine.start()
        } catch {
            throw TimelineAudioEffectRenderError.engineStartFailed(error.localizedDescription)
        }

        try? FileManager.default.removeItem(at: outputURL)
        let outputFile = try AVAudioFile(
            forWriting: outputURL,
            settings: outputFormat.settings,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        player.scheduleSegment(
            sourceFile,
            startingFrame: startFrame,
            frameCount: sourceCount,
            at: nil
        )
        player.play()
        defer {
            player.stop()
            engine.stop()
        }

        var renderedFrames = 0
        var contextRetries = 0
        renderLoop: while renderedFrames < outputFrameCount {
            let request = AVAudioFrameCount(min(2_048, outputFrameCount - renderedFrames))
            guard let buffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: request) else {
                throw TimelineAudioEffectRenderError.renderProducedNoAudio
            }
            let status = try engine.renderOffline(request, to: buffer)
            switch status {
            case .success:
                let count = Int(buffer.frameLength)
                guard count > 0 else { break renderLoop }
                applyAutomation(
                    to: buffer,
                    firstOutputSample: renderedFrames,
                    segment: segment,
                    frameRate: frameRate,
                    sampleRate: outputFormat.sampleRate
                )
                try outputFile.write(from: buffer)
                renderedFrames += count
                contextRetries = 0
            case .cannotDoInCurrentContext:
                contextRetries += 1
                if contextRetries > 100 {
                    throw TimelineAudioEffectRenderError.renderTimedOut
                }
                Thread.sleep(forTimeInterval: 0.001)
            case .insufficientDataFromInputNode:
                break renderLoop
            case .error:
                throw TimelineAudioEffectRenderError.renderFailed
            @unknown default:
                throw TimelineAudioEffectRenderError.renderFailed
            }
        }

        guard outputFile.length > 0 else {
            try? FileManager.default.removeItem(at: outputURL)
            throw TimelineAudioEffectRenderError.renderProducedNoAudio
        }
        var missingFrames = Int64(outputFrameCount) - outputFile.length
        guard missingFrames >= 0 else {
            try? FileManager.default.removeItem(at: outputURL)
            throw TimelineAudioEffectRenderError.renderFailed
        }
        while missingFrames > 0 {
            let frameCount = Int(min(missingFrames, 2_048))
            guard let silenceBuffer = AVAudioPCMBuffer(
                pcmFormat: outputFormat,
                frameCapacity: AVAudioFrameCount(frameCount)
            ), let channels = silenceBuffer.floatChannelData else {
                try? FileManager.default.removeItem(at: outputURL)
                throw TimelineAudioEffectRenderError.renderProducedNoAudio
            }
            silenceBuffer.frameLength = AVAudioFrameCount(frameCount)
            for channel in 0..<Int(outputFormat.channelCount) {
                for frame in 0..<frameCount {
                    channels[channel][frame] = 0
                }
            }
            try outputFile.write(from: silenceBuffer)
            missingFrames -= Int64(frameCount)
        }
        guard outputFile.length == Int64(outputFrameCount) else {
            try? FileManager.default.removeItem(at: outputURL)
            throw TimelineAudioEffectRenderError.renderFailed
        }
    }

    private static func applyAutomation(
        to buffer: AVAudioPCMBuffer,
        firstOutputSample: Int,
        segment: TimelineAudioSegment,
        frameRate: Int,
        sampleRate: Double
    ) {
        guard let channels = buffer.floatChannelData else { return }
        let channelCount = Int(buffer.format.channelCount)
        let frameCount = Int(buffer.frameLength)
        let startFrame = Double(segment.destinationStartFrame)
        let endFrame = startFrame + Double(max(segment.durationFrames, 1))
        let fadeInFrames = Double(max(segment.fadeInFrames, 0))
        let fadeOutFrames = Double(max(segment.fadeOutFrames, 0))
        let automation = TimelineGraphEngine.makeEvaluator(
            keyframes: segment.volumeKeyframes,
            property: "audioVolume",
            fallback: [segment.volume]
        )
        for sample in 0..<frameCount {
            let compositionFrame = startFrame + Double(firstOutputSample + sample) * Double(frameRate) / sampleRate
            let evaluated = automation.value(at: compositionFrame).first ?? segment.volume
            let animated = evaluated.isFinite ? evaluated : segment.volume
            let fadeIn = fadeInFrames > 0 ? min(max((compositionFrame - startFrame) / fadeInFrames, 0), 1) : 1
            let fadeOut = fadeOutFrames > 0 ? min(max((endFrame - compositionFrame) / fadeOutFrames, 0), 1) : 1
            let rawGain = segment.isMuted ? 0 : animated * fadeIn * fadeOut
            let gain = Float(rawGain.isFinite ? min(max(rawGain, 0), 4) : 0)
            for channel in 0..<channelCount { channels[channel][sample] *= gain }
        }
    }

    private static func hash(_ value: String) -> String {
        var result: UInt64 = 14_695_981_039_346_656_037
        for byte in value.utf8 {
            result ^= UInt64(byte)
            result = result &* 1_099_511_628_211
        }
        return String(result, radix: 16)
    }
}
