import Foundation
import SwiftUI

@MainActor
final class ProjectStore: ObservableObject {
    @Published private(set) var projects: [EditorProject] = []
    @Published var lastError: String?

    private let repository = ProjectRepository()
    private let importer = MediaImporter()

    init() {
        try? repository.clearCache()
        refresh()
    }

    func refresh() {
        do {
            let result = try repository.loadProjects()
            projects = result.projects
            lastError = result.warnings.isEmpty ? nil : result.warnings.joined(separator: "\n")
        } catch {
            lastError = "Unable to load projects: \(error.localizedDescription)"
        }
    }

    func createProject(
        name: String,
        width: Int = 1080,
        height: Int = 1080,
        frameRate: Int = 30,
        backgroundHex: String = "#080B0C",
        aspectPreset: String? = nil
    ) -> EditorProject? {
        let baseName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "New Project" : name
        let uniqueName = availableName(for: baseName)
        let project = EditorProject.make(
            name: uniqueName,
            width: width,
            height: height,
            frameRate: frameRate,
            backgroundHex: backgroundHex,
            aspectPreset: aspectPreset
        )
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

    func rename(_ project: EditorProject, to name: String) {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            lastError = "Project name cannot be empty."
            return
        }
        var updated = project
        updated.name = cleaned
        save(updated)
    }

    func duplicate(_ project: EditorProject) {
        var copy = project
        copy.id = UUID()
        copy.name = availableName(for: "\(project.name) Copy")
        copy.createdAt = Date()
        copy.modifiedAt = copy.createdAt
        do {
            try repository.copyMedia(from: project.id, to: copy.id)
            try repository.save(copy)
            projects.insert(copy, at: 0)
            lastError = nil
        } catch {
            try? repository.removeProjectStorage(copy.id)
            lastError = "Unable to duplicate project: \(error.localizedDescription)"
        }
    }

    func delete(_ project: EditorProject) {
        deleteProjects(withIDs: [project.id])
    }

    func deleteProjects(withIDs ids: Set<UUID>) {
        var failures: [String] = []
        for id in ids {
            do {
                try repository.removeProjectStorage(id)
                projects.removeAll { $0.id == id }
            } catch {
                let name = projects.first(where: { $0.id == id })?.name ?? id.uuidString
                failures.append("\(name): \(error.localizedDescription)")
            }
        }
        lastError = failures.isEmpty ? nil : "Some projects could not be deleted: \(failures.joined(separator: "; "))"
    }

    func exportProject(_ project: EditorProject, includeMedia: Bool, password: String) -> Data? {
        do {
            let media = includeMedia ? try repository.exportMediaFiles(for: project) : []
            return try ProjectPackageService.encode(project: project, includeMedia: includeMedia, mediaFiles: media, password: password)
        } catch {
            lastError = "Unable to export project: \(error.localizedDescription)"
            return nil
        }
    }

    func importProject(data: Data, fileName: String, password: String) {
        guard fileName.lowercased().hasSuffix(".aetherpjf") else {
            let extensionName = (fileName as NSString).pathExtension.lowercased()
            switch extensionName {
            case "aep":
                lastError = "After Effects .aep import is planned but is not available yet."
            case "xml":
                lastError = "XML import needs a defined interchange profile and is not supported yet."
            default:
                lastError = "Only Aether .aetherpjf project files can be imported currently."
            }
            return
        }
        do {
            let package = try ProjectPackageService.decode(data, password: password)
            var project = package.project
            project.id = UUID()
            project.name = availableName(for: project.name)
            project.createdAt = Date()
            project.modifiedAt = project.createdAt
            try repository.importPackagedProject(project, mediaFiles: package.mediaFiles)
            projects.insert(project, at: 0)
            lastError = package.mediaFiles.isEmpty ? "Project imported without media." : "Project and \(package.mediaFiles.count) media file(s) imported."
        } catch {
            lastError = "Could not import project file: \(error.localizedDescription)"
        }
    }

