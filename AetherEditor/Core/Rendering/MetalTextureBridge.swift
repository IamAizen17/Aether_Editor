import CoreGraphics
import CoreImage
import Foundation
import Metal
enum MetalTextureQuality {
    case preview
    case final

    var pixelFormat: MTLPixelFormat {
        switch self {
        case .preview: return .bgra8Unorm
        case .final: return .rgba16Float
        }
    }
}

enum MetalTextureBridgeError: LocalizedError {
    case metalUnavailable, invalidExtent, textureAllocationFailed, imageConversionFailed
    var errorDescription: String? {
        switch self {
        case .metalUnavailable: return "A Metal render context is required for package effects."
        case .invalidExtent: return "The source image has an invalid or unsupported extent."
        case .textureAllocationFailed: return "Unable to allocate the requested Metal texture format."
        case .imageConversionFailed: return "Unable to convert the Metal texture back to a Core Image frame."
        }
    }
}
final class MetalTextureBridge {
    static let pixelFormat: MTLPixelFormat = .rgba16Float
    func makeInputTexture(from image: CIImage, context: RenderContext) throws -> MTLTexture {
        guard context.backend != .cpu, context.metalDevice != nil,
              let imageContext = context.metalImageContext, let pool = context.texturePool,
              let colorSpace = CGColorSpace(name: CGColorSpace.linearSRGB) else { throw MetalTextureBridgeError.metalUnavailable }
        let extent = image.extent.integral
        guard !extent.isNull, !extent.isInfinite, extent.width.isFinite, extent.height.isFinite,
              extent.width > 0, extent.height > 0, extent.width <= CGFloat(Int.max), extent.height <= CGFloat(Int.max) else {
            throw MetalTextureBridgeError.invalidExtent
        }
        let width = Int(extent.width), height = Int(extent.height)
        guard let texture = pool.acquire(width: width, height: height, pixelFormat: context.texturePixelFormat,
            usage: [.shaderRead, .shaderWrite, .renderTarget], storageMode: .private) else {
            throw MetalTextureBridgeError.textureAllocationFailed
        }
        let normalized = image.cropped(to: extent).transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
        let topLeft = normalized.transformed(by: Self.verticalFlip(height: CGFloat(height)))
        imageContext.render(topLeft, to: texture, commandBuffer: nil,
            bounds: CGRect(x: 0, y: 0, width: width, height: height), colorSpace: colorSpace)
        return texture
    }
    func makeImage(from texture: MTLTexture) throws -> CIImage {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.linearSRGB),
              let image = CIImage(mtlTexture: texture, options: [.colorSpace: colorSpace]) else {
            throw MetalTextureBridgeError.imageConversionFailed
        }
        return image.transformed(by: Self.verticalFlip(height: CGFloat(texture.height)))
            .cropped(to: CGRect(x: 0, y: 0, width: texture.width, height: texture.height))
    }
    static func verticalFlip(height: CGFloat) -> CGAffineTransform {
        CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: height)
    }
}
struct PackageEffectNode {
    let package: CompiledEffectPackage
    let parameterOverrides: [String: Double]
    init(package: CompiledEffectPackage, parameterOverrides: [String: Double] = [:]) {
        self.package = package
        self.parameterOverrides = parameterOverrides
    }
}
final class MetalPackageEffectExecutor {
    private let bridge = MetalTextureBridge()
    func apply(_ image: CIImage, package: CompiledEffectPackage,
               parameterOverrides: [String: Double], context: RenderContext) throws -> CIImage {
        try apply(image, packages: [PackageEffectNode(package: package, parameterOverrides: parameterOverrides)], context: context)
    }

