import Foundation
import SwiftUI

@MainActor
final class ProjectStore: ObservableObject {
    @Published private(set) var projects: [EditorProject] = []
    @Published var lastError: String?

    private let repository = ProjectRepository()
    private let importer = MediaImporter()

    init() {
        refresh()
    }

    func refresh() {
        do {
            let result = try repository.loadProjects()
            projects = result.projects
            lastError = result.warnings.isEmpty
                ? nil
                : result.warnings.joined(separator: "\n")
        } catch {
            lastError = "Unable to load projects: \(error.localizedDescription)"
        }
    }

    func createProject(name: String) -> EditorProject? {
        let project = EditorProject.make(name: name)
        do {
            try repository.save(project)
            projects.insert(project, at: 0)
            lastError = nil
            return project
        } catch {
            lastError = "Unable to create project: \(error.localizedDescription)"
            return nil
        }
    }

    func save(_ project: EditorProject) {
        var updated = project
        updated.modifiedAt = Date()
        do {
            try repository.save(updated)
            if let index = projects.firstIndex(where: { $0.id == updated.id }) {
                projects[index] = updated
            } else {
                projects.insert(updated, at: 0)
            }
            projects.sort { $0.modifiedAt > $1.modifiedAt }
            lastError = nil
        } catch {
            lastError = "Unable to save project: \(error.localizedDescription)"
        }
    }

    func importMedia(from urls: [URL], into project: EditorProject) -> EditorProject {
        var updated = project
        var importedAssets: [MediaAsset] = []
        var failures: [String] = []

        let mediaDirectory: URL
        do {
            mediaDirectory = try repository.mediaDirectory(for: project.id)
        } catch {
            lastError = "Unable to prepare project media storage: \(error.localizedDescription)"
            return project
        }

        for url in urls {
            do {
                let asset = try importer.importFile(from: url, to: mediaDirectory)
                updated.media.append(asset)
                importedAssets.append(asset)
            } catch {
                failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        updated.modifiedAt = Date()
        do {
            try repository.save(updated)
            if let index = projects.firstIndex(where: { $0.id == updated.id }) {
                projects[index] = updated
            } else {
                projects.insert(updated, at: 0)
            }
            projects.sort { $0.modifiedAt > $1.modifiedAt }
            lastError = failures.isEmpty
                ? nil
                : "Some files could not be imported: \(failures.joined(separator: "; "))"
            return updated
        } catch {
            for asset in importedAssets {
                try? repository.deleteMedia(asset, from: project.id)
            }
            lastError = "Unable to save imported media: \(error.localizedDescription)"
            return project
        }
    }
}
