import AVFoundation
import Combine
import CoreVideo
import Foundation

private final class PixelBufferReference {
    let value: CVPixelBuffer

    init(_ value: CVPixelBuffer) {
        self.value = value
    }
}

@MainActor
final class DecodedFrameCache: ObservableObject {
    @Published private(set) var latestFrameIndex: Int?
    private let frames = NSCache<NSNumber, PixelBufferReference>()

    init() {
        let lowMemoryDevice = ProcessInfo.processInfo.physicalMemory <= 4 * 1_024 * 1_024 * 1_024
        frames.countLimit = lowMemoryDevice ? 6 : 12
        frames.totalCostLimit = lowMemoryDevice ? 24 * 1_024 * 1_024 : 48 * 1_024 * 1_024
    }

    func insert(_ pixelBuffer: CVPixelBuffer, for frame: Int) {
        let key = NSNumber(value: max(frame, 0))
        frames.setObject(PixelBufferReference(pixelBuffer), forKey: key, cost: CVPixelBufferGetDataSize(pixelBuffer))
        latestFrameIndex = key.intValue
    }

    func pixelBuffer(for frame: Int) -> CVPixelBuffer? {
        frames.object(forKey: NSNumber(value: max(frame, 0)))?.value
    }

    func removeAll() {
        frames.removeAllObjects()
        latestFrameIndex = nil
    }
}