    func apply(_ image: CIImage, packages: [PackageEffectNode], context: RenderContext) throws -> CIImage {
        guard !packages.isEmpty else { return image }
        guard context.backend != .cpu, let device = context.metalDevice,
              let pipelineCache = context.pipelineCache, let dispatcher = context.computeDispatcher,
              let pool = context.texturePool else { throw MetalExecutionError.deviceUnavailable }

        let input = try bridge.makeInputTexture(from: image, context: context)
        var outputTextures: [MTLTexture] = []
        var retainedOutput: MTLTexture?
        var parameterBuffers: [MTLBuffer] = []
        defer {
            if input !== retainedOutput { pool.recycle(input) }
            for texture in outputTextures where texture !== retainedOutput {
                pool.recycle(texture)
            }
        }

        let commandBuffer = try dispatcher.makeCommandBuffer()
        var current = input
        for effect in packages {
            let parameters = try EffectShaderABI.packedParameters(
                for: effect.package.manifest,
                overrides: effect.parameterOverrides
            )
            let key = "\(effect.package.manifest.id):\(effect.package.manifest.version):\(effect.package.shaderDigest)"
            let pipeline = try pipelineCache.pipeline(
                library: effect.package.library,
                functionName: effect.package.manifest.entryPoint,
                cacheKey: key
            )
            guard let output = pool.acquire(
                width: input.width,
                height: input.height,
                pixelFormat: context.texturePixelFormat,
                usage: [.shaderRead, .shaderWrite],
                storageMode: .private
            ) else { throw MetalTextureBridgeError.textureAllocationFailed }
            outputTextures.append(output)
            let buffer: MTLBuffer? = parameters.withUnsafeBytes { bytes in
                guard let address = bytes.baseAddress else { return nil }
                return device.makeBuffer(bytes: address, length: bytes.count, options: .storageModeShared)
            }
            guard let buffer else {
                throw MetalExecutionError.commandExecutionFailed("Unable to allocate the effect parameter buffer.")
            }
            parameterBuffers.append(buffer)
            try dispatcher.encode(
                pipeline: pipeline,
                threadCount: MTLSize(width: output.width, height: output.height, depth: 1),
                textures: [0: current, 1: output],
                buffers: [0: buffer],
                into: commandBuffer
            )
            current = output
        }

        commandBuffer.commit()
        try dispatcher.waitForCompletion(commandBuffer)
        let outputImage = try bridge.makeImage(from: current)
        retainedOutput = current
        return outputImage
    }


    func applyAsync(_ image: CIImage, packages: [PackageEffectNode], context: RenderContext) async throws -> CIImage {
        guard !packages.isEmpty else { return image }
        guard context.backend != .cpu, let device = context.metalDevice,
              let pipelineCache = context.pipelineCache, let dispatcher = context.computeDispatcher,
              let pool = context.texturePool else { throw MetalExecutionError.deviceUnavailable }

        let input = try bridge.makeInputTexture(from: image, context: context)
        var outputTextures: [MTLTexture] = []
        var retainedOutput: MTLTexture?
        var parameterBuffers: [MTLBuffer] = []
        defer {
            if input !== retainedOutput { pool.recycle(input) }
            for texture in outputTextures where texture !== retainedOutput {
                pool.recycle(texture)
            }
        }

        let commandBuffer = try dispatcher.makeCommandBuffer()
        var current = input
        for effect in packages {
            let parameters = try EffectShaderABI.packedParameters(
                for: effect.package.manifest,
                overrides: effect.parameterOverrides
            )
            let key = "(effect.package.manifest.id):(effect.package.manifest.version):(effect.package.shaderDigest)"
            let pipeline = try pipelineCache.pipeline(
                library: effect.package.library,
                functionName: effect.package.manifest.entryPoint,
                cacheKey: key
            )
            guard let output = pool.acquire(
                width: input.width,
                height: input.height,
                pixelFormat: context.texturePixelFormat,
                usage: [.shaderRead, .shaderWrite],
                storageMode: .private
            ) else { throw MetalTextureBridgeError.textureAllocationFailed }
            outputTextures.append(output)
            let buffer: MTLBuffer? = parameters.withUnsafeBytes { bytes in
                guard let address = bytes.baseAddress else { return nil }
                return device.makeBuffer(bytes: address, length: bytes.count, options: .storageModeShared)
            }
            guard let buffer else {
                throw MetalExecutionError.commandExecutionFailed("Unable to allocate the effect parameter buffer.")
            }
            parameterBuffers.append(buffer)
            try dispatcher.encode(
                pipeline: pipeline,
                threadCount: MTLSize(width: output.width, height: output.height, depth: 1),
                textures: [0: current, 1: output],
                buffers: [0: buffer],
                into: commandBuffer
            )
            current = output
        }

        commandBuffer.commit()
        try await dispatcher.waitForCompletionAsync(commandBuffer)
        let outputImage = try bridge.makeImage(from: current)
        retainedOutput = current
        return outputImage
    }
}mport CoreGraphics
import CoreImage
import Foundation
import Metal
enum MetalTextureQuality {
    case preview
    case final

