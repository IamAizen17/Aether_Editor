import Foundation
import SwiftUI

@MainActor
final class ProjectStore: ObservableObject {
    @Published private(set) var projects: [EditorProject] = []
    @Published var errorMessage: String?

    private let fileManager = FileManager.default
    private let rootURL: URL

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        rootURL = baseURL.appendingPathComponent("AetherEditor/Projects", isDirectory: true)
        loadProjects()
    }

    func createProject(name: String) -> EditorProject? {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedName.isEmpty else { return nil }

        let project = EditorProject(name: cleanedName)
        do {
            try ensureProjectDirectory(for: project.id)
            try save(project)
            projects.insert(project, at: 0)
            return project
        } catch {
            errorMessage = "Could not create project: \(error.localizedDescription)"
            return nil
        }
    }

    func update(_ project: EditorProject) {
        var updated = project
        updated.modifiedAt = .now
        do {
            try save(updated)
            if let index = projects.firstIndex(where: { $0.id == updated.id }) {
                projects[index] = updated
            }
        } catch {
            errorMessage = "Could not save project: \(error.localizedDescription)"
        }
    }

    func projectDirectory(for id: UUID) throws -> URL {
        let directory = rootURL.appendingPathComponent(id.uuidString, isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func ensureProjectDirectory(for id: UUID) throws {
        _ = try projectDirectory(for: id)
    }

    private func save(_ project: EditorProject) throws {
        let directory = try projectDirectory(for: project.id)
        let destination = directory.appendingPathComponent("project.json")
        let data = try JSONEncoder.aether.encode(project)
        try data.write(to: destination, options: .atomic)
    }

    private func loadProjects() {
        do {
            try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
            let directories = try fileManager.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: nil)
            projects = try directories.compactMap { directory in
                let manifest = directory.appendingPathComponent("project.json")
                guard fileManager.fileExists(atPath: manifest.path) else { return nil }
                let data = try Data(contentsOf: manifest)
                let project = try JSONDecoder.aether.decode(EditorProject.self, from: data)
                guard project.schemaVersion <= EditorProject.currentSchemaVersion else {
                    throw ProjectStoreError.unsupportedSchema(project.schemaVersion)
                }
                return project
            }.sorted { $0.modifiedAt > $1.modifiedAt }
        } catch {
            errorMessage = "Could not load projects: \(error.localizedDescription)"
        }
    }
}

private enum ProjectStoreError: LocalizedError {
    case unsupportedSchema(Int)

    var errorDescription: String? {
        switch self {
        case .unsupportedSchema(let version):
            return "Project schema version \(version) is newer than this app supports."
        }
    }
}

private extension JSONEncoder {
    static var aether: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}

private extension JSONDecoder {
    static var aether: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