    func mergeProject(
        _ source: EditorProject,
        into target: EditorProject,
        includeMedia: Bool,
        compositionID: UUID? = nil
    ) -> EditorProject {
        var updated = target
        let targetCompositionID = compositionID ?? target.rootCompositionID
        guard let targetIndex = updated.compositions.firstIndex(where: { $0.id == targetCompositionID }),
              let sourceRoot = source.compositions.first(where: { $0.id == source.rootCompositionID }) else {
            lastError = "The selected project has no valid root composition."
            return target
        }

        var mediaMap: [UUID: UUID] = [:]
        var copiedAssets: [MediaAsset] = []
        if includeMedia {
            do {
                for asset in source.media {
                    let filename = URL(fileURLWithPath: asset.relativePath).lastPathComponent
                    let path = "Media/Imported-\(UUID().uuidString)/\(filename)"
                    let copied = try repository.copyMediaAsset(asset, from: source.id, to: target.id, relativePath: path)
                    mediaMap[asset.id] = copied.id
                    copiedAssets.append(copied)
                }
            } catch {
                lastError = "Project media import failed: \(error.localizedDescription)"
                return target
            }
        }

        let compositionMap = Dictionary(uniqueKeysWithValues: source.compositions.map { ($0.id, UUID()) })
        let layerMap = Dictionary(uniqueKeysWithValues: source.compositions.flatMap(\.layers).map { ($0.id, UUID()) })
        var importedCompositions: [TimelineComposition] = []

        for original in source.compositions {
            var composition = original
            composition.id = compositionMap[original.id] ?? UUID()
            composition.name = "\(source.name) · \(original.name)"
            composition.layers = original.layers.compactMap { originalLayer in
                if originalLayer.source == .media && !includeMedia { return nil }
                var layer = originalLayer
                layer.id = layerMap[originalLayer.id] ?? UUID()
                layer.sourceMediaID = originalLayer.sourceMediaID.flatMap { mediaMap[$0] }
                layer.precompositionID = originalLayer.precompositionID.flatMap { compositionMap[$0] }
                layer.parentLayerID = originalLayer.parentLayerID.flatMap { layerMap[$0] }
                layer.matteSourceLayerID = originalLayer.matteSourceLayerID.flatMap { layerMap[$0] }
                layer.clips = originalLayer.clips.compactMap { clip in
                    guard let mediaID = mediaMap[clip.mediaID] else { return nil }
                    var imported = clip
                    imported.id = UUID()
                    imported.mediaID = mediaID
                    return imported
                }
                return layer
            }
            importedCompositions.append(composition)
        }

        guard let importedRootID = compositionMap[source.rootCompositionID] else { return target }
        let rootLayer = TimelineLayer(
            name: source.name,
            trackIndex: (updated.compositions[targetIndex].layers.map(\.trackIndex).max() ?? -1) + 1,
            source: .precomposition,
            precompositionID: importedRootID,
            durationFrames: sourceRoot.durationFrames
        )
        updated.compositions[targetIndex].layers.append(rootLayer)
        updated.compositions[targetIndex].revision += 1
        updated.compositions.append(contentsOf: importedCompositions)
        updated.media.append(contentsOf: copiedAssets)
        updated.modifiedAt = Date()

        do {
            try repository.save(updated)
            if let index = projects.firstIndex(where: { $0.id == updated.id }) { projects[index] = updated }
            else { projects.insert(updated, at: 0) }
            projects.sort { $0.modifiedAt > $1.modifiedAt }
            lastError = nil
            return updated
        } catch {
            lastError = "Project layers were not imported: \(error.localizedDescription)"
            return target
        }
    }

    func storageSize() -> Int64 {
        repository.storageSize()
    }

    func clearCache() {
        do {
            try repository.clearCache()
            lastError = nil
        } catch {
            lastError = "Unable to clear cache: \(error.localizedDescription)"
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
                let durationFrames = TimelineTimebase.frame(for: updated.duration, frameRate: updated.frameRate)
                updated.clips.append(TimelineClip(mediaID: asset.id, trackIndex: updated.media.count - 1, durationFrames: durationFrames))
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
            lastError = failures.isEmpty ? nil : "Some files could not be imported: \(failures.joined(separator: "; "))"
            return updated
        } catch {
            for asset in importedAssets {
                try? repository.deleteMedia(asset, from: project.id)
            }
            lastError = "Unable to save imported media: \(error.localizedDescription)"
            return project
        }
    }

    func removeMedia(_ asset: MediaAsset, from project: EditorProject) -> EditorProject {
        var updated = project
        updated.media.removeAll { $0.id == asset.id }
        updated.clips.removeAll { $0.mediaID == asset.id }
        updated.modifiedAt = Date()
        do {
            try repository.save(updated)
            if let index = projects.firstIndex(where: { $0.id == updated.id }) {
                projects[index] = updated
                projects.sort { $0.modifiedAt > $1.modifiedAt }
            }
            do {
                if !updated.media.contains(where: { $0.relativePath == asset.relativePath }) {
                    try repository.deleteMedia(asset, from: project.id)
                }
                lastError = nil
            } catch {
                lastError = "Layer removed, but its unused media file could not be cleaned up: \(error.localizedDescription)"
            }
            return updated
        } catch {
            lastError = "Unable to remove layer media: \(error.localizedDescription)"
            return project
        }
    }

    private func availableName(for base: String) -> String {
        let existing = Set(projects.map { $0.name.localizedLowercase })
        guard existing.contains(base.localizedLowercase) else { return base }
        var index = 2
        while existing.contains("\(base) \(index)".localizedLowercase) {
            index += 1
        }
        return "\(base) \(index)"
    }
}
