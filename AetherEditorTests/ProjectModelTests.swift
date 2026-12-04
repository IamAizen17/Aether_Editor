import Foundation
import XCTest
@testable import AetherEditor

final class ProjectModelTests: XCTestCase {
    func testMediaLayerLabelColorPersists() throws {
        var asset = MediaAsset(originalName: "clip.mov", relativePath: "Media/clip.mov", kind: .video)
        asset.labelColor = "Blue"
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(asset)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(MediaAsset.self, from: data)
        XCTAssertEqual(decoded.labelColor, "Blue")
    }

    func testLegacyMediaAssetDefaultsToGreenLabel() throws {
        let asset = MediaAsset(originalName: "clip.mov", relativePath: "Media/clip.mov", kind: .video)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(asset)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "labelColor")
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(MediaAsset.self, from: legacyData)
        XCTAssertEqual(decoded.labelColor, "Green")
    }

    func testNewProjectUsesSquareCompositionDefaults() {
        let project = EditorProject.make(name: "Test")
        XCTAssertEqual(project.width, 1080)
        XCTAssertEqual(project.height, 1080)
        XCTAssertEqual(project.frameRate, 30)
        XCTAssertEqual(project.aspectRatioLabel, "1:1")
        XCTAssertEqual(project.backgroundHex, "#080B0C")
        XCTAssertTrue(project.media.isEmpty)
    }

    func testBlankProjectNameUsesDefaultTitle() {
        XCTAssertEqual(EditorProject.make(name: "  ").name, "New Project")
    }

    func testLegacyProjectDecodesWithoutCompositionBackground() throws {
        let project = EditorProject.make(name: "Legacy")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(project)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "backgroundHex")
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(EditorProject.self, from: legacyData)
        XCTAssertEqual(decoded.backgroundHex, "#080B0C")
    }


    func testCustomAspectPresetPersistsEvenWhenItsRatioMatchesAStandardPreset() throws {
        var project = EditorProject.make(name: "Custom Canvas", width: 1920, height: 1080)
        project.aspectPreset = "Custom"
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(project)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(EditorProject.self, from: data)
        XCTAssertEqual(decoded.aspectPreset, "Custom")
        XCTAssertEqual(decoded.width, 1920)
        XCTAssertEqual(decoded.height, 1080)
    }

    func testLegacyProjectInfersAspectPresetWhenKeyIsMissing() throws {
        let project = EditorProject.make(name: "Legacy Landscape", width: 1920, height: 1080)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(project)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "aspectPreset")
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(EditorProject.self, from: legacyData)
        XCTAssertEqual(decoded.aspectPreset, "16:9")
    }

    func testAspectRatioLabelIsReduced() {
        let project = EditorProject.make(name: "Landscape", width: 1920, height: 1080)
        XCTAssertEqual(project.aspectRatioLabel, "16:9")
    }

    func testLegacyProjectDecodesWithDefaultTimelineSettings() throws {
        let project = EditorProject.make(name: "Legacy Timeline")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(project)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "previewSettings")
        object.removeValue(forKey: "editingSettings")
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(EditorProject.self, from: legacyData)
        XCTAssertEqual(decoded.previewSettings.quality, "Auto")
        XCTAssertEqual(decoded.previewSettings.shutterAngle, 180)
        XCTAssertTrue(decoded.editingSettings.clipSnapping)
        XCTAssertTrue(decoded.editingSettings.magneticTimeline)
    }

    func testPreviewSettingsDecodeWhenScaleLockKeyIsMissing() throws {
        var project = EditorProject.make(name: "Older Preview Settings")
        project.previewSettings.quality = "Half"
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(project)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var preview = try XCTUnwrap(object["previewSettings"] as? [String: Any])
        preview.removeValue(forKey: "lockCompositionScale")
        object["previewSettings"] = preview
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(EditorProject.self, from: legacyData)
        XCTAssertEqual(decoded.previewSettings.quality, "Half")
        XCTAssertFalse(decoded.previewSettings.lockCompositionScale)
    }

    func testTimelineSettingsPersistThroughProjectEncoding() throws {
        var project = EditorProject.make(name: "Timeline Settings")
        project.previewSettings.quality = "Half"
        project.previewSettings.motionBlurEnabled = true
        project.previewSettings.shutterAngle = 270
        project.previewSettings.samplesPerFrame = 32
        project.editingSettings.clipSnapping = false
        project.editingSettings.removeEmptyGaps = true
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(project)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(EditorProject.self, from: data)
        XCTAssertEqual(decoded.previewSettings, project.previewSettings)
        XCTAssertEqual(decoded.editingSettings, project.editingSettings)
    }
}

