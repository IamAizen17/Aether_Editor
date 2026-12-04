import Foundation

struct RenderRequestIdentity: Hashable {
    let projectID: UUID
    let compositionID: UUID
    let compositionRevision: Int
    let frame: Int
    let width: Int
    let height: Int
    let colourSpace: String
    let effectStackRevision: String
}

final class RenderRequestCoordinator {
    private let lock = NSLock()
    private var activeRequest: (id: UUID, identity: RenderRequestIdentity)?

    @discardableResult
    func begin(_ identity: RenderRequestIdentity) -> UUID {
        let id = UUID()
        lock.lock()
        activeRequest = (id, identity)
        lock.unlock()
        return id
    }

    func isCurrent(_ id: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return activeRequest?.id == id
    }

    func identity(for id: UUID) -> RenderRequestIdentity? {
        lock.lock()
        defer { lock.unlock() }
        guard activeRequest?.id == id else { return nil }
        return activeRequest?.identity
    }

    func finish(_ id: UUID) {
        lock.lock()
        if activeRequest?.id == id { activeRequest = nil }
        lock.unlock()
    }

    func cancel() {
        lock.lock()
        activeRequest = nil
        lock.unlock()
    }
}
