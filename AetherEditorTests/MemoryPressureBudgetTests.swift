import XCTest
@testable import AetherEditor

final class MemoryPressureBudgetTests: XCTestCase {
    private let megabyte = 1_024 * 1_024

    func testFallbackPreservesExistingDeviceClassBudgets() {
        let lowMemory = MemoryCacheBudgets.fallback(physicalMemory: 4 * 1_024 * 1_024 * 1_024)
        XCTAssertEqual(lowMemory.previewFrameBytes, 40 * megabyte)
        XCTAssertEqual(lowMemory.decodedFrameBytes, 24 * megabyte)
        XCTAssertEqual(lowMemory.metalTextureBytes, 32 * megabyte)

        let highMemory = MemoryCacheBudgets.fallback(physicalMemory: 6 * 1_024 * 1_024 * 1_024)
        XCTAssertEqual(highMemory.previewFrameBytes, 72 * megabyte)
        XCTAssertEqual(highMemory.decodedFrameBytes, 48 * megabyte)
        XCTAssertEqual(highMemory.metalTextureBytes, 64 * megabyte)
    }

    func testWarningAndCriticalPressureReduceEveryCacheBudget() {
        let normal = MemoryCacheBudgets.live(
            physicalMemory: 6 * 1_024 * 1_024 * 1_024,
            availableMemoryBytes: 2 * 1_024 * 1_024 * 1_024,
            pressure: .normal
        )
        let warning = MemoryCacheBudgets.live(
            physicalMemory: 6 * 1_024 * 1_024 * 1_024,
            availableMemoryBytes: 2 * 1_024 * 1_024 * 1_024,
            pressure: .warning
        )
        let critical = MemoryCacheBudgets.live(
            physicalMemory: 6 * 1_024 * 1_024 * 1_024,
            availableMemoryBytes: 2 * 1_024 * 1_024 * 1_024,
            pressure: .critical
        )

        XCTAssertLessThan(warning.previewFrameBytes, normal.previewFrameBytes)
        XCTAssertLessThan(warning.decodedFrameBytes, normal.decodedFrameBytes)
        XCTAssertLessThan(warning.metalTextureBytes, normal.metalTextureBytes)
        XCTAssertLessThan(critical.previewFrameBytes, warning.previewFrameBytes)
        XCTAssertLessThan(critical.decodedFrameBytes, warning.decodedFrameBytes)
        XCTAssertLessThan(critical.metalTextureBytes, warning.metalTextureBytes)
    }

    func testLiveAvailableMemoryChangesNormalBudgets() {
        let ample = MemoryCacheBudgets.live(
            physicalMemory: 6 * 1_024 * 1_024 * 1_024,
            availableMemoryBytes: 2 * 1_024 * 1_024 * 1_024
        )
        let constrained = MemoryCacheBudgets.live(
            physicalMemory: 6 * 1_024 * 1_024 * 1_024,
            availableMemoryBytes: 400 * megabyte
        )

        XCTAssertLessThan(constrained.previewFrameBytes, ample.previewFrameBytes)
        XCTAssertLessThan(constrained.decodedFrameBytes, ample.decodedFrameBytes)
        XCTAssertLessThan(constrained.metalTextureBytes, ample.metalTextureBytes)
    }

    func testCacheUsageReportsCombinedOccupancy() {
        let usage = MemoryCacheUsage(
            previewFrameBytes: 10 * megabyte,
            decodedFrameBytes: 5 * megabyte,
            metalTextureBytes: 7 * megabyte
        )
        XCTAssertEqual(usage.totalBytes, 22 * megabyte)
    }
}

@MainActor
final class MemoryPressureMonitorLifecycleTests: XCTestCase {
    func testExportLeasePreparesAndRestoresRegisteredEditorResources() {
        let monitor = MemoryPressureMonitor.shared
        var didPrepare = false
        var didRestore = false

        let registration = monitor.register(MemoryPressureParticipant(
            applyBudgets: { _ in },
            handleWarning: {},
            handleCritical: {},
            prepareForExport: { didPrepare = true },
            restoreAfterExport: { didRestore = true },
            purgePreviewCaches: {},
            purgeAllCaches: { await Task.yield() },
            cacheUsage: { .zero }
        ))

        let lease = monitor.prepareForExport()
        XCTAssertTrue(didPrepare)
        XCTAssertTrue(monitor.isPreparingForExport)

        monitor.restoreAfterExport(lease)
        XCTAssertTrue(didRestore)
        XCTAssertFalse(monitor.isPreparingForExport)
        monitor.unregister(registration)
    }
}
