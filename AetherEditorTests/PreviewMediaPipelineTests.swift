import AVFoundation
import CoreImage
import CoreVideo
import Foundation
import UIKit
import XCTest
@testable import AetherEditor

final class PreviewMediaPipelineTests: XCTestCase {
    @MainActor
    func testClosingProjectPreservesDiskBackedMediaFrames() async throws {
        let cache = PreviewFrameCache()
        let projectID = UUID()
        let mediaID = UUID()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { context in
            UIColor.red.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
        }

        await cache.cacheMediaFrame(
            image,
            projectID: projectID,
            mediaID: mediaID,
            frame: 7,
            renderSize: CGSize(width: 24, height: 24),
            persistToDisk: true
        )
        await cache.waitForPendingDiskWrites(projectID: projectID)
        cache.close(projectID: projectID)
        XCTAssertNil(cache.cachedMediaFrame(
            projectID: projectID,
            mediaID: mediaID,
            sourceFrame: 7,
            renderSize: CGSize(width: 24, height: 24)
        ), "Closing a project must clear its transient memory cache.")

        let restored = await cache.image(
            projectID: projectID,
            mediaID: mediaID,
            sourceFrame: 7,
            renderSize: CGSize(width: 24, height: 24)
        )
        XCTAssertNotNil(restored)
    }

    func testAutoPreviewQualityDropsAfterShortOverloadWindow() {
        let controller = PreviewQualityController()
        let initial = controller.dimension()
        for _ in 0..<12 {
            controller.record(renderDuration: 0.05, frameRate: 60)
        }
        if initial > 270 {
            XCTAssertLessThan(controller.dimension(), initial)
        } else {
            XCTAssertEqual(controller.dimension(), initial)
        }
    }

    func testAutoPreviewQualityDoesNotLoseOverloadSignalToOccasionalFastFrames() {
        let controller = PreviewQualityController()
        let initial = controller.dimension()
        for index in 0..<32 {
            controller.record(renderDuration: index.isMultiple(of: 4) ? 0.002 : 0.05, frameRate: 30)
        }
        if initial > 270 {
            XCTAssertLessThan(controller.dimension(), initial)
        } else {
            XCTAssertEqual(controller.dimension(), initial)
        }
    }

    func testSixteenthQualityUsesDistinctCacheVariantDimensions() throws {
        var project = EditorProject.make(name: "Preview Cache Identity")
        let composition = try XCTUnwrap(project.compositions.first)

        project.previewSettings.quality = "1/16"
        let sixteenth = TimelineFrameCompositor.cacheVariant(for: composition, project: project)

        project.previewSettings.quality = "Eighth"
        let eighth = TimelineFrameCompositor.cacheVariant(for: composition, project: project)

        XCTAssertNotEqual(sixteenth, eighth)
        let longestEdge = max(CGFloat(composition.width), CGFloat(composition.height))
        let expectedWidth = max(Int(CGFloat(composition.width) * min(1, 67.5 / longestEdge)), 1)
        let expectedHeight = max(Int(CGFloat(composition.height) * min(1, 67.5 / longestEdge)), 1)
        XCTAssertTrue(sixteenth.hasPrefix("w\(expectedWidth)-h\(expectedHeight)"))
    }

    @MainActor
    func testDiskCacheSettingDisablesPersistenceButKeepsMemoryFrames() async throws {
        let cache = PreviewFrameCache()
        let projectID = UUID()
        let compositionID = UUID()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { context in
            UIColor.blue.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
        }

        cache.configure(projectID: projectID, diskCacheEnabled: false)
        await cache.cachePrecompositionFrame(image, projectID: projectID, compositionID: compositionID,
            revision: 1, frame: 3, cacheVariant: "disk-toggle-test", persistToDisk: true)
        XCTAssertNotNil(cache.cachedPrecompositionFrame(projectID: projectID, compositionID: compositionID,
            revision: 1, frame: 3, cacheVariant: "disk-toggle-test"))

        cache.close(projectID: projectID)
        cache.configure(projectID: projectID, diskCacheEnabled: false)
        let disabledDiskRead = await cache.precompositionFrame(projectID: projectID, compositionID: compositionID,
            revision: 1, frame: 3, cacheVariant: "disk-toggle-test")
        XCTAssertNil(disabledDiskRead)

        cache.setDiskCacheEnabled(true)
        await cache.cachePrecompositionFrame(image, projectID: projectID, compositionID: compositionID,
            revision: 1, frame: 3, cacheVariant: "disk-toggle-test", persistToDisk: true)
        await cache.waitForPendingDiskWrites(projectID: projectID)
        cache.close(projectID: projectID)
        cache.configure(projectID: projectID, diskCacheEnabled: true)
        let restoredDiskFrame = await cache.precompositionFrame(projectID: projectID, compositionID: compositionID,
            revision: 1, frame: 3, cacheVariant: "disk-toggle-test")
        XCTAssertNotNil(restoredDiskFrame)
    }

