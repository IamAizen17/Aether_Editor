import CoreImage
import CoreGraphics
struct RenderGraph {
    typealias Operation = (CIImage, RenderContext) -> CIImage
    private enum Node { case operation(Operation); case package(PackageEffectNode) }
    private(set) var nodeCount = 0
    private var nodes: [Node] = []
    mutating func append(_ operation: @escaping Operation) { nodes.append(.operation(operation)); nodeCount += 1 }
    mutating func appendPackageEffect(
        _ package: CompiledEffectPackage,
        overrides: [String: Double] = [:],
        typedOverrides: [String: EffectParameterValue] = [:]
    ) {
        nodes.append(.package(PackageEffectNode(
            package: package,
            parameterOverrides: overrides,
            typedParameterOverrides: typedOverrides
        )))
        nodeCount += 1
    }
    func execute(input: CIImage, context: RenderContext) -> CIImage {
        (try? executeThrowing(input: input, context: context, packageExecutor: nil)) ?? input
    }

    func executeThrowing(input: CIImage, context: RenderContext,
                         packageExecutor: MetalPackageEffectExecutor?) throws -> CIImage {
        var output = input
        var index = 0
        while index < nodes.count {
            switch nodes[index] {
            case .operation(let operation):
                output = operation(output, context)
                index += 1
            case .package:
                guard let packageExecutor else { throw MetalExecutionError.deviceUnavailable }
                var batch: [PackageEffectNode] = []
                while index < nodes.count {
                    guard case .package(let effect) = nodes[index] else { break }
                    batch.append(effect)
                    index += 1
                }
                output = try packageExecutor.apply(output, packages: batch, context: context)
            }
        }
        return output
    }
    func executeThrowingAsync(input: CIImage, context: RenderContext,
                              packageExecutor: MetalPackageEffectExecutor) async throws -> CIImage {
        var output = input
        var index = 0
        while index < nodes.count {
            switch nodes[index] {
            case .operation(let operation):
                output = operation(output, context)
                index += 1
            case .package:
                var batch: [PackageEffectNode] = []
                while index < nodes.count {
                    guard case .package(let effect) = nodes[index] else { break }
                    batch.append(effect)
                    index += 1
                }
                output = try await packageExecutor.applyAsync(output, packages: batch, context: context)
            }
        }
        return output
    }

}
final class AetherRenderEngine {
    private let packageExecutor = MetalPackageEffectExecutor()
    func render(input: CIImage, graph: RenderGraph, context: RenderContext) -> CGImage? {
        try? renderThrowing(input: input, graph: graph, context: context)
    }
    func renderImageThrowing(input: CIImage, graph: RenderGraph, context: RenderContext) async throws -> CIImage {
        try await graph.executeThrowingAsync(input: input, context: context, packageExecutor: packageExecutor)
    }

    func renderThrowing(input: CIImage, graph: RenderGraph, context: RenderContext) throws -> CGImage? {
        let output = try graph.executeThrowing(input: input, context: context, packageExecutor: packageExecutor)
        let extent = output.extent.integral
        guard !extent.isNull, !extent.isInfinite, extent.width > 0, extent.height > 0 else { return nil }
        return context.imageContext.createCGImage(output, from: extent)
    }
}
