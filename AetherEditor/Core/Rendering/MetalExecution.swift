import Foundation
import Metal

enum MetalExecutionError: LocalizedError {
    case deviceUnavailable
    case commandQueueUnavailable
    case commandBufferUnavailable
    case computeEncoderUnavailable
    case pipelineUnavailable(String)
    case commandExecutionFailed(String)

    var errorDescription: String? {
        switch self {
        case .deviceUnavailable:
            return "Metal is not available on this device."
        case .commandQueueUnavailable:
            return "Unable to create a Metal command queue."
        case .commandBufferUnavailable:
            return "Unable to create a Metal command buffer."
        case .computeEncoderUnavailable:
            return "Unable to create a Metal compute encoder."
        case .pipelineUnavailable(let name):
            return "Unable to create the Metal compute pipeline for \(name)."
        case .commandExecutionFailed(let reason):
            return "Metal command execution failed: \(reason)"
        }
    }
}

final class MetalShaderCompiler {
    private let device: MTLDevice

    init(device: MTLDevice) {
        self.device = device
    }

    func compile(source: String, options: MTLCompileOptions? = nil) throws -> MTLLibrary {
        try device.makeLibrary(source: source, options: options)
    }
}

final class MetalPipelineCache {
    private let device: MTLDevice
    private let lock = NSLock()
    private var pipelines: [String: MTLComputePipelineState] = [:]

    init(device: MTLDevice) {
        self.device = device
    }

    func pipeline(
        library: MTLLibrary,
        functionName: String,
        cacheKey: String
    ) throws -> MTLComputePipelineState {
        lock.lock()
        if let cached = pipelines[cacheKey] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let function = library.makeFunction(name: functionName),
              function.functionType == .kernel else {
            throw MetalExecutionError.pipelineUnavailable(functionName)
        }
        let compiled = try device.makeComputePipelineState(function: function)

        lock.lock()
        defer { lock.unlock() }
        if let cached = pipelines[cacheKey] {
            return cached
        }
        pipelines[cacheKey] = compiled
        return compiled
    }

    func removePipeline(for cacheKey: String) {
        lock.lock()
        pipelines.removeValue(forKey: cacheKey)
        lock.unlock()
    }

    func removeAll() {
        lock.lock()
        pipelines.removeAll(keepingCapacity: false)
        lock.unlock()
    }
}

final class MetalTexturePool {
    private struct Key: Hashable {
        let width: Int
        let height: Int
        let pixelFormat: UInt
        let usage: UInt
        let storageMode: UInt
    }

    private let device: MTLDevice
    private let lock = NSLock()
    private let maximumPooledTextures: Int
    private var available: [Key: [MTLTexture]] = [:]
    private var pooledCount = 0

    init(device: MTLDevice, maximumPooledTextures: Int = 24) {
        self.device = device
        self.maximumPooledTextures = max(maximumPooledTextures, 0)
    }

    func acquire(
        width: Int,
        height: Int,
        pixelFormat: MTLPixelFormat = .bgra8Unorm,
        usage: MTLTextureUsage = [.shaderRead, .shaderWrite],
        storageMode: MTLStorageMode = .private
    ) -> MTLTexture? {
        guard width > 0, height > 0 else { return nil }
        let key = Key(
            width: width,
            height: height,
            pixelFormat: pixelFormat.rawValue,
            usage: usage.rawValue,
            storageMode: storageMode.rawValue
        )

        lock.lock()
        if var textures = available[key], let texture = textures.popLast() {
            pooledCount -= 1
            available[key] = textures.isEmpty ? nil : textures
            lock.unlock()
            return texture
        }
        lock.unlock()

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: pixelFormat,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.usage = usage
        descriptor.storageMode = storageMode
        return device.makeTexture(descriptor: descriptor)
    }

    func recycle(_ texture: MTLTexture) {
        let descriptor = texture.descriptor
        let key = Key(
            width: texture.width,
            height: texture.height,
            pixelFormat: texture.pixelFormat.rawValue,
            usage: descriptor.usage.rawValue,
            storageMode: descriptor.storageMode.rawValue
        )

        lock.lock()
        defer { lock.unlock() }
        guard pooledCount < maximumPooledTextures else { return }
        available[key, default: []].append(texture)
        pooledCount += 1
    }

    func removeAll() {
        lock.lock()
        available.removeAll(keepingCapacity: false)
        pooledCount = 0
        lock.unlock()
    }
}

final class MetalComputeDispatcher {
    private let commandQueue: MTLCommandQueue

    init(commandQueue: MTLCommandQueue) {
        self.commandQueue = commandQueue
    }

    @discardableResult
    func dispatch(
        pipeline: MTLComputePipelineState,
        threadCount: MTLSize,
        textures: [Int: MTLTexture] = [:],
        buffers: [Int: MTLBuffer] = [:],
        waitUntilCompleted: Bool = false
    ) throws -> MTLCommandBuffer {
        guard threadCount.width > 0, threadCount.height > 0, threadCount.depth > 0 else {
            throw MetalExecutionError.commandExecutionFailed("Thread dimensions must be positive.")
        }
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            throw MetalExecutionError.commandBufferUnavailable
        }
        guard let encoder = commandBuffer.makeComputeCommandEncoder() else {
            throw MetalExecutionError.computeEncoderUnavailable
        }

        encoder.setComputePipelineState(pipeline)
        for (index, texture) in textures {
            encoder.setTexture(texture, index: index)
        }
        for (index, buffer) in buffers {
            encoder.setBuffer(buffer, offset: 0, index: index)
        }

        let width = pipeline.threadExecutionWidth
        let height = max(1, pipeline.maxTotalThreadsPerThreadgroup / max(width, 1))
        encoder.dispatchThreads(
            threadCount,
            threadsPerThreadgroup: MTLSize(width: width, height: height, depth: 1)
        )
        encoder.endEncoding()
        commandBuffer.commit()

        if waitUntilCompleted {
            commandBuffer.waitUntilCompleted()
            if commandBuffer.status == .error {
                throw MetalExecutionError.commandExecutionFailed(
                    commandBuffer.error?.localizedDescription ?? "Unknown GPU error."
                )
            }
        }
        return commandBuffer
    }
}
