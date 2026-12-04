import CoreImage
import CoreImage.CIFilterBuiltins
import Metal
import UIKit

enum RenderingBackend {
    case automatic
    case cpu
    case gpu
}

final class MetalEffectRenderer {
    private let device: MTLDevice?
    private let gpuContext: CIContext?
    private let cpuContext = CIContext(options: [.cacheIntermediates: false])

    init(device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        self.device = device
        gpuContext = device.map { CIContext(mtlDevice: $0, options: [.cacheIntermediates: true]) }
    }

    var isGPUAvailable: Bool { device != nil && gpuContext != nil }

    func render(image: UIImage, effects: [TimelineEffect], backend: RenderingBackend = .automatic) -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        var output = CIImage(cgImage: cgImage)
        let context: CIContext
        switch backend {
        case .cpu:
            context = cpuContext
        case .gpu:
            guard let gpuContext else { return nil }
            context = gpuContext
        case .automatic:
            context = gpuContext ?? cpuContext
        }

        for effect in effects where effect.isEnabled {
            switch effect.kind {
            case .radialBlur:
                let filter = CIFilter.zoomBlur()
                filter.inputImage = output
                filter.amount = Float(min(max(effect.parameters["radius"] ?? 18, 0), 100))
                filter.center = CGPoint(x: output.extent.midX, y: output.extent.midY)
                guard let result = filter.outputImage?.cropped(to: output.extent) else { continue }
                output = result
            case .gaussianBlur:
                let filter = CIFilter.gaussianBlur()
                filter.inputImage = output
                filter.radius = Float(min(max(effect.parameters["radius"] ?? 8, 0), 80))
                guard let result = filter.outputImage?.cropped(to: output.extent) else { continue }
                output = result
            case .brightnessContrast:
                let filter = CIFilter.colorControls()
                filter.inputImage = output
                filter.brightness = Float(min(max(effect.parameters["brightness"] ?? 0, -1), 1))
                filter.contrast = Float(min(max(effect.parameters["contrast"] ?? 1, 0), 3))
                guard let result = filter.outputImage?.cropped(to: output.extent) else { continue }
                output = result
            case .saturation:
                let filter = CIFilter.colorControls()
                filter.inputImage = output
                filter.saturation = Float(min(max(effect.parameters["saturation"] ?? 1, 0), 2))
                guard let result = filter.outputImage?.cropped(to: output.extent) else { continue }
                output = result
            case .vignette:
                let filter = CIFilter.vignette()
                filter.inputImage = output
                filter.intensity = Float(min(max(effect.parameters["intensity"] ?? 0.7, 0), 2))
                filter.radius = Float(min(max(effect.parameters["radius"] ?? 1.2, 0), 3))
                guard let result = filter.outputImage?.cropped(to: output.extent) else { continue }
                output = result
            case .hueShift:
                let filter = CIFilter.hueAdjust()
                filter.inputImage = output
                filter.angle = Float((effect.parameters["angle"] ?? 0) * .pi / 180)
                guard let result = filter.outputImage?.cropped(to: output.extent) else { continue }
                output = result
            case .colorInvert:
                let filter = CIFilter.colorInvert()
                filter.inputImage = output
                guard let result = filter.outputImage?.cropped(to: output.extent) else { continue }
                output = result
            }
        }
        guard let rendered = context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: rendered, scale: image.scale, orientation: image.imageOrientation)
    }
}