final class ProjectRepositoryTests: XCTestCase {
    func testSaveWritesVersionedProjectDocument() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = ProjectRepository(rootDirectory: directory)
        let project = EditorProject.make(name: "Versioned Project")
        try repository.save(project)
        let manifest = directory.appendingPathComponent("\(project.id.uuidString).json")
        let data = try Data(contentsOf: manifest)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["schemaVersion"] as? Int, 1)
        XCTAssertNotNil(object["project"])
    }

    func testLegacyProjectManifestMigratesOnLoad() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let project = EditorProject.make(name: "Legacy Project")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let legacyData = try encoder.encode(project)
        let manifest = directory.appendingPathComponent("\(project.id.uuidString).json")
        try legacyData.write(to: manifest)
        let result = try ProjectRepository(rootDirectory: directory).loadProjects()
        XCTAssertEqual(result.projects.map(\.name), ["Legacy Project"])
        XCTAssertTrue(result.warnings.isEmpty)
        let migratedData = try Data(contentsOf: manifest)
        let migratedObject = try XCTUnwrap(JSONSerialization.jsonObject(with: migratedData) as? [String: Any])
        XCTAssertEqual(migratedObject["schemaVersion"] as? Int, 1)
        XCTAssertNotNil(migratedObject["project"])
    }

    func testMediaPathCannotEscapeProjectDirectory() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = ProjectRepository(rootDirectory: directory)
        let asset = MediaAsset(originalName: "outside.mov", relativePath: "../../outside.mov", kind: .video)
        XCTAssertThrowsError(try repository.mediaURL(for: asset, projectID: UUID()))
    }

    func testCorruptManifestIsQuarantinedWithoutBlockingValidProjects() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = ProjectRepository(rootDirectory: directory)
        let validProject = EditorProject.make(name: "Valid Project")
        try repository.save(validProject)
        let corruptManifest = directory.appendingPathComponent("damaged.json")
        try Data("{invalid-json".utf8).write(to: corruptManifest)
        let result = try repository.loadProjects()
        XCTAssertEqual(result.projects.map(\.name), ["Valid Project"])
        XCTAssertEqual(result.warnings.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: corruptManifest.path))
        let recoveryDirectory = directory.appendingPathComponent("Recovery", isDirectory: true)
        let recoveredFiles = try FileManager.default.contentsOfDirectory(at: recoveryDirectory, includingPropertiesForKeys: nil)
        XCTAssertEqual(recoveredFiles.count, 1)
    }

    func testProjectExportRoundTripsCompositionSettings() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = ProjectRepository(rootDirectory: directory)
        let project = EditorProject.make(name: "Export", width: 1080, height: 1350, frameRate: 60, backgroundHex: "#163A2B")
        let decoded = try repository.decodeProject(from: repository.exportData(for: project))
        XCTAssertEqual(decoded.width, 1080)
        XCTAssertEqual(decoded.height, 1350)
        XCTAssertEqual(decoded.frameRate, 60)
        XCTAssertEqual(decoded.backgroundHex, "#163A2B")
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AetherTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}

final class MediaImporterTests: XCTestCase {
    func testImportCopiesSourceAndReturnsProjectRelativePath() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("AetherMediaTests-\(UUID().uuidString)", isDirectory: true)
        let sourceDirectory = root.appendingPathComponent("Source", isDirectory: true)
        let mediaDirectory = root.appendingPathComponent("Project/Media", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = sourceDirectory.appendingPathComponent("sample.txt")
        XCTAssertTrue(FileManager.default.createFile(atPath: source.path, contents: Data("sample".utf8)))
        let asset = try MediaImporter().importFile(from: source, to: mediaDirectory)
        let copiedFile = mediaDirectory.appendingPathComponent(URL(fileURLWithPath: asset.relativePath).lastPathComponent)
        XCTAssertEqual(asset.originalName, "sample.txt")
        XCTAssertEqual(asset.kind, .unknown)
        XCTAssertTrue(asset.relativePath.hasPrefix("Media/"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: copiedFile.path))
        XCTAssertEqual(try Data(contentsOf: copiedFile), Data("sample".utf8))
    }
}
