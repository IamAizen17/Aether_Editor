import CoreImage
import CoreImage.CIFilterBuiltins
import Metal
import UIKit

final class MetalEffectRenderer {
    private let deviceManager: MetalDeviceManager
    private let renderEngine = AetherRenderEngine()
    private let packageService: EffectPackageService?
    private let packageCacheLock = NSLock()
    private var bundledEffectPackages: [String: CompiledEffectPackage]?

    init(device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        deviceManager = MetalDeviceManager(device: device)
        packageService = try? EffectPackageService(device: device)
    }

    var isGPUAvailable: Bool { deviceManager.isGPUAvailable }
    var pooledTextureBytes: Int { deviceManager.pooledTextureBytes }

    func updateMemoryBudget(maximumPooledBytes: Int) {
        deviceManager.updateMemoryBudget(maximumPooledBytes: maximumPooledBytes)
    }

    func releaseResources() {
        deviceManager.clearCaches()
        reloadBundledEffectPackages()
    }

    func reloadBundledEffectPackages() {
        packageCacheLock.lock()
        bundledEffectPackages = nil
        packageCacheLock.unlock()
    }

    func render(
        image: UIImage,
        effects: [TimelineEffect],
        packageEffects: [PackageEffectNode] = [],
        atFrame: Int = 0,
        backend: RenderingBackend = .automatic,
        textureQuality: MetalTextureQuality = .preview
    ) -> UIImage? {
        try? renderThrowing(image: image, effects: effects, packageEffects: packageEffects, atFrame: atFrame, backend: backend, textureQuality: textureQuality)
    }

