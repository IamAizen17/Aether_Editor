import Foundation
import UniformTypeIdentifiers

struct ProjectRepository {
    private let fileManager = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    func projectsDirectory() throws -> URL {
        let root = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = root.appendingPathComponent("Aether/Projects", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    func mediaDirectory(for projectID: UUID) throws -> URL {
        let directory = try projectsDirectory()
            .appendingPathComponent(projectID.uuidString, isDirectory: true)
            .appendingPathComponent("Media", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    func save(_ project: EditorProject) throws {
        let directory = try projectsDirectory()
        let destination = directory.appendingPathComponent("\(project.id.uuidString).json")
        let data = try encoder.encode(project)
        try data.write(to: destination, options: .atomic)
    }

    func loadProjects() throws -> [EditorProject] {
        let directory = try projectsDirectory()
        let urls = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        return try urls
            .filter { $0.pathExtension.lowercased() == "json" }
            .compactMap { try decoder.decode(EditorProject.self, from: Data(contentsOf: $0)) }
            .sorted { $0.modifiedAt > $1.modifiedAt }
    }

    func importFile(from source: URL, into projectID: UUID) throws -> MediaAsset {
        let hasAccess = source.startAccessingSecurityScopedResource()
        defer {
            if hasAccess { source.stopAccessingSecurityScopedResource() }
        }

        let destinationDirectory = try mediaDirectory(for: projectID)
        let fileExtension = source.pathExtension
        let filename = UUID().uuidString + (fileExtension.isEmpty ? "" : ".\(fileExtension)")
        let destination = destinationDirectory.appendingPathComponent(filename)
        try fileManager.copyItem(at: source, to: destination)

        let type = try source.resourceValues(forKeys: [.contentTypeKey]).contentType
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
