import SwiftUI

@main
struct AetherEditorApp: App {
    @StateObject private var projectStore = ProjectStore()
    @StateObject private var memoryPressureMonitor = MemoryPressureMonitor.shared
    var body: some Scene {
        WindowGroup {
            AppRootView()
                .environmentObject(projectStore)
                .environmentObject(memoryPressureMonitor)
        }
    }
}
