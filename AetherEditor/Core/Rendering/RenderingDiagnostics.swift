import CoreImage
import Foundation
import Metal
import UIKit

struct MemoryPressureReport {
    let allocatedBytes: Int
    let physicalMemoryBytes: UInt64
    let duration: TimeInterval
    let recommendation: String

    var summary: String {
        let allocated = ByteCountFormatter.string(fromByteCount: Int64(allocatedBytes), countStyle: .memory)
        let total = ByteCountFormatter.string(fromByteCount: Int64(physicalMemoryBytes), countStyle: .memory)
        return "Allocated and released \(allocated) safely in \(String(format: "%.2f", duration)) s. Device RAM: \(total)."
    }
}

enum RenderingDiagnostics {
    static func measure(backend: RenderingBackend) -> String {
        let renderer = MetalEffectRenderer()
        if backend == .gpu && !renderer.isGPUAvailable {
            return "GPU rendering is unavailable because this device exposes no Metal device."
        }
        let image = makeTestImage()
        let effect = TimelineEffect(kind: .radialBlur, parameters: ["radius": 28])
        let warmup = renderer.render(image: image, effects: [effect], backend: backend)
        guard warmup != nil else { return "The radial-blur render failed on the selected backend." }
        let start = Date()
        var completed = 0
        for _ in 0..<5 {
            if renderer.render(image: image, effects: [effect], backend: backend) != nil {
                completed += 1
            }
        }
        let elapsed = Date().timeIntervalSince(start)
        guard completed == 5 else { return "Radial-blur rendering completed \(completed) of 5 frames." }
        let label = backend == .cpu ? "CPU" : "Metal GPU"
        return String(format: "%@ radial-blur render: 5 × 512² frames in %.3f s (%.1f ms/frame).", label, elapsed, elapsed * 200)
    }

    static func memoryPressureTest() -> MemoryPressureReport {
        let totalMemory = ProcessInfo.processInfo.physicalMemory
        let target = min(24 * 1_024 * 1_024, max(4 * 1_024 * 1_024, Int(totalMemory / 128)))
        let chunkSize = 1 * 1_024 * 1_024
        var allocations: [Data] = []
        let start = Date()
        var allocated = 0
        while allocated < target {
            let size = min(chunkSize, target - allocated)
            var chunk = Data(count: size)
            chunk.withUnsafeMutableBytes { buffer in
                guard let base = buffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
                for offset in stride(from: 0, to: size, by: 4096) {
                    base[offset] = UInt8(truncatingIfNeeded: offset / 4096)
                }
            }
            allocations.append(chunk)
            allocated += size
        }
        let elapsed = Date().timeIntervalSince(start)
        allocations.removeAll(keepingCapacity: false)

        let gpuBudget = MTLCreateSystemDefaultDevice()?.recommendedMaxWorkingSetSize ?? 0
        let recommendation: String
        if totalMemory <= 3 * 1_024 * 1_024 * 1_024 || (gpuBudget > 0 && gpuBudget < 256 * 1_024 * 1_024) {
            recommendation = "Quarter. Use a reduced preview resolution to preserve memory headroom."
        } else if totalMemory <= 6 * 1_024 * 1_024 * 1_024 || (gpuBudget > 0 && gpuBudget < 512 * 1_024 * 1_024) {
            recommendation = "Half. This is the balanced starting point for this device."
        } else {
            recommendation = "Full. The device passed the bounded memory test with a higher memory budget."
        }
        return MemoryPressureReport(allocatedBytes: allocated, physicalMemoryBytes: totalMemory, duration: elapsed, recommendation: recommendation)
    }

    private static func makeTestImage() -> UIImage {
        let size = CGSize(width: 512, height: 512)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            let cg = context.cgContext
            cg.setFillColor(UIColor.black.cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            for row in 0..<16 {
                for column in 0..<16 {
                    let red = CGFloat((row * 17) % 255) / 255
                    let green = CGFloat((column * 19) % 255) / 255
                    let blue = CGFloat(((row + column) * 11) % 255) / 255
                    cg.setFillColor(UIColor(red: red, green: green, blue: blue, alpha: 1).cgColor)
                    cg.fill(CGRect(x: column * 32, y: row * 32, width: 32, height: 32))
                }
            }
        }
    }
}
