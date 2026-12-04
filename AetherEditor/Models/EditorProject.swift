import Foundation

struct EditorProject: Identifiable, Codable, Equatable {
    static let currentSchemaVersion = 1

    let id: UUID
    var name: String
    var createdAt: Date
    var modifiedAt: Date
    var schemaVersion: Int
    var media: [MediaAsset]

    init(id: UUID = UUID(), name: String, createdAt: Date = .now, modifiedAt: Date = .now, schemaVersion: Int = Self.currentSchemaVersion, media: [MediaAsset] = []) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.schemaVersion = schemaVersion
        self.media = media
    }
}
