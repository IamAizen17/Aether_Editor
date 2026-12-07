import Combine
import UIKit

@MainActor
final class CompositionPreviewFrameStore: ObservableObject {
    struct Snapshot {
        let image: UIImage
        let frameIndex: Int
        let identityKey: String
        let sequence: UInt64
    }

    @Published private(set) var frame: Snapshot?
    private(set) var sequence: UInt64 = 0

    func publish(_ image: UIImage, frameIndex: Int, identityKey: String, sequence: UInt64) {
        guard sequence >= self.sequence else { return }
        self.sequence = sequence
        frame = Snapshot(
            image: image,
            frameIndex: max(frameIndex, 0),
            identityKey: identityKey,
            sequence: sequence
        )
    }

    func clear() {
        frame = nil
    }
}
