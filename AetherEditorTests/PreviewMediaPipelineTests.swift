import Foundation
import XCTest
@testable import AetherEditor

final class PreviewMediaPipelineTests: XCTestCase {
    func testProxyEligibilityIncludes1080pAndHighBitrateSources() {
        XCTAssertTrue(PreviewProxyService.shouldGenerate(width: 1920, height: 1080, estimatedBitrate: 8_000_000))
        XCTAssertTrue(PreviewProxyService.shouldGenerate(width: 1080, height: 1920, estimatedBitrate: 8_000_000))
        XCTAssertTrue(PreviewProxyService.shouldGenerate(width: 1280, height: 720, estimatedBitrate: 20_000_000))
        XCTAssertFalse(PreviewProxyService.shouldGenerate(width: 1280, height: 720, estimatedBitrate: 19_999_999))
    }
    func testPreviewProxyIsUsedOnlyWhenItCanMatchRequestedPreviewResolution() {
        let settings = EditorPreviewSettings(quality: "Full", useVideoProxies: true)
        XCTAssertFalse(TimelineFrameCompositor.shouldUsePreviewProxy(enabled: true, settings: settings, renderSize: CGSize(width: 1_080, height: 608)))
        XCTAssertTrue(TimelineFrameCompositor.shouldUsePreviewProxy(enabled: true, settings: settings, renderSize: CGSize(width: 960, height: 540)))
        XCTAssertTrue(TimelineFrameCompositor.shouldUsePreviewProxy(enabled: true, settings: settings, renderSize: CGSize(width: 540, height: 960)))
        XCTAssertFalse(TimelineFrameCompositor.shouldUsePreviewProxy(enabled: false, settings: settings, renderSize: CGSize(width: 540, height: 960)))
        XCTAssertFalse(TimelineFrameCompositor.shouldUsePreviewProxy(enabled: true, settings: EditorPreviewSettings(quality: "Half", useVideoProxies: false), renderSize: CGSize(width: 540, height: 960)))
    }

    func testProxyToggleDefaultsOnAndMigratesLegacySettings() throws {
        XCTAssertTrue(EditorPreviewSettings().useVideoProxies)
        let legacy = Data(#"{"quality":"Half"}"#.utf8)
        XCTAssertTrue(try JSONDecoder().decode(EditorPreviewSettings.self, from: legacy).useVideoProxies)
    }
    func testProxySelectionFallsBackAndExportKeepsOriginal() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = ProjectRepository(rootDirectory: root), projectID = UUID()
        let mediaDir = try repository.mediaDirectory(for: projectID)
        let original = mediaDir.appendingPathComponent("source.mov")
        try Data([1,2,3]).write(to: original)
        var media = MediaAsset(originalName: "Source.mov", relativePath: "Media/source.mov", kind: .video)
        XCTAssertEqual(try repository.previewMediaURL(for: media, projectID: projectID, useProxy: true), original)
        let proxy = try repository.previewProxyDestinationURL(for: media, projectID: projectID)
        try Data([4,5,6]).write(to: proxy)
        media.previewProxyPath = "Proxies/\(media.id.uuidString).mp4"
        XCTAssertEqual(try repository.previewMediaURL(for: media, projectID: projectID, useProxy: true), proxy)
        XCTAssertEqual(try repository.previewMediaURL(for: media, projectID: projectID, useProxy: false), original)
        XCTAssertEqual(try repository.mediaURL(for: media, projectID: projectID), original)
    }
    func testProjectPackageDoesNotPersistProxyCachePaths() throws {
        var project = EditorProject.make(name: "Proxy Package")
        var media = MediaAsset(originalName: "Source.mov", relativePath: "Media/source.mov", kind: .video)
        media.previewProxyPath = "Proxies/\(media.id.uuidString).mp4"
        project.media = [media]
        let package = try ProjectPackageService.encode(
            project: project,
            includeMedia: true,
            mediaFiles: [ProjectPackageMedia(relativePath: "Media/source.mov", data: Data([1, 2, 3]))]
        )
        XCTAssertNil(try ProjectPackageService.decode(package).project.media.first?.previewProxyPath)
    }

}
