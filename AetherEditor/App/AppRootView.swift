import SwiftUI

private enum AppSection: String, CaseIterable {
    case home
    case packs
    case projects
    case settings

    var title: String {
        switch self {
        case .home: return "Home"
        case .packs: return "Packs"
        case .projects: return "Projects"
        case .settings: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .packs: return "sparkles.rectangle.stack"
        case .projects: return "folder.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct AppRootView: View {
    @EnvironmentObject private var projectStore: ProjectStore
    @AppStorage("aether.app.language") private var appLanguage = "system"
    @AppStorage("aether.theme") private var activeTheme = "Aether Default"
    @AppStorage("aether.theme.background") private var customThemeBackground = "#15171B"
    @AppStorage("aether.theme.surface") private var customThemeSurface = "#1D2026"
    @AppStorage("aether.theme.elevated") private var customThemeElevated = "#252932"
    @AppStorage("aether.theme.accent") private var customThemeAccent = "#1AD69B"

    @StateObject private var renderQueue = RenderQueueService()
    @State private var selectedSection: AppSection = .home
    @State private var showingNewProject = false
    @State private var showingRenderQueue = false
    @State private var shouldImportProjectPackage = false
    @State private var activeProject: EditorProject?
    @State private var selectedProjectIDs: Set<UUID> = []
    @State private var showingBulkDeleteConfirmation = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                studioHeader
                ZStack {
                    AetherTheme.background.ignoresSafeArea()
                    Group {
                        switch selectedSection {
                        case .home:
                            HomeView(onCreate: presentNewProject, onOpen: openProject, onOpenPacks: { selectedSection = .packs })
                        case .packs:
                            PacksPresetsView()
                        case .projects:
                            ProjectsView(onOpen: openProject, selectedProjectIDs: $selectedProjectIDs, shouldImportPackage: $shouldImportProjectPackage)
                        case .settings:
                            SettingsView()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(activeTheme)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                navigationDock
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: Binding(
                get: { activeProject != nil },
                set: { if !$0 { activeProject = nil } }
            )) {
                if let project = activeProject {
                    EditorWorkspaceView(project: project)
                }
            }
            .sheet(isPresented: $showingNewProject) {
                NewProjectPanel { project in
                    showingNewProject = false
                    selectedSection = .home
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        activeProject = project
                    }
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
            }
            .sheet(isPresented: $showingRenderQueue) {
                NavigationStack {
                    RenderQueuePanel()
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .confirmationDialog(
                "Delete \(selectedProjectIDs.count) selected projects?",
                isPresented: $showingBulkDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete \(selectedProjectIDs.count) Projects", role: .destructive) {
                    projectStore.deleteProjects(withIDs: selectedProjectIDs)
                    selectedProjectIDs.removeAll()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes the selected project files and imported media. This action cannot be undone.")
            }
        }
        .environmentObject(renderQueue)
        .tint(AetherTheme.accent)
        .preferredColorScheme(activeTheme == "White Theme" || activeTheme == "Eye Protection" ? .light : .dark)
        .environment(\.locale, Locale(identifier: appLanguage == "system" ? Locale.current.identifier : appLanguage))
        .onChange(of: selectedSection) { section in
            if section != .projects {
                selectedProjectIDs.removeAll()
            }
        }
        .onChange(of: projectStore.projects.map(\.id)) { ids in
            selectedProjectIDs.formIntersection(Set(ids))
        }
    }

    private var studioHeader: some View {
        HStack(spacing: 12) {
            HStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(AetherTheme.accent.opacity(0.14))
                        .frame(width: 29, height: 29)
                    Image(systemName: "circle.grid.3x3.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AetherTheme.accent)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("AETHER")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .tracking(1.1)
                        .foregroundStyle(AetherTheme.primaryText)
                    Text("STUDIO")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .tracking(1.8)
                        .foregroundStyle(AetherTheme.secondaryText)
                }
            }
            Spacer(minLength: 4)
            Button {
                showingRenderQueue = true
            } label: {
                HStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .stroke(AetherTheme.secondaryText.opacity(0.3), lineWidth: 1.5)
                            .frame(width: 8, height: 8)
                        Circle()
                            .fill(renderQueue.isWorking ? Color(hex: "#38BDF8") : AetherTheme.accent)
                            .frame(width: 5, height: 5)
                    }
                    Text("RenderQ")
                        .font(.system(size: 10, weight: .semibold))
                    if activeRenderCount > 0 {
                        Text("\(activeRenderCount)")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(AetherTheme.accentInk)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(AetherTheme.accent, in: Capsule())
                    }
                }
                .foregroundStyle(AetherTheme.primaryText)
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(AetherTheme.elevated, in: Capsule())
                .overlay(Capsule().stroke(AetherTheme.separator, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Render queue, \(activeRenderCount) active jobs")

            Button {
                selectedSection = .projects
                shouldImportProjectPackage = true
            } label: {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AetherTheme.primaryText)
                    .frame(width: 38, height: 38)
                    .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(AetherTheme.separator, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open project imports")
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(AetherTheme.background)
        .overlay(alignment: .bottom) {
            Rectangle().fill(AetherTheme.separator).frame(height: 1)
        }
    }

    private var activeRenderCount: Int {
        renderQueue.jobs.filter { $0.state == .queued || $0.state == .rendering }.count
    }

    private var navigationDock: some View {
        Group {
            if selectedProjectIDs.isEmpty {
                HStack(spacing: 0) {
                    dockButton(.home)
                    dockButton(.packs)
                    Button(action: presentNewProject) {
                        Image(systemName: "plus")
                            .font(.system(size: 23, weight: .bold))
                            .foregroundStyle(AetherTheme.accentInk)
                            .frame(width: 56, height: 56)
                            .background(AetherTheme.accent, in: Circle())
                            .overlay(Circle().stroke(AetherTheme.background, lineWidth: 4))
                            .shadow(color: AetherTheme.accent.opacity(0.22), radius: 12, y: 3)
                            .frame(maxWidth: .infinity)
                            .offset(y: -9)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Create project")
                    dockButton(.projects)
                    dockButton(.settings)
                }
                .frame(height: 64)
                .background(AetherTheme.surface)
                .overlay(alignment: .top) {
                    Rectangle().fill(AetherTheme.separator).frame(height: 1)
                }
            } else {
                HStack(spacing: 10) {
                    Button {
                        selectedProjectIDs.removeAll()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AetherTheme.primaryText)
                            .frame(width: 38, height: 38)
                            .background(AetherTheme.control, in: Circle())
                    }
                    .buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(selectedProjectIDs.count) selected")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                        Text("Project selection")
                            .font(.system(size: 9))
                            .foregroundStyle(AetherTheme.secondaryText)
                    }
                    Spacer(minLength: 8)
                    Button {
                        for project in projectStore.projects where selectedProjectIDs.contains(project.id) {
                            projectStore.duplicate(project)
                        }
                        selectedProjectIDs.removeAll()
                    } label: {
                        Label("Duplicate", systemImage: "plus.square.on.square")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 10)
                            .background(AetherTheme.control, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    Button {
                        showingBulkDeleteConfirmation = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color(hex: "#F87171"))
                            .frame(width: 38, height: 38)
                            .background(Color(hex: "#F87171").opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(selectedProjectIDs.isEmpty)
                }
                .padding(.horizontal, 12)
                .frame(height: 64)
                .background(AetherTheme.surface)
                .overlay(alignment: .top) {
                    Rectangle().fill(AetherTheme.separator).frame(height: 1)
                }
            }
        }
        .background(AetherTheme.surface.ignoresSafeArea(edges: .bottom))
        .frame(maxWidth: .infinity)
    }

    private func dockButton(_ section: AppSection) -> some View {
        let selected = selectedSection == section
        return Button {
            selectedSection = section
        } label: {
            VStack(spacing: 4) {
                Image(systemName: section.symbol)
                    .font(.system(size: 19, weight: selected ? .semibold : .regular))
                    .frame(height: 22)
                Text(section.title)
                    .font(.system(size: 10, weight: selected ? .bold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? AetherTheme.accent : AetherTheme.secondaryText)
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func presentNewProject() {
        showingNewProject = true
    }

    private func openProject(_ project: EditorProject) {
        activeProject = project
    }
}
