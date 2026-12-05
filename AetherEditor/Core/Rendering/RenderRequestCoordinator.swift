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
    private var activeRequests: [UUID: RenderRequestIdentity] = [:]

    @discardableResult
    func begin(_ identity: RenderRequestIdentity) -> UUID {
        let id = UUID()
        lock.lock()
        activeRequests[id] = identity
        lock.unlock()
        return id
    }

    func isCurrent(_ id: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return activeRequests[id] != nil
    }

    func identity(for id: UUID) -> RenderRequestIdentity? {
        lock.lock()
        defer { lock.unlock() }
        return activeRequests[id]
    }

    func finish(_ id: UUID) {
        lock.lock()
        activeRequests.removeValue(forKey: id)
        lock.unlock()
    }

    func cancel() {
        lock.lock()
        activeRequests.removeAll(keepingCapacity: true)
        lock.unlock()
    }
}
