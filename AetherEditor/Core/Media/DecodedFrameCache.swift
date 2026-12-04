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

final class DecodedFrameCache: ObservableObject {
    @Published private(set) var latestFrameIndex: Int?
    private let frames = NSCache<NSNumber, PixelBufferReference>()

    init() {
        frames.countLimit = 12
        frames.totalCostLimit = 48 * 1024 * 1024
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
