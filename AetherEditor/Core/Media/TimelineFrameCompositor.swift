import AVFoundation
import CoreImage
import Foundation
import UIKit
import ImageIO
import os

private extension CGPoint {
    static func interpolate(from start: CGPoint, to end: CGPoint, fraction: CGFloat) -> CGPoint {
        CGPoint(
            x: start.x + (end.x - start.x) * fraction,
            y: start.y + (end.y - start.y) * fraction
        )
    }

    static func quadratic(from start: CGPoint, control: CGPoint, to end: CGPoint, t: CGFloat) -> CGPoint {
        let inverse = 1 - t
        let inverseSquared = inverse * inverse
        let tSquared = t * t
        let controlWeight = 2 * inverse * t
        return CGPoint(
            x: inverseSquared * start.x + controlWeight * control.x + tSquared * end.x,
            y: inverseSquared * start.y + controlWeight * control.y + tSquared * end.y
        )
    }

    static func cubic(from start: CGPoint, control1: CGPoint, control2: CGPoint, to end: CGPoint, t: CGFloat) -> CGPoint {
        let inverse = 1 - t
        let inverseSquared = inverse * inverse
        let tSquared = t * t
        let startWeight = inverseSquared * inverse
        let firstControlWeight = 3 * inverseSquared * t
        let secondControlWeight = 3 * inverse * tSquared
        let endWeight = tSquared * t
        return CGPoint(
            x: startWeight * start.x + firstControlWeight * control1.x + secondControlWeight * control2.x + endWeight * end.x,
            y: startWeight * start.y + firstControlWeight * control1.y + secondControlWeight * control2.y + endWeight * end.y
        )
    }
}

private struct TextGlyphLayoutItem {
    let text: String
    let rect: CGRect
    let characterIndex: Int
}

private final class TextGlyphLayoutBox {
    let items: [TextGlyphLayoutItem]
    let attributes: [NSAttributedString.Key: Any]
    let characterCount: Int

    init(items: [TextGlyphLayoutItem], attributes: [NSAttributedString.Key: Any], characterCount: Int) {
        self.items = items
        self.attributes = attributes
        self.characterCount = characterCount
    }
}

private final class EffectLayerRenderSession {
    var activeLayers: Set<UUID> = []
    var renderedLayers: [String: CIImage] = [:]
}


private final class CompositionPreviewPixelBufferPool {
    private let lock = NSLock()
    private var pool: CVPixelBufferPool?
    private var dimensions: (width: Int, height: Int)?

    func flush() {
        lock.lock()
        defer { lock.unlock() }
        if let pool { CVPixelBufferPoolFlush(pool, .excessBuffers) }
    }

    func makeBuffer(width: Int, height: Int) -> CVPixelBuffer? {
        lock.lock()
        defer { lock.unlock() }
        if dimensions?.width != width || dimensions?.height != height || pool == nil {
            let attributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:]
            ]
            var newPool: CVPixelBufferPool?
            guard CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, attributes as CFDictionary, &newPool) == kCVReturnSuccess else {
                return nil
            }
            pool = newPool
            dimensions = (width, height)
        }
        var pixelBuffer: CVPixelBuffer?
        guard let pool,
              CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer) == kCVReturnSuccess else {
            return nil
        }
        return pixelBuffer
    }
}

final class TimelineFrameCompositor {
    static let previewProxyMaximumLongEdge: CGFloat = 960

    static func shouldUsePreviewProxy(enabled: Bool, settings: EditorPreviewSettings, renderSize: CGSize) -> Bool {
        guard enabled, settings.useVideoProxies, settings.quality != "Full",
              renderSize.width.isFinite, renderSize.height.isFinite,
              renderSize.width > 0, renderSize.height > 0 else { return false }
        return max(renderSize.width, renderSize.height) <= previewProxyMaximumLongEdge
    }

