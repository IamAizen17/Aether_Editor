import CoreImage
import CoreVideo
import XCTest
@testable import AetherEditor

@MainActor
final class CompositionPreviewFrameStoreTests: XCTestCase {
    func testPublishCreatesGPUConsumablePixelBufferAndRejectsStaleSequence() {
        let store = CompositionPreviewFrameStore()
        let firstImage = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 32, height: 24))
        store.publish(firstImage, frameIndex: 12, identityKey: "composition", sequence: 4)

        let firstSnapshot = store.frame
        XCTAssertNotNil(firstSnapshot)
        XCTAssertEqual(firstSnapshot?.frameIndex, 12)
        XCTAssertEqual(firstSnapshot?.sequence, 4)
        XCTAssertEqual(firstSnapshot.map { CVPixelBufferGetWidth($0.pixelBuffer) }, 32)
        XCTAssertEqual(firstSnapshot.map { CVPixelBufferGetHeight($0.pixelBuffer) }, 24)

        let staleImage = CIImage(color: .blue).cropped(to: CGRect(x: 0, y: 0, width: 16, height: 16))
        store.publish(staleImage, frameIndex: 9, identityKey: "stale", sequence: 3)

        XCTAssertEqual(store.frame?.sequence, 4)
        XCTAssertEqual(store.frame?.identityKey, "composition")
    }

    func testClearDoesNotResetSequenceWatermark() {
        let store = CompositionPreviewFrameStore()
        let image = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 8, height: 8))
        store.publish(image, frameIndex: 1, identityKey: "first", sequence: 8)
        store.clear()
        store.publish(image, frameIndex: 2, identityKey: "stale", sequence: 7)

        XCTAssertNil(store.frame)
        XCTAssertEqual(store.sequence, 8)
    }

    func testPublishNotifiesMetalSurfaceObserversWithoutObservableObjectPublishing() {
        let store = CompositionPreviewFrameStore()
        var notifications = 0
        let token = store.observe { notifications += 1 }
        defer { store.removeObserver(token) }

        let image = CIImage(color: .green).cropped(to: CGRect(x: 0, y: 0, width: 8, height: 8))
        store.publish(image, frameIndex: 1, identityKey: "composition", sequence: 1)
        XCTAssertEqual(notifications, 1)
        store.clear()
        XCTAssertEqual(notifications, 2)
    }
}
