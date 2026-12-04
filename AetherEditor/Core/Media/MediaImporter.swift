import Foundation
import UniformTypeIdentifiers

struct MediaImporter {
    private let fileManager = FileManager.default

    func importFile(from source: URL, to mediaDirectory: URL) throws -> MediaAsset {
        let hasAccess = source.startAccessingSecurityScopedResource()
        defer {
            if hasAccess { source.stopAccessingSecurityScopedResource() }
        }

        let type = try source.resourceValues(forKeys: [.contentTypeKey]).contentType
        let filename = UUID().uuidString + (source.pathExtension.isEmpty ? "" : ".\(source.pathExtension)")
        let destination = mediaDirectory.appendingPathComponent(filename)
        try fileManager.copyItem(at: source, to: destination)

        let kind: MediaKind
        if type?.conforms(to: .movie) == true || type?.conforms(to: .video) == true {
            kind = .video
        } else if type?.conforms(to: .image) == true {
            kind = .image
        } else if type?.conforms(to: .audio) == true {
            kind = .audio
        } else {
            kind = .unknown
        }

        return MediaAsset(
            originalName: source.lastPathComponent,
            relativePath: "Media/\(filename)",
            kind: kind
        )
    }
}
