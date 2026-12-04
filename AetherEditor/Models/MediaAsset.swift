import Foundation

enum MediaKind: String, Codable, CaseIterable {
    case video
    case image
    case audio
    case unknown
}

struct MediaAsset: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var fileName: String
    var kind: MediaKind
    var fileSize: Int64
    var importedAt: Date

    init(id: UUID = UUID(), name: String, fileName: String, kind: MediaKind, fileSize: Int64, importedAt: Date = .now) {
        self.id = id
        self.name = name
        self.fileName = fileName
        self.kind = kind
        self.fileSize = fileSize
        self.importedAt = importedAt
    }
}
