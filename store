import CoreImage
import CoreVideo
import Foundation
import os

@MainActor
final class CompositionPreviewFrameStore {
    struct Snapshot {
        let pixelBuffer: CVPixelBuffer
        let frameIndex: Int
        let identityKey: String
        let sequence: UInt64
    }

    private static let context = CIContext(options: [.cacheIntermediates: false])
    private static let colorSpace = CGColorSpaceCreateDeviceRGB()
    private static let performanceLog = OSLog(
        subsystem: Bundle.main.bundleIdentifier ?? "com.aether.editor",
        category: "PreviewPerformance"
    )

    private(set) var frame: Snapshot?
    private(set) var sequence: UInt64 = 0
    private var observers: [UUID: () -> Void] = [:]

    @discardableResult
    func observe(_ callback: @escaping () -> Void) -> UUID {
        let id = UUID()
        observers[id] = callback
        return id
    }

    func removeObserver(_ id: UUID) {
        observers.removeValue(forKey: id)
    }

    func publish(_ image: CIImage, frameIndex: Int, identityKey: String, sequence: UInt64) {
        // Keep the established monotonic sequence rejection contract unchanged.
        guard sequence >= self.sequence else { return }
        let extent = image.extent.integral
        guard !extent.isEmpty,
              extent.width.isFinite, extent.height.isFinite,
              extent.width > 0, extent.height > 0,
              extent.width <= CGFloat(Int32.max),
              extent.height <= CGFloat(Int32.max) else { return }

        var pixelBuffer: CVPixelBuffer?
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(extent.width),
            kCVPixelBufferHeightKey as String: Int(extent.height),
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        guard CVPixelBufferCreate(
            kCFAllocatorDefault,
            Int(extent.width),
            Int(extent.height),
            kCVPixelFormatType_32BGRA,
            attributes as CFDictionary,
            &pixelBuffer
        ) == kCVReturnSuccess, let pixelBuffer else { return }

        let signpostID = OSSignpostID(log: Self.performanceLog)
        os_signpost(.begin, log: Self.performanceLog, name: "PreviewPixelBufferPublish", signpostID: signpostID, "frame=%d", frameIndex)
        Self.context.render(image, to: pixelBuffer, bounds: extent, colorSpace: Self.colorSpace)
        os_signpost(.end, log: Self.performanceLog, name: "PreviewPixelBufferPublish", signpostID: signpostID)

        self.sequence = sequence
        frame = Snapshot(
            pixelBuffer: pixelBuffer,
            frameIndex: max(frameIndex, 0),
            identityKey: identityKey,
            sequence: sequence
        )
        Array(observers.values).forEach { $0() }
    }

    func clear() {
        frame = nil
        Array(observers.values).forEach { $0() }
    }
}
