import SwiftUI

private enum AppSection { case home, projects, ai, settings }

struct AppRootView: View {
    @EnvironmentObject private var projectStore: ProjectStore
    @AppStorage("aether.app.language") private var appLanguage = "system"
    @AppStorage("aether.theme") private var activeTheme = "Aether Default"
    @AppStorage("aether.theme.background") private var themeBackground = "#080B0C"
    @AppStorage("aether.theme.surface") private var themeSurface = "#131719"
    @AppStorage("aether.theme.elevated") private var themeElevated = "#1B2022"
    @AppStorage("aether.theme.accent") private var themeAccent = "#57E99A"
    @State private var selectedSection: AppSection = .home
    @State private var showingNewProject = false
    @State private var activeProject: EditorProject?
    @State private var selectedProjectIDs: Set<UUID> = []
    @State private var showingBulkDeleteConfirmation = false

    var body: some View {
        NavigationStack {
            ZStack {
                AetherTheme.background.ignoresSafeArea()
                Group {
                    switch selectedSection {
                    case .home: HomeView(onCreate: presentNewProject, onOpen: openProject)
                    case .projects: ProjectsView(onOpen: openProject, selectedProjectIDs: $selectedProjectIDs)
                    case .ai: AIFeaturesView()
                    case .settings: SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id("\(activeTheme)|\(themeBackground)|\(themeSurface)|\(themeElevated)|\(themeAccent)")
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
            .confirmationDialog("Delete \(selectedProjectIDs.count) selected projects?", isPresented: $showingBulkDeleteConfirmation, titleVisibility: .visible) {
                Button("Delete \(selectedProjectIDs.count) Projects", role: .destructive) {
                    projectStore.deleteProjects(withIDs: selectedProjectIDs)
                    selectedProjectIDs.removeAll()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes the selected project files and imported media. This action cannot be undone.")
            }
        }
        .tint(AetherTheme.accent)
        .environment(\.locale, Locale(identifier: appLanguage == "system" ? Locale.current.identifier : appLanguage))
        .onChange(of: selectedSection) { section in
            if section != .projects { selectedProjectIDs.removeAll() }
        }
        .onChange(of: projectStore.projects.map(\.id)) { ids in
            selectedProjectIDs.formIntersection(Set(ids))
        }
    }

    private var navigationDock: some View {
        VStack(spacing: 0) {
            if selectedProjectIDs.isEmpty {
                ZStack {
                    HStack(spacing: 0) {
                        dockButton("Home", symbol: "house", section: .home)
                        dockButton("Projects", symbol: "square.stack.3d.up", section: .projects)
                        Button(action: presentNewProject) {
                            Image(systemName: "plus")
                                .font(.system(size: 23, weight: .bold))
                                .foregroundStyle(AetherTheme.background)
                                .frame(width: 54, height: 54)
                                .background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .shadow(color: AetherTheme.accent.opacity(0.22), radius: 12, y: 4)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("New project")
                        dockButton("AI", symbol: "sparkles", section: .ai)
                        dockButton("Settings", symbol: "slider.horizontal.3", section: .settings)
                    }
                }
            } else {
                HStack(spacing: 14) {
                    Button { selectedProjectIDs.removeAll() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(AetherTheme.primaryText)
                            .frame(width: 42, height: 42)
                            .background(AetherTheme.elevated, in: Circle())
                    }
                    .accessibilityLabel("Close project selection")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(selectedProjectIDs.count) selected")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                        Text("Project selection")
                            .font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                    }
                    Spacer()
                    Button { showingBulkDeleteConfirmation = true } label: {
                        Label("Delete", systemImage: "trash")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                            .padding(.horizontal, 15).padding(.vertical, 11)
                            .background(Color.red.opacity(0.2), in: Capsule())
                            .overlay(Capsule().stroke(Color.red.opacity(0.45), lineWidth: 1))
                    }
                    .disabled(selectedProjectIDs.isEmpty)
                }
                .padding(.horizontal, 2)
                .frame(height: 58)
            }
        }
        .padding(.horizontal, 12).padding(.top, 11).padding(.bottom, 7)
        .background {
            AetherTheme.surface
                .overlay(alignment: .top) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    private func dockButton(_ title: String, symbol: String, section: AppSection) -> some View {
        let selected = selectedSection == section
        return Button { selectedSection = section } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 19, weight: selected ? .semibold : .regular))
                Text(title).font(.system(size: 9, weight: selected ? .semibold : .medium))
            }
            .foregroundStyle(selected ? AetherTheme.accent : AetherTheme.secondaryText)
            .frame(maxWidth: .infinity).frame(height: 54).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func presentNewProject() { showingNewProject = true }
    private func openProject(_ project: EditorProject) { activeProject = project }
}

private struct AIFeaturesView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 34, weight: .light)).foregroundStyle(AetherTheme.accent)
                .frame(width: 76, height: 76)
                .background(AetherTheme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 24))
            Text("AI Features").font(.system(size: 25, weight: .bold, design: .rounded)).foregroundStyle(AetherTheme.primaryText)
            Text("Intelligent editing tools are being developed for Aether Editor.")
                .font(.system(size: 13)).foregroundStyle(AetherTheme.secondaryText)
                .multilineTextAlignment(.center).frame(maxWidth: 280)
            Text("COMING SOON").font(.system(size: 10, weight: .bold)).tracking(1.5)
                .foregroundStyle(AetherTheme.accent).padding(.horizontal, 14).padding(.vertical, 8)
                .background(AetherTheme.accent.opacity(0.12), in: Capsule())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AetherTheme.background)
    }
}