    private static let signatureLock = NSLock()
    private static var signatureCache: [UUID: (revision: Int, packageSignature: String, signature: String)] = [:]
    private static let performanceLog = OSLog(
        subsystem: Bundle.main.bundleIdentifier ?? "com.aether.editor",
        category: "PreviewPerformance"
    )
    private static var isMainThreadForDiagnostics: Bool { Thread.isMainThread }
    private let generatorLock = NSLock()
    private var generators: [String: AVAssetImageGenerator] = [:]
    private var generatorAccessOrder: [String] = []
    private let maximumGeneratorCount = 6
    private let effectRenderer = MetalEffectRenderer()
    private let previewPixelBufferPool = CompositionPreviewPixelBufferPool()
    private static let previewPixelBufferContext = CIContext(options: [.cacheIntermediates: false])
    private static let previewPixelBufferColorSpace = CGColorSpaceCreateDeviceRGB()
    private let videoFrameDecoder = PreviewVideoFrameDecoder()
    private let previewQualityController = PreviewQualityController()
    private let previewScaleLock = NSLock()
    private var lastPreviewScale: (projectID: UUID, compositionID: UUID, revision: Int, quality: String, soloLayerID: UUID?, hiddenLayerID: UUID?, scale: CGFloat)?
    private let context: CIContext = {
        let lowMemoryDevice = ProcessInfo.processInfo.physicalMemory <= 4 * 1_024 * 1_024 * 1_024
        return CIContext(options: [.cacheIntermediates: !lowMemoryDevice])
    }()
    private let requestCoordinator = RenderRequestCoordinator()
    private let packageService = try? EffectPackageService()
    private let packageCacheLock = NSLock()
    private var compiledPackages: [String: CompiledEffectPackage]?
    private var bundledPackagesForCache: [String: CompiledEffectPackage]?
    private let effectTemporalFrameCache = EffectPackageTemporalFrameCache()
    private let rasterLayerCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 128
        cache.totalCostLimit = 64 * 1_024 * 1_024
        return cache
    }()
    private let textGlyphLayoutCache: NSCache<NSString, TextGlyphLayoutBox> = {
        let cache = NSCache<NSString, TextGlyphLayoutBox>()
        cache.countLimit = 96
        return cache
    }()

    func preRender(
        composition: TimelineComposition,
        project: EditorProject,
        repository: ProjectRepository,
        cache: PreviewFrameCache,
        startFrame: Int,
        frameCount: Int = 60,
        soloLayerID: UUID? = nil,
        hiddenLayerID: UUID? = nil,
        isRealTimePlayback: Bool = true
    ) async {
        let signpostID = OSSignpostID(log: Self.performanceLog)
        os_signpost(.begin, log: Self.performanceLog, name: "TimelineFrameCompositor.preRender", signpostID: signpostID, "startFrame=%d mainThread=%d", startFrame, Self.isMainThreadForDiagnostics ? 1 : 0)
        defer {
            os_signpost(.end, log: Self.performanceLog, name: "TimelineFrameCompositor.preRender", signpostID: signpostID)
        }
        let durationFrames = TimelineEngine.timelineDurationFrames(for: composition)
        guard durationFrames > 0 else { return }
        let maximumFrame = durationFrames - 1
        let start = min(max(startFrame, 0), maximumFrame)
        let (candidateEnd, endOverflow) = start.addingReportingOverflow(max(frameCount, 1))
        let end = endOverflow ? durationFrames : min(candidateEnd, durationFrames)
        guard start < end else { return }
        let dimension = previewDimension(for: project.previewSettings.quality)
        let scale = min(1, dimension / max(CGFloat(composition.width), CGFloat(composition.height)))
        rememberPreviewScale(scale, for: composition, project: project, soloLayerID: soloLayerID, hiddenLayerID: hiddenLayerID)
        defer {
            if project.previewSettings.quality == "Auto" {
                let nextDimension = previewDimension(for: project.previewSettings.quality)
                let nextScale = min(1, nextDimension / max(CGFloat(composition.width), CGFloat(composition.height)))
                rememberPreviewScale(nextScale, for: composition, project: project, soloLayerID: soloLayerID, hiddenLayerID: hiddenLayerID)
            }
        }
        let requestID = beginRequest(
            projectID: project.id,
            composition: composition,
            frame: start,
            width: Int(max(CGFloat(composition.width) * scale, 1)),
            height: Int(max(CGFloat(composition.height) * scale, 1)),
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID
        )
        defer { requestCoordinator.finish(requestID) }
        let cacheVariant = cacheVariantWithContracts(for: composition, project: project, renderScaleOverride: scale, soloLayerID: soloLayerID, hiddenLayerID: hiddenLayerID)
        let (retainedEndCandidate, retainedEndOverflow) = end.addingReportingOverflow(6)
        let retainedEnd = min(retainedEndOverflow ? Int.max : retainedEndCandidate, maximumFrame)
        await cache.retainPrecompositionFrames(
            projectID: project.id,
            compositionID: composition.id,
            revision: composition.revision,
            keeping: max(start - 6, 0)...retainedEnd,
            cacheVariant: cacheVariant,
            pruneDisk: !isRealTimePlayback
        )
        for layer in composition.layers where layer.source == .media {
            guard let mediaID = layer.sourceMediaID,
                  let asset = project.media.first(where: { $0.id == mediaID }),
                  asset.kind == .video else { continue }
            if layer.timeRemapKeyframes?.isEmpty == false {
                let remappedFrames = (start...end).compactMap {
                    TimelineFrameScheduler.sourceFrameSample(for: layer, at: $0)
                }
                guard let minimumSource = remappedFrames.map(\.lowerFrame).min(),
                      let maximumSource = remappedFrames.map(\.upperFrame).max() else { continue }
                let lower = max(minimumSource - 3, 0)
                let upper = maximumSource > Int.max - 3 ? Int.max : maximumSource + 3
                await cache.retainMediaFrames(
                    projectID: project.id,
                    mediaID: mediaID,
                    keeping: lower...upper,
                    pruneDisk: !isRealTimePlayback
                )
                continue
            }
            guard let sourceFrame = TimelineFrameScheduler.sourceFrame(for: layer, at: start) else { continue }
            let activeClip = layer.clips.first { start >= $0.startFrame && start < $0.endFrame }
            let playbackRate = activeClip?.playbackRate ?? 1
            let destinationEnd = min(end, activeClip?.endFrame ?? end)
            let sourceDeltaValue = activeClip?.holdsSourceFrame == true
                ? 0
                : (Double(max(destinationEnd - start, 0)) * playbackRate).rounded()
            let sourceDelta = sourceDeltaValue.isFinite && sourceDeltaValue < Double(Int.max)
                ? Int(max(sourceDeltaValue, 0))
                : Int.max
            let sourceEnd: Int
            if activeClip?.reversesPlayback == true {
                let (candidate, overflow) = sourceFrame.subtractingReportingOverflow(sourceDelta)
                sourceEnd = overflow ? 0 : max(candidate, 0)
            } else {
                let (candidate, overflow) = sourceFrame.addingReportingOverflow(sourceDelta)
                let sourceDuration = max(activeClip?.sourceDurationFrames ?? Int.max, 1)
                let upperSourceBound = sourceDuration - 1
                sourceEnd = overflow ? upperSourceBound : min(candidate, upperSourceBound)
            }
            let lowerBound = min(sourceFrame, sourceEnd)
            let upperBound = max(sourceFrame, sourceEnd)
            let lowerWithMargin = max(lowerBound - 3, 0)
            let upperWithMargin = upperBound > Int.max - 3 ? Int.max : upperBound + 3
            await cache.retainMediaFrames(
                projectID: project.id,
                mediaID: mediaID,
                keeping: lowerWithMargin...upperWithMargin,
                pruneDisk: !isRealTimePlayback
            )
        }

        for frame in start..<end {
            guard !Task.isCancelled, requestCoordinator.isCurrent(requestID) else { return }
            let cachedFrame: UIImage?
            if isRealTimePlayback {
                cachedFrame = await cache.cachedPrecompositionFrame(
                    projectID: project.id,
                    compositionID: composition.id,
                    revision: composition.revision,
                    frame: frame,
                    cacheVariant: cacheVariant
                )
            } else {
                cachedFrame = await cache.precompositionFrame(
                    projectID: project.id,
                    compositionID: composition.id,
                    revision: composition.revision,
                    frame: frame,
                    cacheVariant: cacheVariant
                )
            }
            if cachedFrame != nil { continue }
            guard requestCoordinator.isCurrent(requestID) else { return }

            guard let image = await render(
                composition: composition,
                project: project,
                repository: repository,
                cache: cache,
                frame: frame,
                depth: 0,
                outputSize: CGSize(width: CGFloat(composition.width) * scale, height: CGFloat(composition.height) * scale),
                renderScaleOverride: scale,
                requestID: requestID,
                soloLayerID: soloLayerID,
                hiddenLayerID: hiddenLayerID,
                isRealTimePlayback: isRealTimePlayback
            ) else { continue }
            guard requestCoordinator.isCurrent(requestID) else { return }

            await cache.cachePrecompositionFrame(
                image,
                projectID: project.id,
                compositionID: composition.id,
                revision: composition.revision,
                frame: frame,
                cacheVariant: cacheVariant,
                persistToDisk: !isRealTimePlayback
            )
        }
    }

    func render(
        composition: TimelineComposition,
        project: EditorProject,
        repository: ProjectRepository,
        cache: PreviewFrameCache,
        frame: Int,
        depth: Int,
        outputSize: CGSize? = nil,
        renderScaleOverride: CGFloat? = nil,
        usePrecompositionCache: Bool = true,
        requestID: UUID? = nil,
        soloLayerID: UUID? = nil,
        hiddenLayerID: UUID? = nil,
        isRealTimePlayback: Bool = true,
        textureQuality: MetalTextureQuality = .preview,
        usePreviewProxies: Bool = true
    ) async -> UIImage? {
        let signpostID = OSSignpostID(log: Self.performanceLog)
        os_signpost(.begin, log: Self.performanceLog, name: "TimelineFrameCompositor.render", signpostID: signpostID, "frame=%d depth=%d mainThread=%d", frame, depth, Self.isMainThreadForDiagnostics ? 1 : 0)
        defer {
            os_signpost(.end, log: Self.performanceLog, name: "TimelineFrameCompositor.render", signpostID: signpostID)
        }

        let renderStartedAt = ProcessInfo.processInfo.systemUptime
        guard depth < 8, frame >= 0, frame < TimelineEngine.timelineDurationFrames(for: composition) else { return nil }
        let previewDimension = previewDimension(for: project.previewSettings.quality)
        let previewScale = min(1, previewDimension / max(CGFloat(composition.width), CGFloat(composition.height)))
        let compositionSize = CGSize(width: CGFloat(composition.width), height: CGFloat(composition.height))
        let overrideScale: CGFloat?
        if let renderScaleOverride, renderScaleOverride.isFinite, renderScaleOverride > 0 {
            overrideScale = renderScaleOverride
        } else {
            overrideScale = nil
        }
        let outputScale: CGFloat?
        if let outputSize {
            outputScale = min(
                outputSize.width / max(compositionSize.width, 1),
                outputSize.height / max(compositionSize.height, 1)
            )
        } else {
            outputScale = nil
        }
        let renderScale = overrideScale ?? outputScale ?? previewScale
        let rendererSize = outputSize ?? CGSize(
            width: max(compositionSize.width * renderScale, 1),
            height: max(compositionSize.height * renderScale, 1)
        )
        let bounds = CGRect(origin: .zero, size: rendererSize).integral
        let activeRequestID = requestID ?? beginRequest(
            projectID: project.id,
            composition: composition,
            frame: frame,
            width: Int(rendererSize.width),
            height: Int(rendererSize.height),
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID
        )
        let ownsRequest = requestID == nil
        defer { if ownsRequest { requestCoordinator.finish(activeRequestID) } }
        guard requestCoordinator.isCurrent(activeRequestID), !Task.isCancelled else { return nil }

        var composite = CIImage(color: .clear).cropped(to: bounds)
        let effectLayerSession = EffectLayerRenderSession()
        let matteLayerIDs = Set(composition.layers.compactMap(\.matteSourceLayerID))
        for layer in TimelineFrameScheduler.activeLayers(
            in: composition,
            at: frame,
            excluding: matteLayerIDs,
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID
        ) {
            if layer.source == .adjustment {
                do {
                    let packageEffects = try await resolvedPackageEffectNodes(
                        for: layer,
                        inputImage: composite,
                        atFrame: frame,
                        composition: composition,
                        project: project,
                        repository: repository,
                        cache: cache,
                        depth: depth,
                        requestID: activeRequestID,
                        renderScale: renderScale,
                        usePrecompositionCache: usePrecompositionCache,
                        isRealTimePlayback: isRealTimePlayback,
                        textureQuality: textureQuality,
                        usePreviewProxies: usePreviewProxies,
                        session: effectLayerSession,
                        allowTemporalFrames: false
                    )
                    composite = try await effectRenderer.renderImageThrowing(
                        image: composite,
                        effects: layer.effects ?? [],
                        packageEffects: packageEffects,
                        atFrame: max(frame - layer.startFrame, 0),
                        textureQuality: textureQuality,
                        requestedOutputBounds: bounds
                    ).cropped(to: bounds)
                } catch {
                    return nil
                }
                continue
            }

            let localFrame = frame - layer.startFrame
            guard let rendered = await image(
                for: layer,
                localFrame: localFrame,
                composition: composition,
                project: project,
                repository: repository,
                cache: cache,
                depth: depth,
                requestID: activeRequestID,
                renderScale: renderScale,
                usePrecompositionCache: usePrecompositionCache,
                isRealTimePlayback: isRealTimePlayback,
                textureQuality: textureQuality,
                usePreviewProxies: usePreviewProxies
            ) else {
                if Self.requiresVisualSource(for: layer, media: project.media) { return nil }
                continue
            }
            guard requestCoordinator.isCurrent(activeRequestID), !Task.isCancelled else { return nil }

            guard let sourceImage = coreImage(from: rendered) else { return nil }
            let effected: CIImage
            do {
                effected = try await renderLayerWithEffects(
                    layer,
                    sourceImage: sourceImage,
                    atFrame: frame,
                    composition: composition,
                    project: project,
                    repository: repository,
                    cache: cache,
                    depth: depth,
                    requestID: activeRequestID,
                    renderScale: renderScale,
                    usePrecompositionCache: usePrecompositionCache,
                    isRealTimePlayback: isRealTimePlayback,
                    textureQuality: textureQuality,
                    usePreviewProxies: usePreviewProxies,
                    session: effectLayerSession
                )
            } catch {
                return nil
            }
            guard var layerImage = makeCompositionLayerImage(
                effected,
                for: layer,
                composition: composition,
                frame: frame,
                renderScale: renderScale,
                outputBounds: bounds
            ) else { continue }

            if let matteID = layer.matteSourceLayerID {
                guard let matteLayer = composition.layers.first(where: { $0.id == matteID }),
                      frame >= matteLayer.startFrame,
                      frame < matteLayer.endFrame,
                      let matteImage = await image(
                        for: matteLayer,
                        localFrame: frame - matteLayer.startFrame,
                        composition: composition,
                        project: project,
                        repository: repository,
                        cache: cache,
                        depth: depth,
                        requestID: activeRequestID,
                        renderScale: renderScale,
                        usePrecompositionCache: usePrecompositionCache,
                        isRealTimePlayback: isRealTimePlayback,
                        textureQuality: textureQuality,
                        usePreviewProxies: usePreviewProxies
                      ),
                      let matteCGImage = matteImage.cgImage else { return nil }
                guard requestCoordinator.isCurrent(activeRequestID), !Task.isCancelled else { return nil }
                let matteLayerImage = makeCompositionLayerImage(
                    CIImage(cgImage: matteCGImage),
                    for: matteLayer,
                    composition: composition,
                    frame: frame,
                    renderScale: renderScale,
                    outputBounds: bounds
                )
                guard let matteLayerImage else { continue }
                layerImage = applyMatte(layerImage, matte: matteLayerImage, mode: layer.matteMode ?? .alpha, bounds: bounds)
            }

            composite = blendLayer(
                layerImage,
                over: composite,
                mode: layer.blendMode ?? .normal,
                bounds: bounds
            )
        }

        guard requestCoordinator.isCurrent(activeRequestID), !Task.isCancelled else { return nil }
        if project.previewSettings.quality == "Auto", requestID == nil {
            previewQualityController.record(
                renderDuration: ProcessInfo.processInfo.systemUptime - renderStartedAt,
                frameRate: composition.frameRate
            )
            let nextDimension = self.previewDimension(for: project.previewSettings.quality)
            let nextScale = min(1, nextDimension / max(CGFloat(composition.width), CGFloat(composition.height)))
            rememberPreviewScale(nextScale, for: composition, project: project, soloLayerID: soloLayerID, hiddenLayerID: hiddenLayerID)
        }
        guard let cgImage = context.createCGImage(composite.cropped(to: bounds), from: bounds) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    // Parallel CIImage output keeps the established UIImage renderer intact for still-cache and export consumers.
    // Both paths share the same layer ordering, transforms, effects, mattes, and source evaluation.
    func renderPreviewCIImage(
        composition: TimelineComposition,
        project: EditorProject,
        repository: ProjectRepository,
        cache: PreviewFrameCache,
        frame: Int,
        depth: Int,
        outputSize: CGSize? = nil,
        renderScaleOverride: CGFloat? = nil,
        usePrecompositionCache: Bool = true,
        requestID: UUID? = nil,
        soloLayerID: UUID? = nil,
        hiddenLayerID: UUID? = nil,
        isRealTimePlayback: Bool = true,
        textureQuality: MetalTextureQuality = .preview,
        usePreviewProxies: Bool = true
    ) async -> CIImage? {
        let signpostID = OSSignpostID(log: Self.performanceLog)
        os_signpost(.begin, log: Self.performanceLog, name: "TimelineFrameCompositor.renderPreviewCIImage", signpostID: signpostID, "frame=%d depth=%d mainThread=%d", frame, depth, Self.isMainThreadForDiagnostics ? 1 : 0)
        defer {
            os_signpost(.end, log: Self.performanceLog, name: "TimelineFrameCompositor.renderPreviewCIImage", signpostID: signpostID)
        }

        let renderStartedAt = ProcessInfo.processInfo.systemUptime
        guard depth < 8, frame >= 0, frame < TimelineEngine.timelineDurationFrames(for: composition) else { return nil }
        let previewDimension = previewDimension(for: project.previewSettings.quality)
        let previewScale = min(1, previewDimension / max(CGFloat(composition.width), CGFloat(composition.height)))
        let compositionSize = CGSize(width: CGFloat(composition.width), height: CGFloat(composition.height))
        let overrideScale: CGFloat?
        if let renderScaleOverride, renderScaleOverride.isFinite, renderScaleOverride > 0 {
            overrideScale = renderScaleOverride
        } else {
            overrideScale = nil
        }
        let outputScale: CGFloat?
        if let outputSize {
            outputScale = min(
                outputSize.width / max(compositionSize.width, 1),
                outputSize.height / max(compositionSize.height, 1)
            )
        } else {
            outputScale = nil
        }
        let renderScale = overrideScale ?? outputScale ?? previewScale
        let rendererSize = outputSize ?? CGSize(
            width: max(compositionSize.width * renderScale, 1),
            height: max(compositionSize.height * renderScale, 1)
        )
        let bounds = CGRect(origin: .zero, size: rendererSize).integral
        let activeRequestID = requestID ?? beginRequest(
            projectID: project.id,
            composition: composition,
            frame: frame,
            width: Int(rendererSize.width),
            height: Int(rendererSize.height),
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID
        )
        let ownsRequest = requestID == nil
        defer { if ownsRequest { requestCoordinator.finish(activeRequestID) } }
        guard requestCoordinator.isCurrent(activeRequestID), !Task.isCancelled else { return nil }

        var composite = CIImage(color: .clear).cropped(to: bounds)
        let effectLayerSession = EffectLayerRenderSession()
        let matteLayerIDs = Set(composition.layers.compactMap(\.matteSourceLayerID))
        for layer in TimelineFrameScheduler.activeLayers(
            in: composition,
            at: frame,
            excluding: matteLayerIDs,
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID
        ) {
            if layer.source == .adjustment {
                do {
                    let packageEffects = try await resolvedPackageEffectNodes(
                        for: layer,
                        inputImage: composite,
                        atFrame: frame,
                        composition: composition,
                        project: project,
                        repository: repository,
                        cache: cache,
                        depth: depth,
                        requestID: activeRequestID,
                        renderScale: renderScale,
                        usePrecompositionCache: usePrecompositionCache,
                        isRealTimePlayback: isRealTimePlayback,
                        textureQuality: textureQuality,
                        usePreviewProxies: usePreviewProxies,
                        session: effectLayerSession,
                        allowTemporalFrames: false
                    )
                    composite = try await effectRenderer.renderImageThrowing(
                        image: composite,
                        effects: layer.effects ?? [],
                        packageEffects: packageEffects,
                        atFrame: max(frame - layer.startFrame, 0),
                        textureQuality: textureQuality,
                        requestedOutputBounds: bounds
                    ).cropped(to: bounds)
                } catch {
                    return nil
                }
                continue
            }

            let localFrame = frame - layer.startFrame
            guard let rendered = await image(
                for: layer,
                localFrame: localFrame,
                composition: composition,
                project: project,
                repository: repository,
                cache: cache,
                depth: depth,
                requestID: activeRequestID,
                renderScale: renderScale,
                usePrecompositionCache: usePrecompositionCache,
                isRealTimePlayback: isRealTimePlayback,
                textureQuality: textureQuality,
                usePreviewProxies: usePreviewProxies
            ) else {
                if Self.requiresVisualSource(for: layer, media: project.media) { return nil }
                continue
            }
            guard requestCoordinator.isCurrent(activeRequestID), !Task.isCancelled else { return nil }

            guard let sourceImage = coreImage(from: rendered) else { return nil }
            let effected: CIImage
            do {
                effected = try await renderLayerWithEffects(
                    layer,
                    sourceImage: sourceImage,
                    atFrame: frame,
                    composition: composition,
                    project: project,
                    repository: repository,
                    cache: cache,
                    depth: depth,
                    requestID: activeRequestID,
                    renderScale: renderScale,
                    usePrecompositionCache: usePrecompositionCache,
                    isRealTimePlayback: isRealTimePlayback,
                    textureQuality: textureQuality,
                    usePreviewProxies: usePreviewProxies,
                    session: effectLayerSession
                )
            } catch {
                return nil
            }
            guard var layerImage = makeCompositionLayerImage(
                effected,
                for: layer,
                composition: composition,
                frame: frame,
                renderScale: renderScale,
                outputBounds: bounds
            ) else { continue }

            if let matteID = layer.matteSourceLayerID {
                guard let matteLayer = composition.layers.first(where: { $0.id == matteID }),
                      frame >= matteLayer.startFrame,
                      frame < matteLayer.endFrame,
                      let matteImage = await image(
                        for: matteLayer,
                        localFrame: frame - matteLayer.startFrame,
                        composition: composition,
                        project: project,
                        repository: repository,
                        cache: cache,
                        depth: depth,
                        requestID: activeRequestID,
                        renderScale: renderScale,
                        usePrecompositionCache: usePrecompositionCache,
                        isRealTimePlayback: isRealTimePlayback,
                        textureQuality: textureQuality,
                        usePreviewProxies: usePreviewProxies
                      ),
                      let matteCGImage = matteImage.cgImage else { return nil }
                guard requestCoordinator.isCurrent(activeRequestID), !Task.isCancelled else { return nil }
                let matteLayerImage = makeCompositionLayerImage(
                    CIImage(cgImage: matteCGImage),
                    for: matteLayer,
                    composition: composition,
                    frame: frame,
                    renderScale: renderScale,
                    outputBounds: bounds
                )
                guard let matteLayerImage else { continue }
                layerImage = applyMatte(layerImage, matte: matteLayerImage, mode: layer.matteMode ?? .alpha, bounds: bounds)
            }

            composite = blendLayer(
                layerImage,
                over: composite,
                mode: layer.blendMode ?? .normal,
                bounds: bounds
            )
        }

        guard requestCoordinator.isCurrent(activeRequestID), !Task.isCancelled else { return nil }
        if project.previewSettings.quality == "Auto", requestID == nil {
            previewQualityController.record(
                renderDuration: ProcessInfo.processInfo.systemUptime - renderStartedAt,
                frameRate: composition.frameRate
            )
            let nextDimension = self.previewDimension(for: project.previewSettings.quality)
            let nextScale = min(1, nextDimension / max(CGFloat(composition.width), CGFloat(composition.height)))
            rememberPreviewScale(nextScale, for: composition, project: project, soloLayerID: soloLayerID, hiddenLayerID: hiddenLayerID)
        }
        return composite.cropped(to: bounds)
    }

    func previewPixelBuffer(from image: CIImage) async -> SendablePreviewPixelBuffer? {
        let extent = image.extent.integral
        guard !extent.isEmpty,
              extent.width.isFinite, extent.height.isFinite,
              extent.width > 0, extent.height > 0,
              extent.width <= CGFloat(Int32.max),
              extent.height <= CGFloat(Int32.max) else { return nil }
        let width = Int(extent.width)
        let height = Int(extent.height)
        let pool = previewPixelBufferPool
        let signpostID = OSSignpostID(log: Self.performanceLog)
        os_signpost(.begin, log: Self.performanceLog, name: "PreviewPixelBufferRender", signpostID: signpostID,
                    "width=%d height=%d", width, height)
        let result = await Task.detached(priority: .userInitiated) {
            guard let pixelBuffer = pool.makeBuffer(width: width, height: height) else { return nil as SendablePreviewPixelBuffer? }
            Self.previewPixelBufferContext.render(image, to: pixelBuffer, bounds: extent, colorSpace: Self.previewPixelBufferColorSpace)
            return SendablePreviewPixelBuffer(pixelBuffer: pixelBuffer)
        }.value
        os_signpost(.end, log: Self.performanceLog, name: "PreviewPixelBufferRender", signpostID: signpostID)
        return result
    }

    func previewCacheImage(from image: CIImage) -> UIImage? {
        let extent = image.extent.integral
        guard !extent.isEmpty, let cgImage = context.createCGImage(image, from: extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    func reloadInstalledEffectPackages() {
        packageCacheLock.lock()
        compiledPackages = nil
        bundledPackagesForCache = nil
        packageCacheLock.unlock()
        Self.signatureLock.lock()
        Self.signatureCache.removeAll(keepingCapacity: true)
        Self.signatureLock.unlock()
        effectTemporalFrameCache.removeAll()
        effectRenderer.reloadBundledEffectPackages()
    }



    private func coreImage(from image: UIImage) -> CIImage? {
        if let converted = CIImage(image: image) { return converted }
        return image.cgImage.map { CIImage(cgImage: $0) }
    }

    private func effectLayerCacheKey(
        layer: TimelineLayer,
        frame: Int,
        composition: TimelineComposition,
        project: EditorProject,
        renderScale: CGFloat
    ) -> String {
        [
            project.id.uuidString,
            composition.id.uuidString,
            String(composition.revision),
            layer.id.uuidString,
            String(frame),
            String(Int(renderScale * 10_000)),
            String(composition.width),
            String(composition.height)
        ].joined(separator: ":")
    }

    private func renderLayerWithEffects(
        _ layer: TimelineLayer,
        sourceImage: CIImage,
        atFrame frame: Int,
        composition: TimelineComposition,
        project: EditorProject,
        repository: ProjectRepository,
        cache: PreviewFrameCache,
        depth: Int,
        requestID: UUID,
        renderScale: CGFloat,
        usePrecompositionCache: Bool,
        isRealTimePlayback: Bool,
        textureQuality: MetalTextureQuality,
        usePreviewProxies: Bool,
        session: EffectLayerRenderSession
    ) async throws -> CIImage {
        let cacheKey = effectLayerCacheKey(
            layer: layer,
            frame: frame,
            composition: composition,
            project: project,
            renderScale: renderScale
        )
        if let cached = session.renderedLayers[cacheKey] { return cached }
        guard session.activeLayers.insert(layer.id).inserted else {
            throw EffectPackageRenderPlanningError.cyclicLayerDependency(layer.id)
        }
        defer { session.activeLayers.remove(layer.id) }

        let localFrame = max(frame - layer.startFrame, 0)
        let packageEffects = try await resolvedPackageEffectNodes(
            for: layer,
            inputImage: sourceImage,
            atFrame: frame,
            composition: composition,
            project: project,
            repository: repository,
            cache: cache,
            depth: depth,
            requestID: requestID,
            renderScale: renderScale,
            usePrecompositionCache: usePrecompositionCache,
            isRealTimePlayback: isRealTimePlayback,
            textureQuality: textureQuality,
            usePreviewProxies: usePreviewProxies,
            session: session,
            allowTemporalFrames: true
        )
        guard requestCoordinator.isCurrent(requestID), !Task.isCancelled else {
            throw CancellationError()
        }
        let output = try await effectRenderer.renderImageThrowing(
            image: sourceImage,
            effects: layer.effects ?? [],
            packageEffects: packageEffects,
            atFrame: localFrame,
            textureQuality: textureQuality,
            requestedOutputBounds: sourceImage.extent
        )
        session.renderedLayers[cacheKey] = output
        return output
    }

    private func renderLayerReferenceImage(
        layerID: UUID,
        atFrame frame: Int,
        composition: TimelineComposition,
        project: EditorProject,
        repository: ProjectRepository,
        cache: PreviewFrameCache,
        depth: Int,
        requestID: UUID,
        renderScale: CGFloat,
        usePrecompositionCache: Bool,
        isRealTimePlayback: Bool,
        textureQuality: MetalTextureQuality,
        usePreviewProxies: Bool,
        session: EffectLayerRenderSession
    ) async throws -> CIImage? {
        guard let target = composition.layers.first(where: { $0.id == layerID }) else {
            throw EffectPackageRenderPlanningError.missingLayerDependency(layerID)
        }
        guard target.source != .adjustment,
              frame >= target.startFrame,
              frame < target.endFrame else {
            return nil
        }
        let cacheKey = effectLayerCacheKey(
            layer: target,
            frame: frame,
            composition: composition,
            project: project,
            renderScale: renderScale
        )
        if let cached = session.renderedLayers[cacheKey] { return cached }

        let localFrame = frame - target.startFrame
        guard let source = await image(
            for: target,
            localFrame: localFrame,
            composition: composition,
            project: project,
            repository: repository,
            cache: cache,
            depth: depth + 1,
            requestID: requestID,
            renderScale: renderScale,
            usePrecompositionCache: usePrecompositionCache,
            isRealTimePlayback: isRealTimePlayback,
            textureQuality: textureQuality,
            usePreviewProxies: usePreviewProxies
        ), let sourceImage = coreImage(from: source) else {
            return nil
        }
        return try await renderLayerWithEffects(
            target,
            sourceImage: sourceImage,
            atFrame: frame,
            composition: composition,
            project: project,
            repository: repository,
            cache: cache,
            depth: depth + 1,
            requestID: requestID,
            renderScale: renderScale,
            usePrecompositionCache: usePrecompositionCache,
            isRealTimePlayback: isRealTimePlayback,
            textureQuality: textureQuality,
            usePreviewProxies: usePreviewProxies,
            session: session
        )
    }

    private func resolvedPackageEffectNodes(
        for layer: TimelineLayer,
        inputImage: CIImage,
        atFrame frame: Int,
        composition: TimelineComposition,
        project: EditorProject,
        repository: ProjectRepository,
        cache: PreviewFrameCache,
        depth: Int,
        requestID: UUID,
        renderScale: CGFloat,
        usePrecompositionCache: Bool,
        isRealTimePlayback: Bool,
        textureQuality: MetalTextureQuality,
        usePreviewProxies: Bool,
        session: EffectLayerRenderSession,
        allowTemporalFrames: Bool
    ) async throws -> [PackageEffectNode] {
        let localFrame = max(frame - layer.startFrame, 0)
        let nodes = try packageEffectNodes(for: layer, atFrame: localFrame)
        guard !nodes.isEmpty else { return [] }
        let compositionFrameCount = TimelineEngine.timelineDurationFrames(for: composition)
        var resolvedNodes: [PackageEffectNode] = []

        for node in nodes {
            do {
            let plan = try EffectPackageRenderPlanner.makePlan(
                package: node.package,
                inputExtent: inputImage.extent,
                requestedOutputBounds: inputImage.extent,
                frame: frame,
                compositionFrameCount: compositionFrameCount,
                typedValues: node.typedParameterOverrides
            )
            let dependencies = Set(plan.layerReferences.map(\.layerID))
            if !dependencies.isEmpty {
                _ = try EffectPackageLayerDependencyGraph.renderOrder(
                    layerIDs: Set(composition.layers.map(\.id)),
                    dependencies: [layer.id: dependencies]
                )
            }

            let temporalProvider: EffectPackageTemporalFrameClosure?
            if allowTemporalFrames && layer.source != .adjustment {
                temporalProvider = EffectPackageTemporalFrameClosure { [weak self] layerID, compositionFrame in
                    guard let self, layerID == layer.id else {
                        throw EffectPackageRenderPlanningError.missingTemporalFrame(offset: compositionFrame - frame)
                    }
                    let maximumLocalFrame = max(layer.durationFrames - 1, 0)
                    let localFrame = min(max(compositionFrame - layer.startFrame, 0), maximumLocalFrame)
                    guard let temporalImage = await self.image(
                        for: layer,
                        localFrame: localFrame,
                        composition: composition,
                        project: project,
                        repository: repository,
                        cache: cache,
                        depth: depth,
                        requestID: requestID,
                        renderScale: renderScale,
                        usePrecompositionCache: usePrecompositionCache,
                        isRealTimePlayback: isRealTimePlayback,
                        textureQuality: textureQuality,
                        usePreviewProxies: usePreviewProxies
                    ), let converted = self.coreImage(from: temporalImage) else {
                        throw EffectPackageRenderPlanningError.missingTemporalFrame(offset: compositionFrame - frame)
                    }
                    return converted
                }
            } else {
                temporalProvider = nil
            }

            let layerProvider = EffectPackageLayerReferenceClosure { [weak self] layerID, compositionFrame in
                guard let self else {
                    throw EffectPackageRenderPlanningError.missingLayerDependency(layerID)
                }
                return try await self.renderLayerReferenceImage(
                    layerID: layerID,
                    atFrame: compositionFrame,
                    composition: composition,
                    project: project,
                    repository: repository,
                    cache: cache,
                    depth: depth,
                    requestID: requestID,
                    renderScale: renderScale,
                    usePrecompositionCache: usePrecompositionCache,
                    isRealTimePlayback: isRealTimePlayback,
                    textureQuality: textureQuality,
                    usePreviewProxies: usePreviewProxies,
                    session: session
                )
            }

            let resolved = try await EffectPackageRenderHost.resolveInputs(
                for: plan,
                temporalLayerID: layer.id,
                currentFrame: frame,
                projectID: project.id,
                compositionID: composition.id,
                compositionRevision: composition.revision,
                outputSize: inputImage.extent.size,
                temporalCache: effectTemporalFrameCache,
                temporalProvider: temporalProvider,
                layerProvider: layerProvider
            )
            resolvedNodes.append(PackageEffectNode(
                package: node.package,
                parameterOverrides: node.parameterOverrides,
                typedParameterOverrides: node.typedParameterOverrides,
                renderPlan: plan,
                resolvedInputs: resolved,
                requestedOutputBounds: inputImage.extent,
                frame: frame,
                compositionFrameCount: compositionFrameCount
            ))
            } catch {
                NSLog("Aether skipped effect %@ during render planning: %@", node.package.manifest.name, error.localizedDescription)
            }
        }
        return resolvedNodes
    }

    private func packageEffectNodes(for layer: TimelineLayer, atFrame frame: Int) throws -> [PackageEffectNode] {
        let references = (layer.packageEffects ?? []).filter(\.isEnabled)
        guard !references.isEmpty else { return [] }
        packageCacheLock.lock()
        let cached = compiledPackages
        packageCacheLock.unlock()
        let packages: [String: CompiledEffectPackage]
        if let cached {
            packages = cached
        } else {
            guard let packageService else { throw EffectPackageError.fileOperation("Effect package storage is unavailable.") }
            let installed = try packageService.installedPackages()
            let loaded = Dictionary(uniqueKeysWithValues: installed.map { ($0.manifest.id, $0) })
            packageCacheLock.lock()
            if compiledPackages == nil { compiledPackages = loaded }
            packages = compiledPackages ?? loaded
            packageCacheLock.unlock()
        }
        var nodes: [PackageEffectNode] = []
        for reference in references {
            do {
                guard let package = packages[reference.packageID],
                      package.manifest.supportsVersion(reference.packageVersion) else {
                    throw EffectPackageError.packageUnavailable(reference.packageID)
                }
                let parameterOverrides = EffectParameterEvaluator.evaluate(
                    definitions: package.manifest.parameters,
                    baseValues: reference.parameters,
                    keyframes: reference.keyframes ?? [],
                    atFrame: frame
                )
                var typedParameterOverrides = EffectShaderABIV2.evaluatedValues(
                    definitions: package.manifest.typedParameters ?? [],
                    baseValues: reference.typedParameters ?? [:],
                    keyframes: reference.keyframes ?? [],
                    atFrame: frame
                )
                if package.manifest.id == "com.aether.soft-glow",
                   reference.packageVersion == "2.0.0" || reference.packageVersion == "1.0.0" {
                    let oldThreshold = typedParameterOverrides["threshold"]?.components?.first
                        ?? reference.parameters["threshold"]
                    if let oldThreshold, oldThreshold.isFinite {
                        typedParameterOverrides["threshold"] = .float(oldThreshold * 100.0)
                    }
                }
                if package.manifest.id == "com.aether.builtin.color-invert",
                   reference.packageVersion != "2.2.0" {
                    let oldBlend = typedParameterOverrides["blendWithOriginal"]?.components?.first
                        ?? reference.parameters["blendWithOriginal"]
                    if let oldBlend, oldBlend.isFinite {
                        typedParameterOverrides["blendWithOriginal"] = .float(100.0 - min(max(oldBlend, 0.0), 100.0))
                    }
                }
                nodes.append(PackageEffectNode(
                    package: package,
                    parameterOverrides: parameterOverrides,
                    typedParameterOverrides: typedParameterOverrides
                ))
            } catch {
                NSLog("Aether skipped unavailable effect instance %@: %@", reference.packageID, error.localizedDescription)
            }
        }
        return nodes
    }

    private func imageGenerator(
        for key: String,
        assetURL: URL,
        maximumSize: CGSize,
        tolerance: CMTime
    ) -> AVAssetImageGenerator {
        generatorLock.lock()
        defer { generatorLock.unlock() }
        if let existing = generators[key] {
            generatorAccessOrder.removeAll { $0 == key }
            generatorAccessOrder.append(key)
            return existing
        }
        if generators.count >= maximumGeneratorCount, let oldest = generatorAccessOrder.first {
            generators.removeValue(forKey: oldest)?.cancelAllCGImageGeneration()
            generatorAccessOrder.removeFirst()
        }
        let created = AVAssetImageGenerator(asset: AVURLAsset(url: assetURL))
        created.appliesPreferredTrackTransform = true
        created.maximumSize = maximumSize
        created.requestedTimeToleranceBefore = tolerance
        created.requestedTimeToleranceAfter = tolerance
        generators[key] = created
        generatorAccessOrder.append(key)
        return created
    }

    var pooledMetalTextureBytes: Int {
        effectRenderer.pooledTextureBytes
    }

    func updateMemoryBudget(metalPoolBytes: Int) {
        let budget = max(4 * 1_024 * 1_024, metalPoolBytes)
        rasterLayerCache.totalCostLimit = budget
        effectRenderer.updateMemoryBudget(maximumPooledBytes: metalPoolBytes)
    }

    func reduceForMemoryPressure(metalPoolBytes: Int) {
        updateMemoryBudget(metalPoolBytes: metalPoolBytes)
        effectTemporalFrameCache.removeAll()
        previewPixelBufferPool.flush()
        rasterLayerCache.removeAllObjects()
        textGlyphLayoutCache.removeAllObjects()
        context.clearCaches()
        Task { await videoFrameDecoder.cancelAll() }
        previewQualityController.reduceForMemoryPressure()
    }



    func cancelActiveRender() {
        requestCoordinator.cancel()
        generatorLock.lock()
        let activeGenerators = Array(generators.values)
        generatorLock.unlock()
        activeGenerators.forEach { $0.cancelAllCGImageGeneration() }
        // Keep the decoder's recent-frame ring and reader sessions across ordinary seeks.
        // The cancelled render task stops its own decode loop; memory-pressure and purge
        // paths explicitly release the decoder cache.
    }

    func releaseResources() {
        cancelActiveRender()
        previewPixelBufferPool.flush()
        Task { await videoFrameDecoder.cancelAll() }
        generatorLock.lock()
        generators.removeAll()
        generatorAccessOrder.removeAll()
        generatorLock.unlock()
        context.clearCaches()
        effectTemporalFrameCache.removeAll()
        rasterLayerCache.removeAllObjects()
        effectRenderer.releaseResources()
        previewQualityController.reduceForMemoryPressure()
    }

    static func requiresVisualSource(for layer: TimelineLayer, media: [MediaAsset]) -> Bool {
        switch layer.source {
        case .media:
            guard let mediaID = layer.sourceMediaID,
                  let asset = media.first(where: { $0.id == mediaID }) else {
                return true
            }
            return asset.kind != .audio
        case .shape, .text, .precomposition, .camera:
            return true
        case .null, .adjustment, .group:
            return false
        }
    }

    private func beginRequest(projectID: UUID, composition: TimelineComposition, frame: Int, width: Int, height: Int, soloLayerID: UUID? = nil, hiddenLayerID: UUID? = nil) -> UUID {
        return requestCoordinator.begin(RenderRequestIdentity(projectID: projectID, compositionID: composition.id,
            compositionRevision: composition.revision, frame: max(frame, 0), width: max(width, 1), height: max(height, 1),
            colourSpace: "linear-srgb-premultiplied-v2-nv12",
            effectStackRevision: effectStackSignature(for: composition) + (soloLayerID.map { ":solo:\($0.uuidString)" } ?? "") + (hiddenLayerID.map { ":hidden:\($0.uuidString)" } ?? "")))
    }

    func previewRenderScale(
        for composition: TimelineComposition,
        project: EditorProject,
        soloLayerID: UUID? = nil,
        hiddenLayerID: UUID? = nil
    ) -> CGFloat {
        previewScaleLock.lock()
        let cachedScale = lastPreviewScale.flatMap { cached -> CGFloat? in
            guard cached.projectID == project.id,
                  cached.compositionID == composition.id,
                  cached.revision == composition.revision,
                  cached.quality == project.previewSettings.quality,
                  cached.soloLayerID == soloLayerID,
                  cached.hiddenLayerID == hiddenLayerID else { return nil }
            return cached.scale
        }
        previewScaleLock.unlock()
        if let cachedScale { return cachedScale }
        let dimension = previewDimension(for: project.previewSettings.quality)
        return min(1, dimension / max(CGFloat(composition.width), CGFloat(composition.height)))
    }

    func activeCacheVariant(
        for composition: TimelineComposition,
        project: EditorProject,
        soloLayerID: UUID? = nil,
        hiddenLayerID: UUID? = nil
    ) -> String {
        let scale = previewRenderScale(
            for: composition,
            project: project,
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID
        )
        return cacheVariantWithContracts(
            for: composition,
            project: project,
            renderScaleOverride: scale,
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID
        )
    }

    private func rememberPreviewScale(
        _ scale: CGFloat,
        for composition: TimelineComposition,
        project: EditorProject,
        soloLayerID: UUID?,
        hiddenLayerID: UUID?
    ) {
        previewScaleLock.lock()
        lastPreviewScale = (
            project.id,
            composition.id,
            composition.revision,
            project.previewSettings.quality,
            soloLayerID,
            hiddenLayerID,
            scale
        )
        previewScaleLock.unlock()
    }

    static func cacheVariant(for composition: TimelineComposition, project: EditorProject, renderScaleOverride: CGFloat? = nil, soloLayerID: UUID? = nil, hiddenLayerID: UUID? = nil) -> String {
        let dimension: CGFloat
        switch project.previewSettings.quality {
        case "Full": dimension = 1080
        case "Half": dimension = 540
        case "Quarter": dimension = 270
        case "Eighth": dimension = 135
        case "1/16": dimension = 67.5
        default: dimension = 540
        }
        let previewScale = min(1, dimension / max(CGFloat(composition.width), CGFloat(composition.height)))
        let scale = renderScaleOverride.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? previewScale
        let width = max(Int(CGFloat(composition.width) * scale), 1)
        let height = max(Int(CGFloat(composition.height) * scale), 1)
        let soloVariant = soloLayerID.map { "-solo-\($0.uuidString)" } ?? ""
        let hiddenVariant = hiddenLayerID.map { "-hidden-\($0.uuidString)" } ?? ""
        let proxyDescriptor = project.previewSettings.useVideoProxies
            ? project.media.filter { $0.kind == .video }.sorted { $0.id.uuidString < $1.id.uuidString }
                .map { "\($0.id.uuidString):\($0.previewProxyPath ?? "original")" }.joined(separator: "|")
            : "disabled"
        let proxyHash = proxyDescriptor.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        return "w\(width)-h\(height)-linear-srgb-v2-nv12-p\(String(proxyHash, radix: 16))-e\(Self.staticEffectStackSignature(for: composition))\(soloVariant)\(hiddenVariant)"
    }

    private func installedPackageSnapshot() -> [String: CompiledEffectPackage] {
        packageCacheLock.lock()
        let cached = compiledPackages
        packageCacheLock.unlock()
        if let cached { return cached }
        guard let packageService, let loaded = try? packageService.installedPackages() else { return [:] }
        let packages = Dictionary(uniqueKeysWithValues: loaded.map { ($0.manifest.id, $0) })
        packageCacheLock.lock()
        if compiledPackages == nil { compiledPackages = packages }
        let result = compiledPackages ?? packages
        packageCacheLock.unlock()
        return result
    }

    private func bundledPackageSnapshot() -> [String: CompiledEffectPackage] {
        packageCacheLock.lock()
        let cached = bundledPackagesForCache
        packageCacheLock.unlock()
        if let cached { return cached }
        guard let packageService, let loaded = try? packageService.bundledPackages() else { return [:] }
        let packages = Dictionary(uniqueKeysWithValues: loaded.map { ($0.manifest.id, $0) })
        packageCacheLock.lock()
        if bundledPackagesForCache == nil { bundledPackagesForCache = packages }
        let result = bundledPackagesForCache ?? packages
        packageCacheLock.unlock()
        return result
    }

    private func packageContractSignature(for composition: TimelineComposition) -> String {
        let installedReferences = composition.layers.flatMap { $0.packageEffects ?? [] }
        let builtInEffects = composition.layers.flatMap { ($0.effects ?? []).filter(\.isEnabled) }
        guard !installedReferences.isEmpty || !builtInEffects.isEmpty else { return "" }

        let installed = installedReferences.isEmpty ? [:] : installedPackageSnapshot()
        let bundled = builtInEffects.isEmpty ? [:] : bundledPackageSnapshot()
        var descriptors: [String] = []

        for layer in composition.layers {
            for reference in layer.packageEffects ?? [] {
                guard let package = installed[reference.packageID] else {
                    descriptors.append("installed:\(layer.id):\(reference.packageID):\(reference.packageVersion):unavailable")
                    continue
                }
                let contract = package.manifest.rendering ?? EffectPackageRenderContract()
                let offsets = contract.temporalFrameOffsets.sorted().map(String.init).joined(separator: ",")
                let inputs = contract.layerInputs.map { "\($0.key):\($0.required)" }.joined(separator: ",")
                descriptors.append([
                    "installed", layer.id.uuidString, reference.packageID, reference.packageVersion,
                    package.manifest.version, package.shaderDigest,
                    String(contract.inputPadding), String(contract.outputExpansion), String(contract.requiresFullFrame == true), offsets, inputs
                ].joined(separator: ":"))
            }
            for effect in (layer.effects ?? []).filter(\.isEnabled) {
                let packageID = effect.kind.builtInPackageID
                guard let package = bundled[packageID] else {
                    descriptors.append("builtin:\(layer.id):\(packageID):unavailable")
                    continue
                }
                let contract = package.manifest.rendering ?? EffectPackageRenderContract()
                let offsets = contract.temporalFrameOffsets.sorted().map(String.init).joined(separator: ",")
                let inputs = contract.layerInputs.map { "\($0.key):\($0.required)" }.joined(separator: ",")
                descriptors.append([
                    "builtin", layer.id.uuidString, packageID,
                    package.manifest.version, package.shaderDigest,
                    String(contract.inputPadding), String(contract.outputExpansion), offsets, inputs
                ].joined(separator: ":"))
            }
        }
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in descriptors.joined(separator: "|").utf8 {
            hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }

    private func effectStackSignature(for composition: TimelineComposition) -> String {
        let packageSignature = packageContractSignature(for: composition)
        Self.signatureLock.lock()
        if let cached = Self.signatureCache[composition.id],
           cached.revision == composition.revision,
           cached.packageSignature == packageSignature {
            Self.signatureLock.unlock()
            return cached.signature
        }
        struct Descriptor: Codable {
            let layerID: UUID
            let effects: [TimelineEffect]?
            let packageEffects: [TimelinePackageEffect]?
        }
        let descriptors = composition.layers.map {
            Descriptor(layerID: $0.id, effects: $0.effects, packageEffects: $0.packageEffects)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var data = (try? encoder.encode(descriptors)) ?? Data()
        data.append(Data(packageSignature.utf8))
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in data {
            hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211
        }
        let signature = String(hash, radix: 16)
        if Self.signatureCache.count >= 128 && Self.signatureCache[composition.id] == nil {
            Self.signatureCache.removeAll(keepingCapacity: true)
        }
        Self.signatureCache[composition.id] = (composition.revision, packageSignature, signature)
        Self.signatureLock.unlock()
        return signature
    }

    private func cacheVariantWithContracts(
        for composition: TimelineComposition,
        project: EditorProject,
        renderScaleOverride: CGFloat? = nil,
        soloLayerID: UUID? = nil,
        hiddenLayerID: UUID? = nil
    ) -> String {
        let dimension: CGFloat
        switch project.previewSettings.quality {
        case "Full": dimension = 1080
        case "Half": dimension = 540
        case "Quarter": dimension = 270
        case "Eighth": dimension = 135
        case "1/16": dimension = 67.5
        default: dimension = 540
        }
        let previewScale = min(1, dimension / max(CGFloat(composition.width), CGFloat(composition.height)))
        let scale = renderScaleOverride.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? previewScale
        let width = max(Int(CGFloat(composition.width) * scale), 1)
        let height = max(Int(CGFloat(composition.height) * scale), 1)
        let soloVariant = soloLayerID.map { "-solo-\($0.uuidString)" } ?? ""
        let hiddenVariant = hiddenLayerID.map { "-hidden-\($0.uuidString)" } ?? ""
        let proxyDescriptor = project.previewSettings.useVideoProxies
            ? project.media.filter { $0.kind == .video }.sorted { $0.id.uuidString < $1.id.uuidString }
                .map { "\($0.id.uuidString):\($0.previewProxyPath ?? "original")" }.joined(separator: "|")
            : "disabled"
        let proxyHash = proxyDescriptor.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        return "w\(width)-h\(height)-linear-srgb-v2-nv12-p\(String(proxyHash, radix: 16))-e\(effectStackSignature(for: composition))\(soloVariant)\(hiddenVariant)"
    }

    private static func staticEffectStackSignature(for composition: TimelineComposition) -> String {
        struct Descriptor: Codable {
            let layerID: UUID
            let effects: [TimelineEffect]?
            let packageEffects: [TimelinePackageEffect]?
        }
        let descriptors = composition.layers.map {
            Descriptor(layerID: $0.id, effects: $0.effects, packageEffects: $0.packageEffects)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = (try? encoder.encode(descriptors)) ?? Data()
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in data { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        return String(hash, radix: 16)
    }

    private func makeRenderer(size: CGSize) -> UIGraphicsImageRenderer {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format)
    }

    private func transparentCanvas(using renderer: UIGraphicsImageRenderer, size: CGSize) -> UIImage {
        renderer.image { output in
            output.cgContext.clear(CGRect(origin: .zero, size: size))
        }
    }

    static func previewDimension(for quality: String, autoDimension: CGFloat) -> CGFloat {
        switch quality {
        case "Full": return 1080
        case "Half": return 540
        case "Quarter": return 270
        case "Eighth": return 135
        case "1/16": return 67.5
        default: return autoDimension
        }
    }

    private func previewDimension(for quality: String) -> CGFloat {
        Self.previewDimension(for: quality, autoDimension: previewQualityController.dimension())
    }

    private func image(
        for layer: TimelineLayer,
        localFrame: Int,
        composition: TimelineComposition,
        project: EditorProject,
        repository: ProjectRepository,
        cache: PreviewFrameCache,
        depth: Int,
        requestID: UUID,
        renderScale: CGFloat,
        usePrecompositionCache: Bool,
        isRealTimePlayback: Bool,
        textureQuality: MetalTextureQuality,
        usePreviewProxies: Bool
    ) async -> UIImage? {
        switch layer.source {
        case .media:
            guard let mediaID = layer.sourceMediaID,
                  let asset = project.media.first(where: { $0.id == mediaID }) else { return nil }
            let renderSize = CGSize(
                width: max(CGFloat(composition.width) * renderScale, 1),
                height: max(CGFloat(composition.height) * renderScale, 1)
            )
            let useProxy = Self.shouldUsePreviewProxy(
                enabled: usePreviewProxies,
                settings: project.previewSettings,
                renderSize: renderSize
            )
            guard let url = try? repository.previewMediaURL(for: asset, projectID: project.id, useProxy: useProxy) else { return nil }
            switch asset.kind {
            case .image:
                let attributes = (try? FileManager.default.attributesOfItem(atPath: url.path)) ?? [:]
                let fileSize = (attributes[.size] as? NSNumber)?.int64Value ?? 0
                let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
                let key = "image-\(mediaID.uuidString)-\(url.path)-\(Int(renderSize.width))x\(Int(renderSize.height))-\(fileSize)-\(modified)"
                if let cached = rasterLayerCache.object(forKey: key as NSString) { return cached }
                let decoded = await Self.decodeImageThumbnail(at: url, maximumPixelSize: Int(max(renderSize.width, renderSize.height)))
                guard requestCoordinator.isCurrent(requestID), let decoded else { return nil }
                rasterLayerCache.setObject(decoded, forKey: key as NSString, cost: Self.imageCost(decoded))
                return decoded
            case .video:
                guard let sample = TimelineFrameScheduler.sourceFrameSample(for: layer, at: localFrame + layer.startFrame) else { return nil }
                let maximumSize = CGSize(
                    width: max(CGFloat(composition.width) * renderScale, 1),
                    height: max(CGFloat(composition.height) * renderScale, 1)
                )
                let sourceFrameRate = TimelineTimebase.normalizedFrameRate(composition.frameRate)
                guard let first = await loadVideoFrame(
                    sample.lowerFrame,
                    url: url,
                    mediaID: mediaID,
                    projectID: project.id,
                    renderSize: maximumSize,
                    frameRate: sourceFrameRate,
                    requestID: requestID,
                    cache: cache,
                    isRealTimePlayback: isRealTimePlayback
                ) else { return nil }
                guard sample.upperFrame != sample.lowerFrame, sample.blendFraction > 0 else { return first }
                guard let second = await loadVideoFrame(
                    sample.upperFrame,
                    url: url,
                    mediaID: mediaID,
                    projectID: project.id,
                    renderSize: maximumSize,
                    frameRate: sourceFrameRate,
                    requestID: requestID,
                    cache: cache,
                    isRealTimePlayback: isRealTimePlayback
                ) else { return first }
                let renderer = UIGraphicsImageRenderer(size: first.size)
                return renderer.image { _ in
                    let bounds = CGRect(origin: .zero, size: first.size)
                    first.draw(in: bounds)
                    second.draw(in: bounds, blendMode: .normal, alpha: CGFloat(min(max(sample.blendFraction, 0), 1)))
                }
            case .audio, .unknown, .precomposition, .shape, .text, .null, .adjustment, .group, .camera:
                return nil
            }
        case .shape:
            guard let shape = layer.shape else { return nil }
            let width = max(Int((CGFloat(composition.width) * renderScale).rounded(.up)), 1)
            let height = max(Int((CGFloat(composition.height) * renderScale).rounded(.up)), 1)
            let hasAnimatedOperators = shape.operators?.contains(where: { $0.isEnabled && $0.keyframes?.isEmpty == false }) == true
            let frameIdentity = hasAnimatedOperators ? "-frame-\(localFrame)" : ""
            let key = "shape-\(composition.id.uuidString)-r\(composition.revision)-\(Self.cacheFingerprint(shape))\(frameIdentity)-\(width)x\(height)"
            if let cached = rasterLayerCache.object(forKey: key as NSString) { return cached }
            let rendered = renderShape(shape, scale: renderScale, frame: localFrame)
            rasterLayerCache.setObject(rendered, forKey: key as NSString, cost: Self.imageCost(rendered))
            return rendered
        case .text:
            let text = layer.text ?? layer.name
            let style = layer.textStyle ?? TimelineTextStyle()
            let width = max(Int((CGFloat(composition.width) * renderScale).rounded(.up)), 1)
            let height = max(Int((CGFloat(composition.height) * renderScale).rounded(.up)), 1)
            let size = CGSize(width: width, height: height)
            let animators = (layer.textAnimators ?? []).filter(\.isEnabled)
            if !animators.isEmpty {
                let hasAnimatedAnimators = animators.contains { $0.keyframes?.isEmpty == false }
                let frameIdentity = hasAnimatedAnimators ? "-frame-\(localFrame)" : ""
                let descriptor = AnimatedTextRasterDescriptor(
                    text: text,
                    style: style,
                    animators: animators,
                    width: width,
                    height: height
                )
                let key = "animated-text-\(composition.id.uuidString)-r\(composition.revision)-\(Self.cacheFingerprint(descriptor))\(frameIdentity)"
                if let cached = rasterLayerCache.object(forKey: key as NSString) { return cached }
                let layout = textGlyphLayout(text, style: style, size: size)
                let rendered = renderAnimatedText(layout, animators: animators, frame: localFrame, scale: renderScale, size: size)
                rasterLayerCache.setObject(rendered, forKey: key as NSString, cost: Self.imageCost(rendered))
                return rendered
            }
            let key = "text-\(composition.id.uuidString)-r\(composition.revision)-\(Self.cacheFingerprint(TextRasterDescriptor(text: text, style: style, width: width, height: height)))"
            if let cached = rasterLayerCache.object(forKey: key as NSString) { return cached }
            let rendered = renderText(text, style: style, size: size)
            rasterLayerCache.setObject(rendered, forKey: key as NSString, cost: Self.imageCost(rendered))
            return rendered
        case .precomposition:
            guard let id = layer.precompositionID,
                  let nested = project.compositions.first(where: { $0.id == id }) else { return nil }
            let nestedFrame = TimelineFrameScheduler.nestedCompositionFrame(parentLocalFrame: localFrame, parentFrameRate: composition.frameRate, nestedFrameRate: nested.frameRate, nestedDurationFrames: TimelineEngine.timelineDurationFrames(for: nested))
            let nestedOutputSize = CGSize(width: max(CGFloat(nested.width) * renderScale, 1), height: max(CGFloat(nested.height) * renderScale, 1))
            let nestedCacheVariant = Self.cacheVariant(for: nested, project: project, renderScaleOverride: renderScale)
            if usePrecompositionCache {
                let cachedNestedFrame: UIImage?
                if isRealTimePlayback {
                    cachedNestedFrame = await cache.cachedPrecompositionFrame(
                        projectID: project.id,
                        compositionID: nested.id,
                        revision: nested.revision,
                        frame: nestedFrame,
                        cacheVariant: nestedCacheVariant
                    )
                } else {
                    cachedNestedFrame = await cache.precompositionFrame(
                        projectID: project.id,
                        compositionID: nested.id,
                        revision: nested.revision,
                        frame: nestedFrame,
                        cacheVariant: nestedCacheVariant
                    )
                }
                if let cachedNestedFrame {
                    return requestCoordinator.isCurrent(requestID) ? cachedNestedFrame : nil
                }
            }
            let rendered = await render(
                composition: nested,
                project: project,
                repository: repository,
                cache: cache,
                frame: nestedFrame,
                depth: depth + 1,
                outputSize: nestedOutputSize,
                renderScaleOverride: renderScale,
                usePrecompositionCache: usePrecompositionCache,
                requestID: requestID,
                isRealTimePlayback: isRealTimePlayback,
                textureQuality: textureQuality,
                usePreviewProxies: usePreviewProxies
            )
            guard requestCoordinator.isCurrent(requestID) else { return nil }
            if usePrecompositionCache, let rendered {
                await cache.cachePrecompositionFrame(
                    rendered,
                    projectID: project.id,
                    compositionID: nested.id,
                    revision: nested.revision,
                    frame: nestedFrame,
                    cacheVariant: nestedCacheVariant,
                    persistToDisk: !isRealTimePlayback
                )
            }
            return rendered
        case .null, .adjustment, .group, .camera:
            return nil
        }
    }


    private func loadVideoFrame(
        _ sourceFrame: Int,
        url: URL,
        mediaID: UUID,
        projectID: UUID,
        renderSize: CGSize,
        frameRate: Int,
        requestID: UUID,
        cache: PreviewFrameCache,
        isRealTimePlayback: Bool
    ) async -> UIImage? {
        let cached: UIImage?
        if isRealTimePlayback {
            cached = await cache.cachedMediaFrame(
                projectID: projectID,
                mediaID: mediaID,
                sourceFrame: sourceFrame,
                renderSize: renderSize
            )
        } else {
            cached = await cache.image(
                projectID: projectID,
                mediaID: mediaID,
                sourceFrame: sourceFrame,
                renderSize: renderSize
            )
        }
        if let cached {
            return requestCoordinator.isCurrent(requestID) ? cached : nil
        }
        guard requestCoordinator.isCurrent(requestID), !Task.isCancelled else { return nil }
        let decodeSignpostID = OSSignpostID(log: Self.performanceLog)
        os_signpost(.begin, log: Self.performanceLog, name: "PreviewVideoDecode", signpostID: decodeSignpostID,
                    "frame=%d media=%{public}@", sourceFrame, mediaID.uuidString as NSString)
        let decodedFrame = await videoFrameDecoder.image(
            at: url,
            frame: sourceFrame,
            frameRate: frameRate,
            maximumSize: renderSize
        )
        os_signpost(.end, log: Self.performanceLog, name: "PreviewVideoDecode", signpostID: decodeSignpostID)
        if let decoded = decodedFrame, requestCoordinator.isCurrent(requestID), !Task.isCancelled {
            await cache.cacheMediaFrame(
                decoded,
                projectID: projectID,
                mediaID: mediaID,
                frame: sourceFrame,
                renderSize: renderSize,
                persistToDisk: !isRealTimePlayback
            )
            return decoded
        }
        guard requestCoordinator.isCurrent(requestID), !Task.isCancelled else { return nil }
        let tolerance = isRealTimePlayback ? CMTime(value: 1, timescale: Int32(frameRate)) : .zero
        let key = url.path + "#\(Int(renderSize.width))x\(Int(renderSize.height))#fps-\(frameRate)#\(isRealTimePlayback ? "realtime" : "exact")"
        let generator = imageGenerator(for: key, assetURL: url, maximumSize: renderSize, tolerance: tolerance)
        do {
            let time = CMTime(value: Int64(max(sourceFrame, 0)), timescale: Int32(frameRate))
            let result = try await generator.image(at: time)
            guard requestCoordinator.isCurrent(requestID), !Task.isCancelled else { return nil }
            let decoded = UIImage(cgImage: result.image)
            await cache.cacheMediaFrame(
                decoded,
                projectID: projectID,
                mediaID: mediaID,
                frame: sourceFrame,
                renderSize: renderSize,
                persistToDisk: !isRealTimePlayback
            )
            return decoded
        } catch {
            return nil
        }
    }

    func makeCompositionLayerImage(
        _ source: CIImage,
        for layer: TimelineLayer,
        composition: TimelineComposition,
        frame: Int,
        renderScale: CGFloat,
        outputBounds: CGRect
    ) -> CIImage? {
        let canvas = CGSize(width: CGFloat(composition.width), height: CGFloat(composition.height))
        let transform = resolvedTransform(for: layer, composition: composition, frame: frame)
        let drawRect: CGRect
        if layer.source == .shape, let shape = layer.shape {
            drawRect = CGRect(
                x: canvas.width * CGFloat(transform.anchorX) - CGFloat(shape.width) / 2,
                y: canvas.height * CGFloat(transform.anchorY) - CGFloat(shape.height) / 2,
                width: CGFloat(shape.width),
                height: CGFloat(shape.height)
            )
        } else {
            drawRect = CGRect(origin: .zero, size: canvas)
        }
        let pixelRect = CGRect(
            x: drawRect.minX * renderScale,
            y: drawRect.minY * renderScale,
            width: drawRect.width * renderScale,
            height: drawRect.height * renderScale
        )
        guard pixelRect.width > 0, pixelRect.height > 0,
              source.extent.width > 0, source.extent.height > 0 else { return nil }

        let resized = source.transformed(by: CGAffineTransform(
            scaleX: pixelRect.width / source.extent.width,
            y: pixelRect.height / source.extent.height
        ))
        var layerImage = resized.transformed(by: CGAffineTransform(
            translationX: pixelRect.minX - resized.extent.minX,
            y: pixelRect.minY - resized.extent.minY
        ))

        if let shadow = layer.shadow, shadow.isEnabled, shadow.opacity > 0 {
            let alphaMask = layerImage.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
            ])
            let blurred = alphaMask
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(shadow.blurRadius * Double(renderScale), 0)])
                .cropped(to: outputBounds)
            let shadowColor = CIColor(color: color(shadow.colorHex))
            let opacity = CGFloat(min(max(shadow.opacity, 0), 1))
            let coloredShadow = blurred.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: shadowColor.red, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: shadowColor.green, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: shadowColor.blue, w: 0),
                "inputAVector": CIVector(x: opacity, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
            ]).transformed(by: CGAffineTransform(
                translationX: CGFloat(shadow.offsetX) * renderScale,
                y: -CGFloat(shadow.offsetY) * renderScale
            )).cropped(to: outputBounds)
            layerImage = layerImage.composited(over: coloredShadow)
        }

        if let border = layer.border, border.width > 0 {
            let borderFormat = UIGraphicsImageRendererFormat()
            borderFormat.scale = 1
            let borderRenderer = UIGraphicsImageRenderer(size: pixelRect.size, format: borderFormat)
            let borderImage = borderRenderer.image { output in
                let rect = CGRect(origin: .zero, size: pixelRect.size).insetBy(
                    dx: CGFloat(border.width) * renderScale / 2,
                    dy: CGFloat(border.width) * renderScale / 2
                )
                let path = UIBezierPath(
                    roundedRect: rect,
                    cornerRadius: CGFloat(border.cornerRadius) * renderScale
                )
                output.cgContext.setStrokeColor(color(border.colorHex).cgColor)
                output.cgContext.setLineWidth(CGFloat(border.width) * renderScale)
                output.cgContext.addPath(path.cgPath)
                output.cgContext.strokePath()
            }
            if let cgImage = borderImage.cgImage {
                let borderCI = CIImage(cgImage: cgImage).transformed(by: CGAffineTransform(
                    translationX: pixelRect.minX,
                    y: pixelRect.minY
                ))
                layerImage = borderCI.composited(over: layerImage)
            }
        }

        let anchorX = canvas.width * CGFloat(transform.anchorX) * renderScale
        let anchorY = canvas.height * CGFloat(transform.anchorY) * renderScale
        let positionX = CGFloat(transform.positionX) * renderScale
        let positionY = CGFloat(transform.positionY) * renderScale
        let radians = CGFloat(transform.rotation * .pi / 180)
        let skewX = tan(CGFloat(transform.skewX * .pi / 180))
        let skewY = tan(CGFloat(transform.skewY * .pi / 180))
        let scaleX = CGFloat(transform.scaleX / 100)
        let scaleY = CGFloat(transform.scaleY / 100)
        let cosine = cos(radians)
        let sine = sin(radians)
        let a = scaleX * (cosine - sine * skewY)
        let b = scaleX * (sine + cosine * skewY)
        let c = scaleY * (cosine * skewX - sine)
        let d = scaleY * (sine * skewX + cosine)
        let tx = anchorX + positionX - a * anchorX - c * anchorY
        let ty = anchorY + positionY - b * anchorX - d * anchorY
        let ciTransform = CGAffineTransform(
            a: a,
            b: b,
            c: c,
            d: d,
            tx: tx,
            ty: ty
        )
        layerImage = layerImage.transformed(by: ciTransform).cropped(to: outputBounds)

        let opacity = CGFloat(min(max(transform.opacity / 100, 0), 1))
        if opacity < 1 {
            layerImage = layerImage.applyingFilter("CIColorMatrix", parameters: [
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: opacity)
            ]).cropped(to: outputBounds)
        }
        return layerImage
    }

    private func applyMatte(
        _ image: CIImage,
        matte: CIImage,
        mode: TimelineMatteMode,
        bounds: CGRect
    ) -> CIImage {
        var mask = matte
        if mode == .alpha || mode == .alphaInverted {
            mask = mask.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1)
            ])
        }
        if mode == .alphaInverted || mode == .lumaInverted {
            mask = mask.applyingFilter("CIColorInvert")
        }
        return image.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: CIImage(color: .clear).cropped(to: bounds),
            kCIInputMaskImageKey: mask
        ]).cropped(to: bounds)
    }

    private func blendLayer(
        _ foreground: CIImage,
        over background: CIImage,
        mode: TimelineBlendMode,
        bounds: CGRect
    ) -> CIImage {
        let filterName: String?
        switch mode {
        case .normal: filterName = nil
        case .multiply: filterName = "CIMultiplyBlendMode"
        case .screen: filterName = "CIScreenBlendMode"
        case .overlay: filterName = "CIOverlayBlendMode"
        case .darken: filterName = "CIDarkenBlendMode"
        case .lighten: filterName = "CILightenBlendMode"
        case .difference: filterName = "CIDifferenceBlendMode"
        case .add: filterName = "CIAdditionCompositing"
        }
        guard let filterName else { return foreground.composited(over: background).cropped(to: bounds) }
        return foreground.applyingFilter(filterName, parameters: [
            kCIInputBackgroundImageKey: background
        ]).cropped(to: bounds)
    }


    private func evaluatedTransform(for layer: TimelineLayer, frame: Int) -> TimelineTransform {
        var transform = layer.transform
        let anchor = TimelineGraphEngine.evaluate(keyframes: layer.keyframes, property: "anchor", at: frame, fallback: [transform.anchorX, transform.anchorY])
        let position = TimelineGraphEngine.evaluate(keyframes: layer.keyframes, property: "position", at: frame, fallback: [transform.positionX, transform.positionY])
        let scale = TimelineGraphEngine.evaluate(keyframes: layer.keyframes, property: "scale", at: frame, fallback: [transform.scaleX, transform.scaleY])
        let rotation = TimelineGraphEngine.evaluate(keyframes: layer.keyframes, property: "rotation", at: frame, fallback: [transform.rotation])
        let opacity = TimelineGraphEngine.evaluate(keyframes: layer.keyframes, property: "opacity", at: frame, fallback: [transform.opacity])
        let skew = TimelineGraphEngine.evaluate(keyframes: layer.keyframes, property: "skew", at: frame, fallback: [transform.skewX, transform.skewY])
        if anchor.count > 1 { transform.anchorX = anchor[0]; transform.anchorY = anchor[1] }
        if position.count > 1 { transform.positionX = position[0]; transform.positionY = position[1] }
        if scale.count > 1 { transform.scaleX = scale[0]; transform.scaleY = scale[1] }
        if let value = rotation.first { transform.rotation = value }
        if let value = opacity.first { transform.opacity = value }
        if skew.count > 1 { transform.skewX = skew[0]; transform.skewY = skew[1] }
        return transform
    }

    private func resolvedTransform(for layer: TimelineLayer, composition: TimelineComposition, frame: Int) -> TimelineTransform {
        var result = evaluatedTransform(for: layer, frame: frame)
        var parentID = layer.parentLayerID
        var visited = Set<UUID>()
        while let id = parentID, visited.insert(id).inserted,
              let parent = composition.layers.first(where: { $0.id == id }) {
            let parentTransform = evaluatedTransform(for: parent, frame: frame)
            let scaledX = result.positionX * parentTransform.scaleX / 100
            let scaledY = result.positionY * parentTransform.scaleY / 100
            let angle = parentTransform.rotation * .pi / 180
            result.positionX = parentTransform.positionX + scaledX * cos(angle) - scaledY * sin(angle)
            result.positionY = parentTransform.positionY + scaledX * sin(angle) + scaledY * cos(angle)
            result.scaleX *= parentTransform.scaleX / 100
            result.scaleY *= parentTransform.scaleY / 100
            result.rotation += parentTransform.rotation
            result.skewX += parentTransform.skewX
            result.skewY += parentTransform.skewY
            result.opacity = result.opacity * parentTransform.opacity / 100
            parentID = parent.parentLayerID
        }
        return result
    }

    private static func cgBlendMode(for mode: TimelineBlendMode) -> CGBlendMode {
        switch mode {
        case .normal: return .normal
        case .multiply: return .multiply
        case .screen: return .screen
        case .overlay: return .overlay
        case .darken: return .darken
        case .lighten: return .lighten
        case .difference: return .difference
        case .add: return .plusLighter
        }
    }

    private func renderShape(_ shape: TimelineShape, scale: CGFloat, frame: Int) -> UIImage {
        let scale = max(scale.isFinite ? scale : 1, 0.01)
        let size = CGSize(width: CGFloat(shape.width) * scale, height: CGFloat(shape.height) * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { output in
            let strokeWidth = CGFloat(shape.strokeWidth) * scale
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: strokeWidth / 2, dy: strokeWidth / 2)
            var scaledShape = shape
            scaledShape.cornerRadius *= Double(scale)
            scaledShape.strokeWidth *= Double(scale)
            let path = shapePath(scaledShape, rect: rect, frame: frame)
            let hasTrimPaths = shape.operators?.contains(where: { $0.isEnabled && $0.kind == .trimPaths }) == true
            if hasTrimPaths || shape.kind == .ring || shape.kind == .line || shape.kind == .path {
                output.cgContext.setStrokeColor(color(shape.strokeHex ?? shape.fillHex).cgColor)
                output.cgContext.setLineWidth(max(strokeWidth, min(size.width, size.height) * 0.01))
                output.cgContext.setLineCap(.round)
                output.cgContext.setLineJoin(.round)
                output.cgContext.addPath(path.cgPath)
                output.cgContext.strokePath()
                return
            }
            output.cgContext.setFillColor(color(shape.fillHex).cgColor)
            output.cgContext.addPath(path.cgPath)
            output.cgContext.drawPath(using: .fill)
            if let stroke = shape.strokeHex, shape.strokeWidth > 0 {
                output.cgContext.setStrokeColor(color(stroke).cgColor)
                output.cgContext.setLineWidth(strokeWidth)
                output.cgContext.addPath(path.cgPath)
                output.cgContext.strokePath()
            }
        }
    }

    private func shapePath(_ shape: TimelineShape, rect: CGRect, frame: Int) -> UIBezierPath {
        let basePath: UIBezierPath
        switch shape.kind {
        case .rectangle:
            basePath = UIBezierPath(rect: rect)
        case .roundedRectangle:
            basePath = UIBezierPath(roundedRect: rect, cornerRadius: CGFloat(shape.cornerRadius))
        case .ellipse, .ring:
            basePath = UIBezierPath(ovalIn: rect)
        case .line:
            let path = UIBezierPath()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            basePath = path
        case .path:
            let path = UIBezierPath()
            guard let first = shape.points.first else { return path }
            path.move(to: CGPoint(x: rect.minX + CGFloat(first[0]) * rect.width, y: rect.minY + CGFloat(first[1]) * rect.height))
            for point in shape.points.dropFirst() {
                path.addLine(to: CGPoint(x: rect.minX + CGFloat(point[0]) * rect.width, y: rect.minY + CGFloat(point[1]) * rect.height))
            }
            basePath = path
        default:
            let points = shape.points.count >= 3 ? shape.points : shape.kind.defaultPoints
            let path = UIBezierPath()
            guard let first = points.first else { return path }
            path.move(to: CGPoint(x: rect.minX + CGFloat(first[0]) * rect.width, y: rect.minY + CGFloat(first[1]) * rect.height))
            for point in points.dropFirst() {
                path.addLine(to: CGPoint(x: rect.minX + CGFloat(point[0]) * rect.width, y: rect.minY + CGFloat(point[1]) * rect.height))
            }
            path.close()
            basePath = path
        }

        var result = basePath
        for shapeOperator in shape.operators ?? [] where shapeOperator.isEnabled {
            guard shapeOperator.kind == .trimPaths else { continue }
            let start = TimelineGraphEngine.evaluate(
                keyframes: shapeOperator.keyframes ?? [],
                property: "trimStart",
                at: frame,
                fallback: [shapeOperator.startPercent]
            ).first ?? shapeOperator.startPercent
            let end = TimelineGraphEngine.evaluate(
                keyframes: shapeOperator.keyframes ?? [],
                property: "trimEnd",
                at: frame,
                fallback: [shapeOperator.endPercent]
            ).first ?? shapeOperator.endPercent
            let offset = TimelineGraphEngine.evaluate(
                keyframes: shapeOperator.keyframes ?? [],
                property: "trimOffset",
                at: frame,
                fallback: [shapeOperator.offsetPercent]
            ).first ?? shapeOperator.offsetPercent
            result = trimmedPath(result, startPercent: start, endPercent: end, offsetPercent: offset)
        }
        return result
    }

    private func trimmedPath(
        _ path: UIBezierPath,
        startPercent: Double,
        endPercent: Double,
        offsetPercent: Double
    ) -> UIBezierPath {
        if endPercent - startPercent >= 100 { return path }
        let points = flattenedPoints(path.cgPath)
        guard points.count > 1 else { return UIBezierPath() }
        let lengths = zip(points, points.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        let totalLength = lengths.reduce(0, +)
        guard totalLength > 0.001 else { return UIBezierPath() }

        func normalized(_ value: Double) -> Double {
            let remainder = value.truncatingRemainder(dividingBy: 100)
            return remainder < 0 ? remainder + 100 : remainder
        }
        let startUnit = normalized(startPercent + offsetPercent) / 100
        let endUnit = normalized(endPercent + offsetPercent) / 100
        if abs(startUnit - endUnit) < 0.000001 { return UIBezierPath() }
        let startDistance = CGFloat(startUnit) * totalLength
        let endDistance = CGFloat(endUnit) * totalLength
        let result = UIBezierPath()

        func appendRange(_ lower: CGFloat, _ upper: CGFloat) {
            guard upper > lower else { return }
            var distance: CGFloat = 0
            var hasStarted = false
            for index in lengths.indices {
                let segmentLength = lengths[index]
                let segmentEnd = distance + segmentLength
                let overlapStart = max(lower, distance)
                let overlapEnd = min(upper, segmentEnd)
                if overlapEnd > overlapStart, segmentLength > 0 {
                    let first = CGPoint.interpolate(
                        from: points[index],
                        to: points[index + 1],
                        fraction: (overlapStart - distance) / segmentLength
                    )
                    let last = CGPoint.interpolate(
                        from: points[index],
                        to: points[index + 1],
                        fraction: (overlapEnd - distance) / segmentLength
                    )
                    if !hasStarted {
                        result.move(to: first)
                        hasStarted = true
                    } else {
                        result.addLine(to: first)
                    }
                    result.addLine(to: last)
                }
                distance = segmentEnd
            }
        }

        if endDistance > startDistance {
            appendRange(startDistance, endDistance)
        } else {
            appendRange(startDistance, totalLength)
            appendRange(0, endDistance)
        }
        return result
    }

    private func flattenedPoints(_ path: CGPath) -> [CGPoint] {
        var points: [CGPoint] = []
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        func append(_ point: CGPoint) {
            if let last = points.last, hypot(point.x - last.x, point.y - last.y) < 0.001 { return }
            points.append(point)
        }
        path.applyWithBlock { elementPointer in
            let element = elementPointer.pointee
            switch element.type {
            case .moveToPoint:
                current = element.points[0]
                subpathStart = current
                append(current)
            case .addLineToPoint:
                current = element.points[0]
                append(current)
            case .addQuadCurveToPoint:
                let control = element.points[0]
                let end = element.points[1]
                let origin = current
                for step in 1...16 {
                    let t = CGFloat(step) / 16
                    append(CGPoint.quadratic(from: origin, control: control, to: end, t: t))
                }
                current = end
            case .addCurveToPoint:
                let control1 = element.points[0]
                let control2 = element.points[1]
                let end = element.points[2]
                let origin = current
                for step in 1...24 {
                    let t = CGFloat(step) / 24
                    append(CGPoint.cubic(from: origin, control1: control1, control2: control2, to: end, t: t))
                }
                current = end
            case .closeSubpath:
                append(subpathStart)
                current = subpathStart
            @unknown default:
                break
            }
        }
        return points
    }


    private func renderText(_ text: String, style: TimelineTextStyle, size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            let paragraph = NSMutableParagraphStyle()
            switch style.alignment {
            case .left: paragraph.alignment = .left
            case .center: paragraph.alignment = .center
            case .right: paragraph.alignment = .right
            }
            paragraph.lineSpacing = CGFloat(max(style.lineSpacing, 0))
            let fontSize = CGFloat(min(max(style.fontSize, 8), 512))
            let registeredFont = style.fontPostScriptName.flatMap { UIFont(name: $0, size: fontSize) }
                ?? style.fontFamilyName.flatMap { UIFont(name: $0, size: fontSize) }
            var font = registeredFont ?? UIFont.systemFont(ofSize: fontSize, weight: style.isBold ? .bold : .regular)
            if style.isItalic {
                if let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.traitItalic)) {
                    font = UIFont(descriptor: descriptor, size: fontSize)
                }
            }
            var attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color(style.colorHex),
                .paragraphStyle: paragraph,
                .kern: CGFloat(style.letterSpacing)
            ]
            if style.shadowEnabled {
                let shadow = NSShadow()
                shadow.shadowColor = UIColor.black.withAlphaComponent(0.75)
                shadow.shadowBlurRadius = 8
                shadow.shadowOffset = CGSize(width: 2, height: 3)
                attributes[.shadow] = shadow
            }
            let bounds = CGRect(x: 24, y: 24, width: size.width - 48, height: size.height - 48)
            (text as NSString).draw(in: bounds, withAttributes: attributes)
        }
    }

    private func textGlyphLayout(_ text: String, style: TimelineTextStyle, size: CGSize) -> TextGlyphLayoutBox {
        let key = Self.cacheFingerprint(TextRasterDescriptor(
            text: text,
            style: style,
            width: Int(size.width),
            height: Int(size.height)
        ))
        if let cached = textGlyphLayoutCache.object(forKey: key as NSString) { return cached }

        let attributes = textAttributes(style)
        let storage = NSTextStorage(attributedString: NSAttributedString(string: text, attributes: attributes))
        let layoutManager = NSLayoutManager()
        let textContainer = NSTextContainer(size: CGSize(width: max(size.width - 48, 1), height: max(size.height - 48, 1)))
        textContainer.lineFragmentPadding = 0
        layoutManager.addTextContainer(textContainer)
        storage.addLayoutManager(layoutManager)
        layoutManager.ensureLayout(for: textContainer)

        let source = text as NSString
        var items: [TextGlyphLayoutItem] = []
        var characterIndex = 0
        var location = 0
        while location < source.length {
            let characterRange = source.rangeOfComposedCharacterSequence(at: location)
            let glyphRange = layoutManager.glyphRange(forCharacterRange: characterRange, actualCharacterRange: nil)
            let glyphRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
            let character = source.substring(with: characterRange)
            if !character.trimmingCharacters(in: .newlines).isEmpty, !glyphRect.isNull, !glyphRect.isEmpty {
                items.append(TextGlyphLayoutItem(
                    text: character,
                    rect: glyphRect.offsetBy(dx: 24, dy: 24),
                    characterIndex: characterIndex
                ))
            }
            characterIndex += 1
            location = NSMaxRange(characterRange)
        }
        let result = TextGlyphLayoutBox(items: items, attributes: attributes, characterCount: max(characterIndex, 1))
        textGlyphLayoutCache.setObject(result, forKey: key as NSString)
        return result
    }

    private func textAttributes(_ style: TimelineTextStyle) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        switch style.alignment {
        case .left: paragraph.alignment = .left
        case .center: paragraph.alignment = .center
        case .right: paragraph.alignment = .right
        }
        paragraph.lineSpacing = CGFloat(max(style.lineSpacing, 0))
        let fontSize = CGFloat(min(max(style.fontSize, 8), 512))
        let registeredFont = style.fontPostScriptName.flatMap { UIFont(name: $0, size: fontSize) }
            ?? style.fontFamilyName.flatMap { UIFont(name: $0, size: fontSize) }
        var font = registeredFont ?? UIFont.systemFont(ofSize: fontSize, weight: style.isBold ? .bold : .regular)
        if style.isItalic,
           let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.traitItalic)) {
            font = UIFont(descriptor: descriptor, size: fontSize)
        }
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color(style.colorHex),
            .paragraphStyle: paragraph,
            .kern: CGFloat(style.letterSpacing)
        ]
        if style.shadowEnabled {
            let shadow = NSShadow()
            shadow.shadowColor = UIColor.black.withAlphaComponent(0.75)
            shadow.shadowBlurRadius = 8
            shadow.shadowOffset = CGSize(width: 2, height: 3)
            attributes[.shadow] = shadow
        }
        return attributes
    }

    private func renderAnimatedText(
        _ layout: TextGlyphLayoutBox,
        animators: [TimelineTextAnimator],
        frame: Int,
        scale: CGFloat,
        size: CGSize
    ) -> UIImage {
        let evaluatedAnimators = animators.map { animator in
            var selector = animator.rangeSelector
            selector.start = TimelineGraphEngine.evaluate(
                keyframes: animator.keyframes ?? [],
                property: "rangeStart",
                at: frame,
                fallback: [selector.start]
            ).first ?? selector.start
            selector.end = TimelineGraphEngine.evaluate(
                keyframes: animator.keyframes ?? [],
                property: "rangeEnd",
                at: frame,
                fallback: [selector.end]
            ).first ?? selector.end
            selector.offset = TimelineGraphEngine.evaluate(
                keyframes: animator.keyframes ?? [],
                property: "rangeOffset",
                at: frame,
                fallback: [selector.offset]
            ).first ?? selector.offset
            let opacity = TimelineGraphEngine.evaluate(
                keyframes: animator.keyframes ?? [],
                property: "opacity",
                at: frame,
                fallback: [animator.opacity]
            ).first ?? animator.opacity
            let position = TimelineGraphEngine.evaluate(
                keyframes: animator.keyframes ?? [],
                property: "position",
                at: frame,
                fallback: [animator.positionX, animator.positionY]
            )
            let scaleValues = TimelineGraphEngine.evaluate(
                keyframes: animator.keyframes ?? [],
                property: "scale",
                at: frame,
                fallback: [animator.scaleX, animator.scaleY]
            )
            let tracking = TimelineGraphEngine.evaluate(
                keyframes: animator.keyframes ?? [],
                property: "tracking",
                at: frame,
                fallback: [animator.tracking]
            ).first ?? animator.tracking
            return EvaluatedTextAnimator(
                id: animator.id,
                selector: selector,
                opacity: opacity,
                positionX: position.first ?? animator.positionX,
                positionY: position.count > 1 ? position[1] : animator.positionY,
                scaleX: scaleValues.first ?? animator.scaleX,
                scaleY: scaleValues.count > 1 ? scaleValues[1] : animator.scaleY,
                tracking: tracking
            )
        }

        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { output in
            var accumulatedTracking: [UUID: Double] = [:]
            for glyph in layout.items {
                var opacity = 1.0
                var offsetX = 0.0
                var offsetY = 0.0
                var scaleX = 1.0
                var scaleY = 1.0
                var trackingOffset = 0.0
                for animator in evaluatedAnimators {
                    let amount = textRangeAmount(
                        animator.selector,
                        characterIndex: glyph.characterIndex,
                        characterCount: layout.characterCount
                    )
                    trackingOffset += accumulatedTracking[animator.id] ?? 0
                    guard amount > 0 else { continue }
                    opacity *= 1 + (min(max(animator.opacity, 0), 100) / 100 - 1) * amount
                    offsetX += animator.positionX * amount
                    offsetY += animator.positionY * amount
                    scaleX *= max(0, 1 + (animator.scaleX / 100 - 1) * amount)
                    scaleY *= max(0, 1 + (animator.scaleY / 100 - 1) * amount)
                    accumulatedTracking[animator.id] = (accumulatedTracking[animator.id] ?? 0) + animator.tracking * amount
                }

                let glyphRect = glyph.rect.offsetBy(
                    dx: CGFloat(trackingOffset * Double(scale)),
                    dy: 0
                )
                let center = CGPoint(x: glyphRect.midX, y: glyphRect.midY)
                output.cgContext.saveGState()
                output.cgContext.translateBy(x: center.x + CGFloat(offsetX) * scale, y: center.y + CGFloat(offsetY) * scale)
                output.cgContext.scaleBy(x: CGFloat(scaleX), y: CGFloat(scaleY))
                output.cgContext.translateBy(x: -center.x, y: -center.y)
                output.cgContext.setAlpha(CGFloat(min(max(opacity, 0), 1)))
                (glyph.text as NSString).draw(in: glyphRect, withAttributes: layout.attributes)
                output.cgContext.restoreGState()
            }
        }
    }

    private func textRangeAmount(
        _ selector: TimelineTextRangeSelector,
        characterIndex: Int,
        characterCount: Int
    ) -> Double {
        selector.amount(atCharacterIndex: characterIndex, characterCount: characterCount)
    }

    private struct EvaluatedTextAnimator {
        let id: UUID
        let selector: TimelineTextRangeSelector
        let opacity: Double
        let positionX: Double
        let positionY: Double
        let scaleX: Double
        let scaleY: Double
        let tracking: Double
    }

    private struct TextRasterDescriptor: Codable {
        let text: String
        let style: TimelineTextStyle
        let width: Int
        let height: Int
    }

    private struct AnimatedTextRasterDescriptor: Codable {
        let text: String
        let style: TimelineTextStyle
        let animators: [TimelineTextAnimator]
        let width: Int
        let height: Int
    }

    private static func cacheFingerprint<Value: Encodable>(_ value: Value) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = (try? encoder.encode(value)) ?? Data()
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in data { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        return String(hash, radix: 16)
    }

    private static func imageCost(_ image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 1 }
        return cgImage.bytesPerRow * cgImage.height
    }

    private static func decodeImageThumbnail(at url: URL, maximumPixelSize: Int) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            autoreleasepool {
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: max(maximumPixelSize, 1),
                        kCGImageSourceShouldCache: true,
                        kCGImageSourceShouldCacheImmediately: true
                      ] as CFDictionary) else { return nil as UIImage? }
                return UIImage(cgImage: image)
            }
        }.value
    }

    private func color(_ hex: String) -> UIColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let value = UInt64(cleaned, radix: 16) ?? 0x57E99A
        let red = CGFloat((value >> 16) & 0xFF) / 255
        let green = CGFloat((value >> 8) & 0xFF) / 255
        let blue = CGFloat(value & 0xFF) / 255
        return UIColor(red: red, green: green, blue: blue, alpha: 1)
    }
}
