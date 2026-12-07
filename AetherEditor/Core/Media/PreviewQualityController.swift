import Foundation

final class PreviewQualityController {
    private let lock = NSLock()
    private let baseDimension: CGFloat
    private var currentDimension: CGFloat
    private var averageRenderDuration: Double?
    private var consecutiveFastFrames = 0
    private var consecutiveSlowFrames = 0

    init() {
        let lowMemoryDevice = ProcessInfo.processInfo.physicalMemory <= 4 * 1_024 * 1_024 * 1_024
        baseDimension = lowMemoryDevice ? 420 : 540
        currentDimension = baseDimension
    }

    func dimension() -> CGFloat {
        lock.lock()
        defer { lock.unlock() }
        let thermalLimit: CGFloat
        switch ProcessInfo.processInfo.thermalState {
        case .serious: thermalLimit = 360
        case .critical: thermalLimit = 270
        case .fair: thermalLimit = baseDimension * 0.85
        case .nominal: thermalLimit = baseDimension
        @unknown default: thermalLimit = 360
        }
        return min(currentDimension, thermalLimit)
    }

    func record(renderDuration: Double, frameRate: Int) {
        guard renderDuration.isFinite, renderDuration > 0 else { return }
        let targetFrameDuration = 1 / Double(max(frameRate, 24))
        lock.lock()
        defer { lock.unlock() }

        if let averageRenderDuration {
            self.averageRenderDuration = averageRenderDuration * 0.82 + renderDuration * 0.18
        } else {
            averageRenderDuration = renderDuration
        }

        guard let averageRenderDuration = self.averageRenderDuration else { return }
        if averageRenderDuration > targetFrameDuration * 1.12 {
            consecutiveSlowFrames += 1
            consecutiveFastFrames = 0
            if consecutiveSlowFrames >= 30 {
                currentDimension = max(currentDimension * 0.82, 270)
                consecutiveSlowFrames = 0
            }
        } else if averageRenderDuration < targetFrameDuration * 0.58 {
            consecutiveFastFrames += 1
            consecutiveSlowFrames = 0
            if consecutiveFastFrames >= 120 {
                currentDimension = min(currentDimension * 1.08, baseDimension)
                consecutiveFastFrames = 0
            }
        } else {
            consecutiveSlowFrames = 0
            consecutiveFastFrames = 0
        }
    }

    func reduceForMemoryPressure() {
        lock.lock()
        currentDimension = min(currentDimension, 360)
        averageRenderDuration = nil
        consecutiveFastFrames = 0
        consecutiveSlowFrames = 0
        lock.unlock()
    }
}
