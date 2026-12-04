import SwiftUI

@main
struct AetherEditorApp: App {
    @StateObject private var projectStore = ProjectStore()
    @StateObject private var fontLibrary = FontLibraryService()

    var body: some Scene {
        WindowGroup {
            AppRootView()
                .environmentObject(projectStore)
                .task { fontLibrary.reload() }
        }
    }
}