    var pixelFormat: MTLPixelFormat {
        switch self {
        case .preview: return .bgra8Unorm
        case .final: return .rgba16Float
        }
    }
}

enum MetalTextureBridgeError: LocalizedError {
    case metalUnavailable, invalidExtent, textureAllocationFailed, imageConversionFailed
    var errorDescription: String? {
        switch self {
        case .metalUnavailable: return "A Metal render context is required for package effects."
        case .invalidExtent: return "The source image has an invalid or unsupported extent."
        case .textureAllocationFailed: return "Unable to allocate the requested Metal texture format."
        case .imageConversionFailed: return "Unable to convert the Metal texture back to a Core Image frame."
        }
    }
}
final class MetalTextureBridge {
    static let pixelFormat: MTLPixelFormat = .rgba16Float
    func makeInputTexture(from image: CIImage, context: RenderContext) throws -> MTLTexture {
        guard context.backend != .cpu, context.metalDevice != nil,
              let imageContext = context.metalImageContext, let pool = context.texturePool,
              let colorSpace = CGColorSpace(name: CGColorSpace.linearSRGB) else { throw MetalTextureBridgeError.metalUnavailable }
        let extent = image.extent.integral
        guard !extent.isNull, !extent.isInfinite, extent.width.isFinite, extent.height.isFinite,
              extent.width > 0, extent.height > 0, extent.width <= CGFloat(Int.max), extent.height <= CGFloat(Int.max) else {
            throw MetalTextureBridgeError.invalidExtent
        }
        let width = Int(extent.width), height = Int(extent.height)
        guard let texture = pool.acquire(width: width, height: height, pixelFormat: context.texturePixelFormat,
            usage: [.shaderRead, .shaderWrite, .renderTarget], storageMode: .private) else {
            throw MetalTextureBridgeError.textureAllocationFailed
        }
        let normalized = image.cropped(to: extent).transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
        let topLeft = normalized.transformed(by: Self.verticalFlip(height: CGFloat(height)))
        imageContext.render(topLeft, to: texture, commandBuffer: nil,
            bounds: CGRect(x: 0, y: 0, width: width, height: height), colorSpace: colorSpace)
        return texture
    }
    func makeImage(from texture: MTLTexture) throws -> CIImage {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.linearSRGB),
              let image = CIImage(mtlTexture: texture, options: [.colorSpace: colorSpace]) else {
            throw MetalTextureBridgeError.imageConversionFailed
        }
        return image.transformed(by: Self.verticalFlip(height: CGFloat(texture.height)))
            .cropped(to: CGRect(x: 0, y: 0, width: texture.width, height: texture.height))
    }
    static func verticalFlip(height: CGFloat) -> CGAffineTransform {
        CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: height)
    }
}
struct PackageEffectNode {
    let package: CompiledEffectPackage
    let parameterOverrides: [String: Double]
    init(package: CompiledEffectPackage, parameterOverrides: [String: Double] = [:]) {
        self.package = package
        self.parameterOverrides = parameterOverrides
    }
}
final class MetalPackageEffectExecutor {
    private let bridge = MetalTextureBridge()
    func apply(_ image: CIImage, package: CompiledEffectPackage,
               parameterOverrides: [String: Double], context: RenderContext) throws -> CIImage {
        try apply(image, packages: [PackageEffectNode(package: package, parameterOverrides: parameterOverrides)], context: context)
    }

