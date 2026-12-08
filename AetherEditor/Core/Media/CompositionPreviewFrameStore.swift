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

    func publish(_ pixelBuffer: CVPixelBuffer, frameIndex: Int, identityKey: String, sequence: UInt64) {
        // Preserve the original monotonic sequence rejection contract.
        guard sequence >= self.sequence else { return }
        let signpostID = OSSignpostID(log: Self.performanceLog)
        os_signpost(.event, log: Self.performanceLog, name: "PreviewPixelBufferPublished", signpostID: signpostID,
                    "frame=%d width=%d height=%d", frameIndex,
                    CVPixelBufferGetWidth(pixelBuffer), CVPixelBufferGetHeight(pixelBuffer))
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
