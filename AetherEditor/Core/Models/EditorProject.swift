import Foundation

struct EditorProject: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var createdAt: Date
    var modifiedAt: Date
    var width: Int
    var height: Int
    var frameRate: Int
    var duration: Double
    var media: [MediaAsset]

    static func make(name: String) -> EditorProject {
        let now = Date()
        return EditorProject(
            id: UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled Project" : name,
            createdAt: now,
            modifiedAt: now,
            width: 1080,
            height: 1920,
            frameRate: 30,
            duration: 30,
            media: []
        )
    }
}