    func apply(_ image: CIImage, packages: [PackageEffectNode], context: RenderContext) throws -> CIImage {
        guard !packages.isEmpty else { return image }
        guard context.backend != .cpu, let device = context.metalDevice,
              let pipelineCache = context.pipelineCache, let dispatcher = context.computeDispatcher,
              let pool = context.texturePool else { throw MetalExecutionError.deviceUnavailable }

        let input = try bridge.makeInputTexture(from: image, context: context)
        var outputTextures: [MTLTexture] = []
        var retainedOutput: MTLTexture?
        var parameterBuffers: [MTLBuffer] = []
        defer {
            if input !== retainedOutput { pool.recycle(input) }
            for texture in outputTextures where texture !== retainedOutput {
                pool.recycle(texture)
            }
        }

        let commandBuffer = try dispatcher.makeCommandBuffer()
        var current = input
        for effect in packages {
            let parameters = try EffectShaderABI.packedParameters(
                for: effect.package.manifest,
                overrides: effect.parameterOverrides
            )
            let key = "\(effect.package.manifest.id):\(effect.package.manifest.version):\(effect.package.shaderDigest)"
            let pipeline = try pipelineCache.pipeline(
                library: effect.package.library,
                functionName: effect.package.manifest.entryPoint,
                cacheKey: key
            )
            guard let output = pool.acquire(
                width: input.width,
                height: input.height,
                pixelFormat: context.texturePixelFormat,
                usage: [.shaderRead, .shaderWrite],
                storageMode: .private
            ) else { throw MetalTextureBridgeError.textureAllocationFailed }
            outputTextures.append(output)
            let buffer: MTLBuffer? = parameters.withUnsafeBytes { bytes in
                guard let address = bytes.baseAddress else { return nil }
                return device.makeBuffer(bytes: address, length: bytes.count, options: .storageModeShared)
            }
            guard let buffer else {
                throw MetalExecutionError.commandExecutionFailed("Unable to allocate the effect parameter buffer.")
            }
            parameterBuffers.append(buffer)
            try dispatcher.encode(
                pipeline: pipeline,
                threadCount: MTLSize(width: output.width, height: output.height, depth: 1),
                textures: [0: current, 1: output],
                buffers: [0: buffer],
                into: commandBuffer
            )
            current = output
        }

        commandBuffer.commit()
        try dispatcher.waitForCompletion(commandBuffer)
        let outputImage = try bridge.makeImage(from: current)
        retainedOutput = current
        return outputImage
    }

    func applyAsync(_ image: CIImage, packages: [PackageEffectNode], context: RenderContext) async throws -> CIImage {
        guard !packages.isEmpty else { return image }
        guard context.backend != .cpu, let device = context.metalDevice,
              let pipelineCache = context.pipelineCache, let dispatcher = context.computeDispatcher,
              let pool = context.texturePool else { throw MetalExecutionError.deviceUnavailable }

        let input = try bridge.makeInputTexture(from: image, context: context)
        var outputTextures: [MTLTexture] = []
        var retainedOutput: MTLTexture?
        var parameterBuffers: [MTLBuffer] = []
        defer {
            if input !== retainedOutput { pool.recycle(input) }
            for texture in outputTextures where texture !== retainedOutput {
                pool.recycle(texture)
            }
        }

        let commandBuffer = try dispatcher.makeCommandBuffer()
        var current = input
        for effect in packages {
            let parameters = try EffectShaderABI.packedParameters(
                for: effect.package.manifest,
                overrides: effect.parameterOverrides
            )
            let key = "\(effect.package.manifest.id):\(effect.package.manifest.version):\(effect.package.shaderDigest)"
            let pipeline = try pipelineCache.pipeline(
                library: effect.package.library,
                functionName: effect.package.manifest.entryPoint,
                cacheKey: key
            )
            guard let output = pool.acquire(
                width: input.width,
                height: input.height,
                pixelFormat: context.texturePixelFormat,
                usage: [.shaderRead, .shaderWrite],
                storageMode: .private
            ) else { throw MetalTextureBridgeError.textureAllocationFailed }
            outputTextures.append(output)
            let buffer: MTLBuffer? = parameters.withUnsafeBytes { bytes in
                guard let address = bytes.baseAddress else { return nil }
                return device.makeBuffer(bytes: address, length: bytes.count, options: .storageModeShared)
            }
            guard let buffer else {
                throw MetalExecutionError.commandExecutionFailed("Unable to allocate the effect parameter buffer.")
            }
            parameterBuffers.append(buffer)
            try dispatcher.encode(
                pipeline: pipeline,
                threadCount: MTLSize(width: output.width, height: output.height, depth: 1),
                textures: [0: current, 1: output],
                buffers: [0: buffer],
                into: commandBuffer
            )
            current = output
        }

        commandBuffer.commit()
        try await dispatcher.waitForCompletionAsync(commandBuffer)
        let outputImage = try bridge.makeImage(from: current)
        retainedOutput = current
        return outputImage
    }

}
