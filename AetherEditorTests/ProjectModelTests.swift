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
