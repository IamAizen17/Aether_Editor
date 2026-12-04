import SwiftUI

@main
struct AetherEditorApp: App {
    @StateObject private var projectStore = ProjectStore()

    var body: some Scene {
        WindowGroup {
            ProjectLibraryView()
                .environmentObject(projectStore)
                .preferredColorScheme(.dark)
        }
    }
}
