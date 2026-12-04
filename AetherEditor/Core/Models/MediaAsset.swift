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
    var labelColor: String

    init(originalName: String, relativePath: String, kind: MediaKind, labelColor: String = "Green") {
        self.id = UUID()
        self.originalName = originalName
        self.relativePath = relativePath
        self.kind = kind
        self.importedAt = Date()
        self.labelColor = labelColor
    }

    private enum CodingKeys: String, CodingKey {
        case id, originalName, relativePath, kind, importedAt, labelColor
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        originalName = try values.decode(String.self, forKey: .originalName)
        relativePath = try values.decode(String.self, forKey: .relativePath)
        kind = try values.decode(MediaKind.self, forKey: .kind)
        importedAt = try values.decode(Date.self, forKey: .importedAt)
        labelColor = try values.decodeIfPresent(String.self, forKey: .labelColor) ?? "Green"
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(originalName, forKey: .originalName)
        try values.encode(relativePath, forKey: .relativePath)
        try values.encode(kind, forKey: .kind)
        try values.encode(importedAt, forKey: .importedAt)
        try values.encode(labelColor, forKey: .labelColor)
    }
}
