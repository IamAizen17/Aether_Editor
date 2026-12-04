import CoreImage
import CoreGraphics
import Metal

enum RenderingBackend {
    case automatic
    case cpu
    case gpu
}

enum RenderContextError: Error {
    case gpuUnavailable
}

final class MetalDeviceManager {
    let device: MTLDevice?
    let commandQueue: MTLCommandQueue?
    let gpuImageContext: CIContext?
    let cpuImageContext: CIContext
    let shaderCompiler: MetalShaderCompiler?
    let pipelineCache: MetalPipelineCache?
    let texturePool: MetalTexturePool?
    let computeDispatcher: MetalComputeDispatcher?

    init(device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        self.device = device
        let queue = device?.makeCommandQueue()
        commandQueue = queue
        gpuImageContext = device.map {
            CIContext(mtlDevice: $0, options: [.cacheIntermediates: true])
        }
        cpuImageContext = CIContext(options: [.cacheIntermediates: false])
        shaderCompiler = device.map(MetalShaderCompiler.init(device:))
        pipelineCache = device.map(MetalPipelineCache.init(device:))
        texturePool = device.map { MetalTexturePool(device: $0) }
        computeDispatcher = queue.map(MetalComputeDispatcher.init(commandQueue:))
    }

    var isGPUAvailable: Bool {
        device != nil && commandQueue != nil && gpuImageContext != nil
    }

    func imageContext(for backend: RenderingBackend) throws -> CIContext {
        switch backend {
        case .cpu:
            return cpuImageContext
        case .gpu:
            guard let gpuImageContext else {
                throw RenderContextError.gpuUnavailable
            }
            return gpuImageContext
        case .automatic:
            return gpuImageContext ?? cpuImageContext
        }
    }

    func makeRenderContext(
        backend: RenderingBackend = .automatic,
        frameIndex: Int? = nil,
        renderSize: CGSize? = nil
    ) throws -> RenderContext {
        RenderContext(
            backend: backend,
            imageContext: try imageContext(for: backend),
            frameIndex: frameIndex,
            renderSize: renderSize
        )
    }
}

struct RenderContext {
    let backend: RenderingBackend
    let imageContext: CIContext
    let frameIndex: Int?
    let renderSize: CGSize?

    init(
        backend: RenderingBackend,
        imageContext: CIContext,
        frameIndex: Int? = nil,
        renderSize: CGSize? = nil
    ) {
        self.backend = backend
        self.imageContext = imageContext
        self.frameIndex = frameIndex
        self.renderSize = renderSize
    }
}
