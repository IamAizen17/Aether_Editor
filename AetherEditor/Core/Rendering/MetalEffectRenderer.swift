import CoreImage
import CoreImage.CIFilterBuiltins
import Metal
import UIKit

final class MetalEffectRenderer {
    private let deviceManager: MetalDeviceManager
    private let renderEngine = AetherRenderEngine()

    init(device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        deviceManager = MetalDeviceManager(device: device)
    }

    var isGPUAvailable: Bool { deviceManager.isGPUAvailable }

    func render(
        image: UIImage,
        effects: [TimelineEffect],
        packageEffects: [PackageEffectNode] = [],
        backend: RenderingBackend = .automatic
    ) -> UIImage? {
        try? renderThrowing(image: image, effects: effects, packageEffects: packageEffects, backend: backend)
    }

    func renderThrowing(
        image: UIImage,
        effects: [TimelineEffect],
        packageEffects: [PackageEffectNode] = [],
        backend: RenderingBackend = .automatic
    ) throws -> UIImage? {
        guard let cgImage = image.cgImage,
              let context = try? deviceManager.makeRenderContext(backend: backend) else {
            return nil
        }

        var graph = RenderGraph()
        for effect in effects where effect.isEnabled {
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
        for packageEffect in packageEffects {
            graph.appendPackageEffect(packageEffect.package, overrides: packageEffect.parameterOverrides)
        }

        guard let rendered = try renderEngine.renderThrowing(
            input: CIImage(cgImage: cgImage),
            graph: graph,
            context: context
        ) else {
            return nil
        }
        return UIImage(cgImage: rendered, scale: image.scale, orientation: image.imageOrientation)
    }
}
