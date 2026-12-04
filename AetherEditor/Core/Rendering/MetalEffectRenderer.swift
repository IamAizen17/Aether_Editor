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
    private let cpuContext = CIContext(options: [.useSoftwareRenderer: true])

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
                let filter = CIFilter.radialBlur()
                filter.inputImage = output
                filter.radius = Float(min(max(effect.parameters["radius"] ?? 18, 0), 100))
                filter.center = CGPoint(x: output.extent.midX, y: output.extent.midY)
                guard let result = filter.outputImage?.cropped(to: output.extent) else { continue }
                output = result
            }
        }
        guard let rendered = context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: rendered, scale: image.scale, orientation: image.imageOrientation)
    }
}
