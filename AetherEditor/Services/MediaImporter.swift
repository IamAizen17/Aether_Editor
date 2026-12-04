import Foundation
import UniformTypeIdentifiers

struct MediaImporter {
    enum ImportError: LocalizedError {
        case unsupportedFile
        case missingFile
        case copyFailed

        var errorDescription: String? {
            switch self {
            case .unsupportedFile: return "This file type is not supported."
            case .missingFile: return "The selected file could not be found."
            case .copyFailed: return "The selected file could not be copied into the project."
            }
        }
    }

    func importFile(from sourceURL: URL, into project: EditorProject, store: ProjectStore) throws -> MediaAsset {
        let hasAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if hasAccess { sourceURL.stopAccessingSecurityScopedResource() }
        }

        guard FileManager.default.fileExists(atPath: sourceURL.path) else {
            throw ImportError.missingFile
        }

        let kind = mediaKind(for: sourceURL)
        guard kind != .unknown else { throw ImportError.unsupportedFile }

        let destinationDirectory = try store.projectDirectory(for: project.id)
            .appendingPathComponent("Media", isDirectory: true)
        try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)

        let fileName = "\(UUID().uuidString).\(sourceURL.pathExtension)"
        let destinationURL = destinationDirectory.appendingPathComponent(fileName)
        do {
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
        } catch {
            throw ImportError.copyFailed
        }

        let attributes = try? FileManager.default.attributesOfItem(atPath: destinationURL.path)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        return MediaAsset(
            name: sourceURL.deletingPathExtension().lastPathComponent,
            fileName: fileName,
            kind: kind,
            fileSize: size
        )
    }

    private func mediaKind(for url: URL) -> MediaKind {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return .unknown }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .audio) { return .audio }
        return .unknown
    }
}
