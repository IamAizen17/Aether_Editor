import CoreVideo
import XCTest
@testable import AetherEditor

@MainActor
final class CompositionPreviewFrameStoreTests: XCTestCase {
    private func makePixelBuffer(width: Int = 32, height: Int = 24) throws -> CVPixelBuffer {
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &pixelBuffer)
        XCTAssertEqual(status, kCVReturnSuccess)
        guard let pixelBuffer else { throw NSError(domain: "CompositionPreviewFrameStoreTests", code: Int(status)) }
        return pixelBuffer
    }

    func testPublishRetainsPixelBufferAndRejectsStaleSequence() throws {
        let store = CompositionPreviewFrameStore()
        let first = try makePixelBuffer()
        store.publish(first, frameIndex: 12, identityKey: "composition", sequence: 4)

        XCTAssertEqual(store.frame?.frameIndex, 12)
        XCTAssertEqual(store.frame?.sequence, 4)
        XCTAssertEqual(store.frame.map { CVPixelBufferGetWidth($0.pixelBuffer) }, 32)
        XCTAssertEqual(store.frame.map { CVPixelBufferGetHeight($0.pixelBuffer) }, 24)

        let stale = try makePixelBuffer(width: 16, height: 16)
        store.publish(stale, frameIndex: 9, identityKey: "stale", sequence: 3)
        XCTAssertEqual(store.frame?.sequence, 4)
        XCTAssertEqual(store.frame?.identityKey, "composition")
    }

    func testClearDoesNotResetSequenceWatermark() throws {
        let store = CompositionPreviewFrameStore()
        let pixelBuffer = try makePixelBuffer(width: 8, height: 8)
        store.publish(pixelBuffer, frameIndex: 1, identityKey: "first", sequence: 8)
        store.clear()
        store.publish(pixelBuffer, frameIndex: 2, identityKey: "stale", sequence: 7)
        XCTAssertNil(store.frame)
        XCTAssertEqual(store.sequence, 8)
    }

    func testPublishNotifiesSurfaceObservers() async throws {
        let store = CompositionPreviewFrameStore()
        let notification = expectation(description: "Published and cleared snapshots notify the Metal surface")
        notification.expectedFulfillmentCount = 2
        var notifications = 0
        let token = store.observe {
            notifications += 1
            notification.fulfill()
        }
        defer { store.removeObserver(token) }
        let pixelBuffer = try makePixelBuffer(width: 8, height: 8)
        store.publish(pixelBuffer, frameIndex: 1, identityKey: "composition", sequence: 1)
        store.clear()
        await fulfillment(of: [notification], timeout: 1)
        XCTAssertEqual(notifications, 2)
    }
}