    @MainActor
    func testCompositionPreviewFrameStoreRejectsOutOfOrderFrames() {
        let store = CompositionPreviewFrameStore()
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4))
        let first = renderer.image { UIColor.red.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 4, height: 4)) }
        let second = renderer.image { UIColor.blue.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 4, height: 4)) }

        store.publish(second, frameIndex: 2, identityKey: "composition-a", sequence: 2)
        store.publish(first, frameIndex: 1, identityKey: "composition-a", sequence: 1)

        XCTAssertEqual(store.frame?.frameIndex, 2)
        XCTAssertEqual(store.frame?.sequence, 2)
        XCTAssertEqual(store.frame?.identityKey, "composition-a")
    }

    @MainActor
    func testDiskCacheToggleRebuildsNearestFrameIndex() async throws {
        let cache = PreviewFrameCache()
        let projectID = UUID()
        let compositionID = UUID()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { context in
            UIColor.cyan.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
        }

        cache.configure(projectID: projectID, diskCacheEnabled: true)
        await cache.cachePrecompositionFrame(
            image,
            projectID: projectID,
            compositionID: compositionID,
            revision: 1,
            frame: 7,
            cacheVariant: "nearest-toggle-test",
            persistToDisk: true
        )
        await cache.waitForPendingDiskWrites(projectID: projectID)
        cache.close(projectID: projectID)

        cache.configure(projectID: projectID, diskCacheEnabled: true)
        let diskFrame = await cache.nearestPrecompositionFrame(
            projectID: projectID,
            compositionID: compositionID,
            revision: 1,
            atOrBefore: 7,
            cacheVariant: "nearest-toggle-test"
        )
        XCTAssertEqual(diskFrame?.frame, 7)

        cache.clearMemory()
        cache.setDiskCacheEnabled(false)
        let disabledFrame = await cache.nearestPrecompositionFrame(
            projectID: projectID,
            compositionID: compositionID,
            revision: 1,
            atOrBefore: 7,
            cacheVariant: "nearest-toggle-test"
        )
        XCTAssertNil(disabledFrame)

        cache.setDiskCacheEnabled(true)
        let restoredFrame = await cache.nearestPrecompositionFrame(
            projectID: projectID,
            compositionID: compositionID,
            revision: 1,
            atOrBefore: 7,
            cacheVariant: "nearest-toggle-test"
        )
        XCTAssertEqual(restoredFrame?.frame, 7)
    }

    func testPreviewQualityMapsSixteenthToTheRequestedResolution() {
        XCTAssertEqual(TimelineFrameCompositor.previewDimension(for: "1/16", autoDimension: 540), 67.5)
        XCTAssertEqual(TimelineFrameCompositor.previewDimension(for: "Eighth", autoDimension: 540), 135)
        XCTAssertEqual(TimelineFrameCompositor.previewDimension(for: "Auto", autoDimension: 540), 540)
    }

    func testProxyEligibilityIncludes1080pAndHighBitrateSources() {
        XCTAssertTrue(PreviewProxyService.shouldGenerate(width: 1920, height: 1080, estimatedBitrate: 8_000_000))
        XCTAssertTrue(PreviewProxyService.shouldGenerate(width: 1080, height: 1920, estimatedBitrate: 8_000_000))
        XCTAssertTrue(PreviewProxyService.shouldGenerate(width: 1280, height: 720, estimatedBitrate: 20_000_000))
        XCTAssertFalse(PreviewProxyService.shouldGenerate(width: 1280, height: 720, estimatedBitrate: 19_999_999))
    }
    func testPreviewProxyIsUsedOnlyWhenItCanMatchRequestedPreviewResolution() {
        let settings = EditorPreviewSettings(quality: "Half", useVideoProxies: true)
        XCTAssertFalse(TimelineFrameCompositor.shouldUsePreviewProxy(enabled: true, settings: settings, renderSize: CGSize(width: 1_080, height: 608)))
        XCTAssertTrue(TimelineFrameCompositor.shouldUsePreviewProxy(enabled: true, settings: settings, renderSize: CGSize(width: 960, height: 540)))
        XCTAssertTrue(TimelineFrameCompositor.shouldUsePreviewProxy(enabled: true, settings: settings, renderSize: CGSize(width: 540, height: 960)))
        XCTAssertFalse(TimelineFrameCompositor.shouldUsePreviewProxy(enabled: false, settings: settings, renderSize: CGSize(width: 540, height: 960)))
        XCTAssertFalse(TimelineFrameCompositor.shouldUsePreviewProxy(enabled: true, settings: EditorPreviewSettings(quality: "Half", useVideoProxies: false), renderSize: CGSize(width: 540, height: 960)))
    }

    func testProxyToggleDefaultsOnAndMigratesLegacySettings() throws {
        XCTAssertTrue(EditorPreviewSettings().useVideoProxies)
        let legacy = Data(#"{"quality":"Half"}"#.utf8)
        XCTAssertTrue(try JSONDecoder().decode(EditorPreviewSettings.self, from: legacy).useVideoProxies)
    }
    func testProxySelectionFallsBackAndExportKeepsOriginal() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = ProjectRepository(rootDirectory: root), projectID = UUID()
        let mediaDir = try repository.mediaDirectory(for: projectID)
        let original = mediaDir.appendingPathComponent("source.mov")
        try Data([1,2,3]).write(to: original)
        var media = MediaAsset(originalName: "Source.mov", relativePath: "Media/source.mov", kind: .video)
        XCTAssertEqual(try repository.previewMediaURL(for: media, projectID: projectID, useProxy: true), original)
        let proxy = try repository.previewProxyDestinationURL(for: media, projectID: projectID)
        try Data([4,5,6]).write(to: proxy)
        media.previewProxyPath = "Proxies/\(media.id.uuidString).mp4"
        XCTAssertEqual(try repository.previewMediaURL(for: media, projectID: projectID, useProxy: true), proxy)
        XCTAssertEqual(try repository.previewMediaURL(for: media, projectID: projectID, useProxy: false), original)
        XCTAssertEqual(try repository.mediaURL(for: media, projectID: projectID), original)
    }
    func testFullPreviewQualityNeverUsesReducedResolutionProxy() {
        var settings = EditorPreviewSettings()
        settings.useVideoProxies = true
        settings.quality = "Full"
        XCTAssertFalse(TimelineFrameCompositor.shouldUsePreviewProxy(
            enabled: true,
            settings: settings,
            renderSize: CGSize(width: 540, height: 960)
        ))

        settings.quality = "Half"
        XCTAssertTrue(TimelineFrameCompositor.shouldUsePreviewProxy(
            enabled: true,
            settings: settings,
            renderSize: CGSize(width: 540, height: 960)
        ))
        settings.quality = "Auto"
        XCTAssertTrue(TimelineFrameCompositor.shouldUsePreviewProxy(
            enabled: true,
            settings: settings,
            renderSize: CGSize(width: 540, height: 960)
        ))
        settings.useVideoProxies = false
        XCTAssertFalse(TimelineFrameCompositor.shouldUsePreviewProxy(
            enabled: true,
            settings: settings,
            renderSize: CGSize(width: 540, height: 960)
        ))
    }

    func testDecoderReusesRecentDecodedFramesForBackwardScrubbing() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AetherBackwardScrub-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let videoURL = root.appendingPathComponent("sequential-source.mp4")
        let writer = try AVAssetWriter(outputURL: videoURL, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: 32,
            AVVideoHeightKey: 32,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 500_000]
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 32,
                kCVPixelBufferHeightKey as String: 32,
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
            ]
        )
        XCTAssertTrue(writer.canAdd(input))
        writer.add(input)
        XCTAssertTrue(writer.startWriting(), writer.error?.localizedDescription ?? "Writer failed to start.")
        writer.startSession(atSourceTime: .zero)
        let pool = try XCTUnwrap(adaptor.pixelBufferPool)
        let sourceImages: [CGImage] = try (0..<4).map { frame in
            let color = [UIColor.red, .green, .blue, .yellow][frame]
            let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { context in
                color.setFill()
                context.cgContext.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
            }
            return try XCTUnwrap(image.cgImage)
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let queue = DispatchQueue(label: "AetherBackwardScrubFixtureWriter")
            var frameIndex = 0
            var finished = false
            input.requestMediaDataWhenReady(on: queue) {
                guard !finished else { return }
                while input.isReadyForMoreMediaData && frameIndex < sourceImages.count {
                    var optionalBuffer: CVPixelBuffer?
                    let status = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &optionalBuffer)
                    guard status == kCVReturnSuccess, let buffer = optionalBuffer else {
                        finished = true
                        writer.cancelWriting()
                        continuation.resume(throwing: NSError(domain: "AetherBackwardScrubFixture", code: Int(status)))
                        return
                    }
                    do {
                        try CompositionPixelBufferConverter.draw(sourceImages[frameIndex], into: buffer)
                    } catch {
                        finished = true
                        writer.cancelWriting()
                        continuation.resume(throwing: error)
                        return
                    }
                    let timestamp = CMTime(value: Int64(frameIndex), timescale: 1)
                    guard adaptor.append(buffer, withPresentationTime: timestamp) else {
                        finished = true
                        writer.cancelWriting()
                        continuation.resume(throwing: writer.error ?? NSError(domain: "AetherBackwardScrubFixture", code: 2))
                        return
                    }
                    frameIndex += 1
                }

                if frameIndex == sourceImages.count {
                    finished = true
                    input.markAsFinished()
                    writer.finishWriting {
                        if writer.status == .completed {
                            continuation.resume(returning: ())
                        } else {
                            continuation.resume(throwing: writer.error ?? NSError(domain: "AetherBackwardScrubFixture", code: 3))
                        }
                    }
                }
            }
        }
        XCTAssertEqual(writer.status, .completed, writer.error?.localizedDescription ?? "Writer failed.")

        let decoder = PreviewVideoFrameDecoder()
        for frame in 0..<3 {
            let image = await decoder.image(
                at: videoURL,
                frame: frame,
                frameRate: 1,
                maximumSize: CGSize(width: 32, height: 32)
            )
            XCTAssertNotNil(image, "Expected decoded frame \(frame)")
        }

        let hitsBeforeBackwardSeek = await decoder.decodedFrameCacheHitCount
        let backwardFrame = await decoder.image(
            at: videoURL,
            frame: 1,
            frameRate: 1,
            maximumSize: CGSize(width: 32, height: 32)
        )
        let hitsAfterBackwardSeek = await decoder.decodedFrameCacheHitCount

        XCTAssertNotNil(backwardFrame)
        XCTAssertEqual(hitsAfterBackwardSeek, hitsBeforeBackwardSeek + 1)
    }

    func testNV12DecoderMatchesPreferredTransformImageGenerator() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AetherSourceOrientation-\\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let imageFormat = UIGraphicsImageRendererFormat()
        imageFormat.scale = 1
        imageFormat.opaque = true
        let sourceImage = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 32), format: imageFormat).image { renderer in
            let context = renderer.cgContext
            context.setFillColor(UIColor.red.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 16))
            context.setFillColor(UIColor.green.cgColor)
            context.fill(CGRect(x: 32, y: 0, width: 32, height: 16))
            context.setFillColor(UIColor.blue.cgColor)
            context.fill(CGRect(x: 0, y: 16, width: 32, height: 16))
            context.setFillColor(UIColor.yellow.cgColor)
            context.fill(CGRect(x: 32, y: 16, width: 32, height: 16))
        }
        let sourceCGImage = try XCTUnwrap(sourceImage.cgImage)
        let videoURL = root.appendingPathComponent("rotated-source.mp4")
        let writer = try AVAssetWriter(outputURL: videoURL, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: 64,
            AVVideoHeightKey: 32,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 1_000_000]
        ])
        input.transform = CGAffineTransform(rotationAngle: .pi / 2)
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 64,
                kCVPixelBufferHeightKey as String: 32,
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
            ]
        )
        XCTAssertTrue(writer.canAdd(input))
        writer.add(input)
        XCTAssertTrue(writer.startWriting(), writer.error?.localizedDescription ?? "Writer failed to start.")
        writer.startSession(atSourceTime: .zero)
        var optionalBuffer: CVPixelBuffer?
        let pool = try XCTUnwrap(adaptor.pixelBufferPool)
        XCTAssertEqual(CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &optionalBuffer), kCVReturnSuccess)
        try CompositionPixelBufferConverter.draw(sourceCGImage, into: try XCTUnwrap(optionalBuffer))
        XCTAssertTrue(adaptor.append(try XCTUnwrap(optionalBuffer), withPresentationTime: .zero))
        input.markAsFinished()
        await withCheckedContinuation { continuation in writer.finishWriting { continuation.resume() } }
        XCTAssertEqual(writer.status, .completed, writer.error?.localizedDescription ?? "Writer failed.")

        let asset = AVURLAsset(url: videoURL)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(videoTracks.first)
        let preferredTransform = try await track.load(.preferredTransform)
        XCTAssertNotEqual(preferredTransform, .identity)

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 64, height: 64)
        let generated = try await generator.image(at: .zero)
        let decoder = PreviewVideoFrameDecoder()
        let decodedImage = await decoder.image(
            at: videoURL,
            frame: 0,
            frameRate: 1,
            maximumSize: CGSize(width: 64, height: 64)
        )
        let decoded = try XCTUnwrap(decodedImage)
        let scaledDecodedImage = await decoder.image(at: videoURL, frame: 0, frameRate: 1, maximumSize: CGSize(width: 16, height: 16))
        let scaledImage = try XCTUnwrap(scaledDecodedImage)
        XCTAssertLessThanOrEqual(scaledImage.cgImage?.width ?? Int.max, 16)
        XCTAssertLessThanOrEqual(scaledImage.cgImage?.height ?? Int.max, 16)
        let referenceImage = UIImage(cgImage: generated.image)
        XCTAssertEqual(decoded.cgImage?.width, referenceImage.cgImage?.width)
        XCTAssertEqual(decoded.cgImage?.height, referenceImage.cgImage?.height)

        func sample(_ image: UIImage, x: Int, y: Int) throws -> [Int] {
            let cgImage = try XCTUnwrap(image.cgImage)
            let width = cgImage.width
            let height = cgImage.height
            var buffer: CVPixelBuffer?
            XCTAssertEqual(CVPixelBufferCreate(
                kCFAllocatorDefault,
                width,
                height,
                kCVPixelFormatType_32BGRA,
                [
                    kCVPixelBufferCGImageCompatibilityKey as String: true,
                    kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
                ] as CFDictionary,
                &buffer
            ), kCVReturnSuccess)
            let pixelBuffer = try XCTUnwrap(buffer)
            CIContext(options: [.cacheIntermediates: false]).render(CIImage(cgImage: cgImage), to: pixelBuffer)
            XCTAssertEqual(CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly), kCVReturnSuccess)
            defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
            let bytes = try XCTUnwrap(CVPixelBufferGetBaseAddress(pixelBuffer)).assumingMemoryBound(to: UInt8.self)
            let offset = y * CVPixelBufferGetBytesPerRow(pixelBuffer) + x * 4
            return [Int(bytes[offset + 2]), Int(bytes[offset + 1]), Int(bytes[offset])]
        }

        let width = try XCTUnwrap(decoded.cgImage?.width)
        let height = try XCTUnwrap(decoded.cgImage?.height)
        for (x, y) in [(width / 4, height / 4), (width * 3 / 4, height / 4),
                       (width / 4, height * 3 / 4), (width * 3 / 4, height * 3 / 4)] {
            let decodedPixel = try sample(decoded, x: x, y: y)
            let generatedPixel = try sample(referenceImage, x: x, y: y)
            for channel in 0..<3 {
                XCTAssertLessThanOrEqual(abs(decodedPixel[channel] - generatedPixel[channel]), 20)
            }
        }
    }

    func testProjectPackageDoesNotPersistProxyCachePaths() throws {
        var project = EditorProject.make(name: "Proxy Package")
        var media = MediaAsset(originalName: "Source.mov", relativePath: "Media/source.mov", kind: .video)
        media.previewProxyPath = "Proxies/\(media.id.uuidString).mp4"
        project.media = [media]
        let package = try ProjectPackageService.encode(
            project: project,
            includeMedia: true,
            mediaFiles: [ProjectPackageMedia(relativePath: "Media/source.mov", data: Data([1, 2, 3]))]
        )
        XCTAssertNil(try ProjectPackageService.decode(package).project.media.first?.previewProxyPath)
    }

}
