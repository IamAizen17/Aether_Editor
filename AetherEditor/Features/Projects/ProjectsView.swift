import SwiftUI
import UniformTypeIdentifiers

private enum ProjectSort: String, CaseIterable {
    case recent = "Recently Modified"
    case oldest = "Date Created"
    case alphabetical = "Name"
}

struct ProjectsView: View {
    @EnvironmentObject private var store: ProjectStore
    let onOpen: (EditorProject) -> Void
    @Binding var selectedProjectIDs: Set<UUID>
    @Binding var shouldImportPackage: Bool
    @State private var searchText = ""
    @FocusState private var isSearchFocused: Bool
    @State private var sort: ProjectSort = .recent
    @State private var gridLayout = false
    @State private var showingImporter = false
    @State private var selectedProject: EditorProject?
    @State private var renameText = ""
    @State private var showingRename = false
    @State private var showingDelete = false
    @State private var exportDocument: AetherProjectDocument?
    @State private var showingExporter = false
    @State private var showingPackageExport = false
    @State private var showingPackageImport = false
    @State private var pendingImportData: Data?
    @State private var pendingImportFileName = ""
    @State private var requiresLegacyPackagePassword = false
    @State private var packageActivity: String?

    private var visibleProjects: [EditorProject] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = store.projects.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        switch sort {
        case .recent: return filtered.sorted { $0.modifiedAt > $1.modifiedAt }
        case .oldest: return filtered.sorted { $0.createdAt < $1.createdAt }
        case .alphabetical: return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 19) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(selectedProjectIDs.isEmpty ? "Projects" : "Select Projects")
                            .font(.system(size: 27, weight: .bold, design: .rounded))
                        Text(selectedProjectIDs.isEmpty ? "\(store.projects.count) saved project\(store.projects.count == 1 ? "" : "s")" : "\(selectedProjectIDs.count) selected")
                            .font(.system(size: 12)).foregroundStyle(AetherTheme.secondaryText)
                    }
                    Spacer()
                    Menu {
                        ForEach(ProjectSort.allCases, id: \.self) { option in
                            Button { sort = option } label: {
                                if sort == option { Label(option.rawValue, systemImage: "checkmark") }
                                else { Text(option.rawValue) }
                            }
                        }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "arrow.up.arrow.down.circle").font(.system(size: 15, weight: .semibold))
                            Text(sort.rawValue).font(.system(size: 11, weight: .semibold))
                            Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                        }
                        .foregroundStyle(AetherTheme.primaryText).padding(.horizontal, 12).padding(.vertical, 11)
                        .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherTheme.separator, lineWidth: 1))
                    }
                    Button { gridLayout.toggle() } label: {
                        Image(systemName: gridLayout ? "list.bullet" : "square.grid.2x2")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                            .frame(width: 38, height: 38)
                            .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .accessibilityLabel(gridLayout ? "Show projects as a list" : "Show projects as a grid")
                    Button { showingImporter = true } label: {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(AetherTheme.accentInk)
                            .frame(width: 38, height: 38)
                            .background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .accessibilityLabel("Import project package")
                }

                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass").foregroundStyle(AetherTheme.secondaryText)
                    TextField("Search projects", text: $searchText)
                        .font(.system(size: 13)).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($isSearchFocused)
                        .submitLabel(.done)
                        .onSubmit { isSearchFocused = false }
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(AetherTheme.secondaryText)
                        }
                        .accessibilityLabel("Clear search")
                    }
                    if isSearchFocused {
                        Button("Done") { isSearchFocused = false }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AetherTheme.accent)
                            .accessibilityLabel("Dismiss keyboard")
                    }
                }
                .padding(13).background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(AetherTheme.separator, lineWidth: 1))

                if visibleProjects.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "rectangle.stack").font(.system(size: 30, weight: .ultraLight)).foregroundStyle(AetherTheme.accent)
                        Text(searchText.isEmpty ? "No projects yet" : "No matching projects").font(.system(size: 16, weight: .semibold))
                        Text(searchText.isEmpty ? "Create a composition from the + button." : "Try a different search.")
                            .font(.system(size: 12)).foregroundStyle(AetherTheme.secondaryText)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 38)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                } else if gridLayout {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(visibleProjects) { project in projectGridCard(project) }
                    }
                } else {
                    LazyVStack(spacing: 9) {
                        ForEach(visibleProjects) { project in projectRow(project) }
                    }
                }
                if let error = store.lastError { Text(error).font(.footnote).foregroundStyle(.orange) }
            }
            .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 25)
            .frame(maxWidth: 850).frame(maxWidth: .infinity)
        }
        .background(AetherTheme.background)
        .scrollDismissesKeyboard(.interactively)
        .onAppear(perform: consumePackageImportRequest)
        .onChange(of: shouldImportPackage) { requested in
            if requested {
                showingImporter = true
                shouldImportPackage = false
            }
        }
        .overlay {
            if let packageActivity {
                VStack(spacing: 10) {
                    ProgressView()
                    Text(packageActivity)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(AetherTheme.primaryText)
                }
                .padding(18)
                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AetherTheme.separator, lineWidth: 1))
            }
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [
            UTType(filenameExtension: "aetherpjf") ?? .data
        ], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let fileName = url.lastPathComponent
                packageActivity = "Reading project package…"
                Task { @MainActor in
                    do {
                        let data = try await Task.detached(priority: .userInitiated) {
                            let access = url.startAccessingSecurityScopedResource()
                            defer { if access { url.stopAccessingSecurityScopedResource() } }
                            return try Data(contentsOf: url, options: .mappedIfSafe)
                        }.value
                        pendingImportData = data
                        pendingImportFileName = fileName
                        requiresLegacyPackagePassword = ProjectPackageService.requiresLegacyPassword(data)
                        showingPackageImport = true
                    } catch {
                        store.lastError = "Project import failed: \(error.localizedDescription)"
                    }
                    packageActivity = nil
                }
            case .failure(let error):
                store.lastError = "Project import failed: \(error.localizedDescription)"
            }
        }
        .alert("Rename Project", isPresented: $showingRename) {
            TextField("Project name", text: $renameText)
            Button("Cancel", role: .cancel) { selectedProject = nil }
            Button("Save") {
                if let selectedProject { store.rename(selectedProject, to: renameText) }
                selectedProject = nil
            }
        }
        .confirmationDialog("Delete this project?", isPresented: $showingDelete, titleVisibility: .visible) {
            Button("Delete Project", role: .destructive) {
                if let selectedProject { store.delete(selectedProject) }
                selectedProject = nil
            }
            Button("Cancel", role: .cancel) { selectedProject = nil }
        } message: {
            Text("The project manifest and its imported media will be deleted.")
        }
        .fileExporter(isPresented: $showingExporter, document: exportDocument, contentType: .data,
                      defaultFilename: (selectedProject?.name.replacingOccurrences(of: " ", with: "-") ?? "Aether-Project") + ".aetherpjf") { result in
            if case .failure(let error) = result { store.lastError = "Project export failed: \(error.localizedDescription)" }
        }
        .sheet(isPresented: $showingPackageExport) {
            if let project = selectedProject {
                ProjectPackageExportSheet(projectName: project.name) { includeMedia in
                    packageActivity = includeMedia ? "Preparing project and media…" : "Preparing project…"
                    Task { @MainActor in
                        let data = await store.exportProject(project, includeMedia: includeMedia)
                        packageActivity = nil
                        guard let data else { return }
                        exportDocument = AetherProjectDocument(data: data)
                        showingExporter = true
                    }
                }
            }
        }
        .sheet(isPresented: $showingPackageImport) {
            ProjectPackageImportSheet(requiresLegacyPassword: requiresLegacyPackagePassword) { legacyPassword in
                guard let data = pendingImportData else { return }
                let fileName = pendingImportFileName
                packageActivity = "Importing project…"
                Task { @MainActor in
                    await store.importProject(data: data, fileName: fileName, password: legacyPassword)
                    pendingImportData = nil
                    pendingImportFileName = ""
                    packageActivity = nil
                }
            }
        }
    }

    private func projectRow(_ project: EditorProject) -> some View {
        let isSelected = selectedProjectIDs.contains(project.id)
        return HStack(spacing: 9) {
            Button {
                if selectedProjectIDs.isEmpty { onOpen(project) }
                else { toggleSelection(project) }
            } label: {
                HStack(spacing: 11) {
                    ProjectThumbnail(project: project, height: 66)
                        .frame(width: 66)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(project.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                            .lineLimit(1)
                        Text("\(project.aspectRatioLabel) · \(project.width) × \(project.height)")
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(AetherTheme.secondaryText)
                        HStack(spacing: 5) {
                            Text("\(project.frameRate) fps")
                            Text("·")
                            Text(String(format: "%.1fs", max(project.duration, 0)))
                            Text("·")
                            Text(projectSize(project))
                        }
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(AetherTheme.subtleText)
                    }
                    Spacer(minLength: 0)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 21))
                            .foregroundStyle(AetherTheme.accent)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu { projectContextMenu(project, isSelected: isSelected) }
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.45)
                    .onEnded { _ in toggleSelection(project) }
            )

            if !isSelected {
                Menu {
                    projectActionMenu(project)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(AetherTheme.secondaryText)
                        .frame(width: 34, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Project actions for \(project.name)")
            }
        }
        .padding(8)
        .frame(minHeight: 82)
        .background(isSelected ? AetherTheme.accent.opacity(0.09) : AetherTheme.surface, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(isSelected ? AetherTheme.accent.opacity(0.65) : AetherTheme.separator, lineWidth: 1))
    }

    private func projectGridCard(_ project: EditorProject) -> some View {
        let isSelected = selectedProjectIDs.contains(project.id)
        return Button {
            if selectedProjectIDs.isEmpty { onOpen(project) }
            else { toggleSelection(project) }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                ProjectThumbnail(project: project, height: 112)
                Text(project.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AetherTheme.primaryText)
                    .lineLimit(1)
                Text("\(project.aspectRatioLabel) · \(project.frameRate) fps")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(AetherTheme.secondaryText)
                    .lineLimit(1)
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(isSelected ? AetherTheme.accent : AetherTheme.separator, lineWidth: 1))
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 19))
                        .foregroundStyle(AetherTheme.accent)
                        .padding(8)
                }
            }
        }
        .buttonStyle(.plain)
        .contextMenu { projectContextMenu(project, isSelected: isSelected) }
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45)
                .onEnded { _ in toggleSelection(project) }
        )
    }

    private func consumePackageImportRequest() {
        guard shouldImportPackage else { return }
        showingImporter = true
        shouldImportPackage = false
    }

    @ViewBuilder
    private func projectActionMenu(_ project: EditorProject) -> some View {
        Button { toggleSelection(project) } label: { Label("Select", systemImage: "checkmark.circle") }
        Button {
            selectedProject = project
            showingPackageExport = true
        } label: { Label("Export as Project File", systemImage: "square.and.arrow.up") }
        Button {
            selectedProject = project
            renameText = project.name
            showingRename = true
        } label: { Label("Rename Project", systemImage: "pencil") }
        Button { store.duplicate(project) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
        Button(role: .destructive) {
            selectedProject = project
            showingDelete = true
        } label: { Label("Delete", systemImage: "trash") }
    }

    @ViewBuilder
    private func projectContextMenu(_ project: EditorProject, isSelected: Bool) -> some View {
        Button { toggleSelection(project) } label: {
            Label(isSelected ? "Deselect" : "Select", systemImage: isSelected ? "checkmark.circle.fill" : "checkmark.circle")
        }
        Button { onOpen(project) } label: { Label("Open Project", systemImage: "arrow.up.right.square") }
        Button {
            selectedProject = project
            showingPackageExport = true
        } label: { Label("Export as Project File", systemImage: "square.and.arrow.up") }
        Button {
            selectedProject = project
            renameText = project.name
            showingRename = true
        } label: { Label("Rename Project", systemImage: "pencil") }
        Button { store.duplicate(project) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
        Button(role: .destructive) {
            selectedProject = project
            showingDelete = true
        } label: { Label("Delete", systemImage: "trash") }
    }

    private func toggleSelection(_ project: EditorProject) {
        if selectedProjectIDs.contains(project.id) { selectedProjectIDs.remove(project.id) }
        else { selectedProjectIDs.insert(project.id) }
    }

    private func projectSize(_ project: EditorProject) -> String {
        let bytes = project.media.reduce(Int64(0)) { partial, asset in
            let url = (try? ProjectRepository().mediaURL(for: asset, projectID: project.id))
            let size = (try? url?.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? nil
            return partial + Int64(size ?? 0)
        }
        if bytes < 1_048_576 { return "\(bytes / 1_024) KB" }
        return String(format: "%.1f MB", Double(bytes) / 1_048_576)
    }
}

struct AetherProjectDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
