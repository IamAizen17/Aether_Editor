import Foundation
import SwiftUI

@MainActor
final class ProjectStore: ObservableObject {
    @Published private(set) var projects: [EditorProject] = []
    @Published var lastError: String?

    private let repository = ProjectRepository()

    init() {
        refresh()
    }

    func refresh() {
        do {
            projects = try repository.loadProjects()
            lastError = nil
        } catch {
            lastError = "Unable to load projects: \(error.localizedDescription)"
        }
    }

    func createProject(name: String) -> EditorProject {
        let project = EditorProject.make(name: name)
        do {
            try repository.save(project)
            projects.insert(project, at: 0)
            lastError = nil
        } catch {
            lastError = "Unable to create project: \(error.localizedDescription)"
        }
        return project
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
        for url in urls {
            do {
                updated.media.append(try repository.importFile(from: url, into: project.id))
            } catch {
                lastError = "Could not import \(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
        save(updated)
        return updated
    }
}
