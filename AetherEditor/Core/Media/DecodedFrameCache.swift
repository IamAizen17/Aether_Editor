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
    private var initialMemoryCostLimit = 48 * 1_024 * 1_024
    private var frameCosts: [Int: Int] = [:]
    private var frameAccessOrder: [Int] = []

    var memoryCostBytes: Int {
        frameCosts.reduce(0) { total, entry in
            total + (frames.object(forKey: NSNumber(value: entry.key)) == nil ? 0 : entry.value)
        }
    }

    init() {
        let lowMemoryDevice = ProcessInfo.processInfo.physicalMemory <= 4 * 1_024 * 1_024 * 1_024
        frames.countLimit = lowMemoryDevice ? 6 : 12
        initialMemoryCostLimit = lowMemoryDevice ? 24 * 1_024 * 1_024 : 48 * 1_024 * 1_024
        frames.totalCostLimit = initialMemoryCostLimit
    }

    func insert(_ pixelBuffer: CVPixelBuffer, for frame: Int) {
        let key = NSNumber(value: max(frame, 0))
        let cost = CVPixelBufferGetDataSize(pixelBuffer)
        frames.setObject(PixelBufferReference(pixelBuffer), forKey: key, cost: cost)
        frameCosts[key.intValue] = cost
        touchFrame(key.intValue)
        latestFrameIndex = key.intValue
    }

    func pixelBuffer(for frame: Int) -> CVPixelBuffer? {
        let index = max(frame, 0)
        guard let value = frames.object(forKey: NSNumber(value: index))?.value else { return nil }
        touchFrame(index)
        return value
    }

    func updateMemoryBudget(bytes: Int) {
        let budget = max(bytes, 1)
        frames.totalCostLimit = budget
        trimMemory(to: budget)
    }

    func trimMemory(to bytes: Int) {
        let budget = max(bytes, 0)
        frames.totalCostLimit = max(budget, 1)
        while memoryCostBytes > budget, !frameAccessOrder.isEmpty {
            let oldest = frameAccessOrder.removeFirst()
            frames.removeObject(forKey: NSNumber(value: oldest))
            frameCosts.removeValue(forKey: oldest)
        }
        if let latestFrameIndex, frames.object(forKey: NSNumber(value: latestFrameIndex)) == nil {
            self.latestFrameIndex = frameAccessOrder.last
        }
    }

    func removeAll() {
        frames.removeAllObjects()
        frameCosts.removeAll()
        frameAccessOrder.removeAll()
        latestFrameIndex = nil
    }

    private func touchFrame(_ frame: Int) {
        frameAccessOrder.removeAll { $0 == frame }
        frameAccessOrder.append(frame)
    }
}
