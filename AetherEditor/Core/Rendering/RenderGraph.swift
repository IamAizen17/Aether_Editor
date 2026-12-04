import CoreImage
import CoreGraphics

struct RenderGraph {
    typealias Operation = (CIImage, RenderContext) -> CIImage

    private(set) var nodeCount = 0
    private var operations: [Operation] = []

    mutating func append(_ operation: @escaping Operation) {
        operations.append(operation)
        nodeCount += 1
    }

    func execute(input: CIImage, context: RenderContext) -> CIImage {
        operations.reduce(input) { image, operation in
            operation(image, context)
        }
    }
}

final class AetherRenderEngine {
    func render(
        input: CIImage,
        graph: RenderGraph,
        context: RenderContext
    ) -> CGImage? {
        let output = graph.execute(input: input, context: context)
        let extent = output.extent.integral
        guard !extent.isNull, !extent.isInfinite, extent.width > 0, extent.height > 0 else {
            return nil
        }
        return context.imageContext.createCGImage(output, from: extent)
    }
}
