import SwiftUI

private enum AppSection { case home, projects, settings }

struct AppRootView: View {
    @AppStorage("aether.app.language") private var appLanguage = "system"
    @State private var selectedSection: AppSection = .home
    @State private var showingNewProject = false
    @State private var activeProject: EditorProject?

    var body: some View {
        NavigationStack {
            ZStack {
                AetherTheme.background.ignoresSafeArea()
                Group {
                    switch selectedSection {
                    case .home: HomeView(onCreate: presentNewProject, onOpen: openProject)
                    case .projects: ProjectsView(onOpen: openProject)
                    case .settings: SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { navigationDock }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: Binding(
                get: { activeProject != nil },
                set: { if !$0 { activeProject = nil } }
            )) {
                if let project = activeProject { EditorWorkspaceView(project: project) }
            }
            .sheet(isPresented: $showingNewProject) {
                NewProjectPanel { project in
                    showingNewProject = false
                    selectedSection = .home
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { activeProject = project }
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .tint(AetherTheme.accent)
        .environment(\.locale, Locale(identifier: appLanguage == "system" ? Locale.current.identifier : appLanguage))
    }

    private var navigationDock: some View {
        HStack(spacing: 0) {
            dockButton("Home", symbol: "house", section: .home)
            Spacer(minLength: 2)
            Button(action: presentNewProject) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(AetherTheme.background)
                    .frame(width: 48, height: 48)
                    .background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 16))
            }
            .accessibilityLabel("New project")
            Spacer(minLength: 2)
            dockButton("Projects", symbol: "square.stack.3d.up", section: .projects)
            Spacer(minLength: 2)
            dockButton("Settings", symbol: "slider.horizontal.3", section: .settings)
        }
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 5)
        .background {
            AetherTheme.surface
                .overlay(alignment: .top) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func dockButton(_ title: String, symbol: String, section: AppSection) -> some View {
        let selected = selectedSection == section
        return Button {
            selectedSection = section
        } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 17, weight: selected ? .semibold : .regular))
                Text(title).font(.system(size: 9, weight: selected ? .semibold : .medium))
            }
            .foregroundStyle(selected ? AetherTheme.accent : AetherTheme.secondaryText)
            .frame(minWidth: 54)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func presentNewProject() { showingNewProject = true }
    private func openProject(_ project: EditorProject) { activeProject = project }
}
