import Foundation

enum MediaKind: String, Codable {
    case video
    case image
    case audio
    case unknown
}

struct MediaAsset: Codable, Identifiable, Equatable {
    var id: UUID
    var originalName: String
    var relativePath: String
    var kind: MediaKind
    var importedAt: Date

    init(originalName: String, relativePath: String, kind: MediaKind) {
        self.id = UUID()
        self.originalName = originalName
        self.relativePath = relativePath
        self.kind = kind
        self.importedAt = Date()
    }
}