    func renderThrowing(
        image: UIImage,
        effects: [TimelineEffect],
        packageEffects: [PackageEffectNode] = [],
        atFrame: Int = 0,
        backend: RenderingBackend = .automatic,
        textureQuality: MetalTextureQuality = .preview,
        requestedOutputBounds: CGRect? = nil
    ) throws -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        let context = try deviceManager.makeRenderContext(backend: backend, textureQuality: textureQuality)
        let graph = try makeGraph(effects: effects, packageEffects: packageEffects, context: context, atFrame: atFrame)
        guard let rendered = try renderEngine.renderThrowing(
            input: CIImage(cgImage: cgImage),
            graph: graph,
            context: context,
            requestedOutputBounds: requestedOutputBounds
        ) else { return nil }
        return UIImage(cgImage: rendered, scale: image.scale, orientation: image.imageOrientation)
    }

    func renderImageThrowing(
        image: CIImage,
        effects: [TimelineEffect],
        packageEffects: [PackageEffectNode] = [],
        atFrame: Int = 0,
        backend: RenderingBackend = .automatic,
        textureQuality: MetalTextureQuality = .preview,
        requestedOutputBounds: CGRect? = nil
    ) async throws -> CIImage {
        let context = try deviceManager.makeRenderContext(backend: backend, textureQuality: textureQuality)
        let graph = try makeGraph(effects: effects, packageEffects: packageEffects, context: context, atFrame: atFrame)
        return try await renderEngine.renderImageThrowing(
            input: image,
            graph: graph,
            context: context,
            requestedOutputBounds: requestedOutputBounds
        )
    }

    private func makeGraph(
        effects: [TimelineEffect],
        packageEffects: [PackageEffectNode],
        context: RenderContext,
        atFrame: Int
    ) throws -> RenderGraph {
        let useMetalPackages = context.backend != .cpu && deviceManager.isGPUAvailable
        var graph = RenderGraph()
        if useMetalPackages {
            let enabledEffects = effects.filter(\.isEnabled)
            if !enabledEffects.isEmpty {
                let packages = try builtInEffectPackages()
                for effect in enabledEffects {
                    let packageID = effect.kind.builtInPackageID
                    guard let package = packages[packageID] else {
                        NSLog("Aether skipped unavailable built-in effect package %@", packageID)
                        continue
                    }
                    let typedOverrides: [String: EffectParameterValue] =
                        effect.kind == .radialBlur ? ["type": .enumeration("zoom")] : [:]
                    graph.appendPackageEffect(
                        package,
                        overrides: normalizedParameters(for: effect, manifest: package.manifest, atFrame: atFrame),
                        typedOverrides: typedOverrides
                    )
                }
            }
        } else {
            if !packageEffects.isEmpty {
                NSLog("Aether skipped \(packageEffects.count) custom package effect(s) because the Metal backend is unavailable.")
            }
            appendLegacyCoreImageEffects(effects, atFrame: atFrame, to: &graph)
        }
        if useMetalPackages {
            for packageEffect in packageEffects {
                graph.appendPackageEffect(packageEffect)
            }
        }
        return graph
    }

    private func builtInEffectPackages() throws -> [String: CompiledEffectPackage] {
        packageCacheLock.lock()
        let cached = bundledEffectPackages
        packageCacheLock.unlock()
        if let cached { return cached }

        guard let packageService else {
            throw EffectPackageError.fileOperation("Bundled effect storage is unavailable.")
        }
        let loaded = try packageService.bundledPackages()
            .filter { $0.manifest.id.hasPrefix("com.aether.builtin.") }
        var packages: [String: CompiledEffectPackage] = [:]
        for package in loaded {
            let identifier = package.manifest.id
            guard packages[identifier] == nil else {
                NSLog("Aether ignored duplicate bundled effect identifier %@", identifier)
                continue
            }
            packages[identifier] = package
        }

        packageCacheLock.lock()
        if bundledEffectPackages == nil {
            bundledEffectPackages = packages
        }
        let result = bundledEffectPackages ?? packages
        packageCacheLock.unlock()
        return result
    }

    private func normalizedParameters(
        for effect: TimelineEffect,
        manifest: EffectPackageManifest,
        atFrame frame: Int
    ) -> [String: Double] {
        let animatedParameters = effect.evaluatedParameters(atFrame: frame)
        return Dictionary(uniqueKeysWithValues: manifest.parameters.map { parameter in
            let supplied = animatedParameters[parameter.key] ?? parameter.defaultValue
            let value = supplied.isFinite ? supplied : parameter.defaultValue
            return (parameter.key, min(max(value, parameter.minimum), parameter.maximum))
        })
    }

    private func appendLegacyCoreImageEffects(_ effects: [TimelineEffect], atFrame frame: Int, to graph: inout RenderGraph) {
        for sourceEffect in effects where sourceEffect.isEnabled {
            var effect = sourceEffect
            effect.parameters = effect.evaluatedParameters(atFrame: frame)
            graph.append { input, _ in
                switch effect.kind {
                case .radialBlur:
                    let filter = CIFilter.zoomBlur()
                    filter.inputImage = input
                    filter.amount = Float(min(max(effect.parameters["radius"] ?? 18, 0), 100))
                    filter.center = CGPoint(x: input.extent.midX, y: input.extent.midY)
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                case .gaussianBlur:
                    let filter = CIFilter.gaussianBlur()
                    filter.inputImage = input
                    filter.radius = Float(min(max(effect.parameters["radius"] ?? 8, 0), 80))
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                case .brightnessContrast:
                    let filter = CIFilter.colorControls()
                    filter.inputImage = input
                    filter.brightness = Float(min(max(effect.parameters["brightness"] ?? 0, -1), 1))
                    filter.contrast = Float(min(max(effect.parameters["contrast"] ?? 1, 0), 3))
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                case .saturation:
                    let filter = CIFilter.colorControls()
                    filter.inputImage = input
                    filter.saturation = Float(min(max(effect.parameters["saturation"] ?? 1, 0), 2))
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                case .vignette:
                    let filter = CIFilter.vignette()
                    filter.inputImage = input
                    filter.intensity = Float(min(max(effect.parameters["intensity"] ?? 0.7, 0), 2))
                    filter.radius = Float(min(max(effect.parameters["radius"] ?? 1.2, 0), 3))
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                case .hueShift:
                    let filter = CIFilter.hueAdjust()
                    filter.inputImage = input
                    filter.angle = Float((effect.parameters["angle"] ?? 0) * .pi / 180)
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                case .colorInvert:
                    let filter = CIFilter.colorInvert()
                    filter.inputImage = input
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                }
            }
        }
    }
}
