import Foundation

enum MediaKind: String, Codable {
    case video
    case image
    case audio
    case unknown
    case precomposition
    case shape
    case text
    case null
    case adjustment
    case group
    case camera
}

struct MediaAsset: Codable, Identifiable, Equatable {
    var id: UUID
    var originalName: String
    var relativePath: String
    var kind: MediaKind
    var importedAt: Date
    var labelColor: String
    var compositionID: UUID?
    var shape: TimelineShape?
    var textContent: String?
    var previewProxyPath: String?

    init(id: UUID = UUID(), originalName: String, relativePath: String, kind: MediaKind, labelColor: String = "Green", compositionID: UUID? = nil, shape: TimelineShape? = nil, textContent: String? = nil, previewProxyPath: String? = nil, importedAt: Date = Date()) {
        self.id = id
        self.originalName = originalName
        self.relativePath = relativePath
        self.kind = kind
        self.importedAt = importedAt
        self.labelColor = labelColor
        self.compositionID = compositionID
        self.shape = shape
        self.textContent = textContent
        self.previewProxyPath = previewProxyPath
    }

    private enum CodingKeys: String, CodingKey {
        case id, originalName, relativePath, kind, importedAt, labelColor, compositionID, shape, textContent, previewProxyPath
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        originalName = try values.decode(String.self, forKey: .originalName)
        relativePath = try values.decode(String.self, forKey: .relativePath)
        kind = try values.decode(MediaKind.self, forKey: .kind)
        importedAt = try values.decode(Date.self, forKey: .importedAt)
        labelColor = try values.decodeIfPresent(String.self, forKey: .labelColor) ?? "Green"
        compositionID = try values.decodeIfPresent(UUID.self, forKey: .compositionID)
        shape = try values.decodeIfPresent(TimelineShape.self, forKey: .shape)
        textContent = try values.decodeIfPresent(String.self, forKey: .textContent)
        previewProxyPath = try values.decodeIfPresent(String.self, forKey: .previewProxyPath)
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(originalName, forKey: .originalName)
        try values.encode(relativePath, forKey: .relativePath)
        try values.encode(kind, forKey: .kind)
        try values.encode(importedAt, forKey: .importedAt)
        try values.encode(labelColor, forKey: .labelColor)
        try values.encodeIfPresent(compositionID, forKey: .compositionID)
        try values.encodeIfPresent(shape, forKey: .shape)
        try values.encodeIfPresent(textContent, forKey: .textContent)
        try values.encodeIfPresent(previewProxyPath, forKey: .previewProxyPath)
    }
}
