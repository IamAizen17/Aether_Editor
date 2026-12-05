import XCTest
@testable import AetherEditor

@MainActor
final class CompositionPreviewFramePumpTests: XCTestCase {
    func testPumpNeverExceedsTwoInFlightAndDropsSupersededPendingFrames() async {
        let pump = CompositionPreviewFramePump()
        var startedFrames: [Int] = []
        var maximumObservedInFlight = 0

        let operation: @MainActor (Int, UUID) async -> Void = { frame, _ in
            startedFrames.append(frame)
            maximumObservedInFlight = max(maximumObservedInFlight, pump.inFlightCount)
            try? await Task.sleep(nanoseconds: 40_000_000)
        }

        pump.submit(frame: 10, operation: operation)
        pump.submit(frame: 11, operation: operation)
        pump.submit(frame: 12, operation: operation)
        pump.submit(frame: 13, operation: operation)

        try? await Task.sleep(nanoseconds: 180_000_000)

        XCTAssertLessThanOrEqual(maximumObservedInFlight, 2)
        XCTAssertEqual(pump.peakInFlightCount, 2)
        XCTAssertEqual(pump.droppedFrameCount, 1)
        XCTAssertEqual(startedFrames, [10, 11, 13])
        XCTAssertEqual(pump.inFlightCount, 0)
    }

    func testCancelInvalidatesPendingGeneration() async {
        let pump = CompositionPreviewFramePump()
        var completedFrames: [Int] = []
        pump.submit(frame: 1) { frame, _ in
            try? await Task.sleep(nanoseconds: 80_000_000)
            completedFrames.append(frame)
        }
        let oldGeneration = UUID()
        pump.cancelAll()
        XCTAssertFalse(pump.isCurrent(oldGeneration))
        XCTAssertEqual(pump.inFlightCount, 1)
        try? await Task.sleep(nanoseconds: 120_000_000)
        XCTAssertEqual(pump.inFlightCount, 0)
    }
}
