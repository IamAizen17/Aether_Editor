import Foundation
import XCTest
@testable import AetherEditor

final class ProjectModelTests: XCTestCase {
    func testNewProjectUsesPortraitCompositionDefaults() {
        let project = EditorProject.make(name: "Test")
        XCTAssertEqual(project.width, 1080)
        XCTAssertEqual(project.height, 1920)
        XCTAssertEqual(project.frameRate, 30)
        XCTAssertTrue(project.media.isEmpty)
    }

    func testBlankProjectNameUsesDefaultTitle() {
        XCTAssertEqual(EditorProject.make(name: "  ").name, "Untitled Project")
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
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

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
        let migratedObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: migratedData) as? [String: Any]
        )
        XCTAssertEqual(migratedObject["schemaVersion"] as? Int, 1)
        XCTAssertNotNil(migratedObject["project"])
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
        let recoveredFiles = try FileManager.default.contentsOfDirectory(
            at: recoveryDirectory,
            includingPropertiesForKeys: nil
        )
        XCTAssertEqual(recoveredFiles.count, 1)
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AetherTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        return directory
    }
}
