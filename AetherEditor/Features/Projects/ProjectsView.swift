import SwiftUI
import UniformTypeIdentifiers

private enum ProjectSort: String, CaseIterable {
    case recent = "Recent"
    case oldest = "Oldest"
    case alphabetical = "Alphabetical"
}

struct ProjectsView: View {
    @EnvironmentObject private var store: ProjectStore
    let onOpen: (EditorProject) -> Void
    @State private var searchText = ""
    @State private var sort: ProjectSort = .recent
    @State private var showingImporter = false
    @State private var selectedProject: EditorProject?
    @State private var renameText = ""
    @State private var showingRename = false
    @State private var showingDelete = false
    @State private var exportDocument: AetherProjectDocument?
    @State private var showingExporter = false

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
                        Text("Projects").font(.system(size: 27, weight: .bold, design: .rounded))
                        Text("\(store.projects.count) saved project\(store.projects.count == 1 ? "" : "s")")
                            .font(.system(size: 12)).foregroundStyle(AetherTheme.secondaryText)
                    }
                    Spacer()
                    Menu {
                        ForEach(ProjectSort.allCases, id: \.self) { option in
                            Button {
                                sort = option
                            } label: {
                                if sort == option {
                                    Label(option.rawValue, systemImage: "checkmark")
                                } else {
                                    Text(option.rawValue)
                                }
                            }
                        }
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(AetherTheme.elevated, in: Capsule())
                    }
                    Button { showingImporter = true } label: {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(AetherTheme.background)
                            .frame(width: 39, height: 39)
                            .background(AetherTheme.accent, in: Circle())
                    }
                    .accessibilityLabel("Import project file")
                }

                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass").foregroundStyle(AetherTheme.secondaryText)
                    TextField("Search projects", text: $searchText)
                        .font(.system(size: 13))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(AetherTheme.secondaryText)
                        }
                    }
                }
                .padding(13)
                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(AetherTheme.separator, lineWidth: 1))

                if visibleProjects.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "rectangle.stack").font(.system(size: 30, weight: .ultraLight)).foregroundStyle(AetherTheme.accent)
                        Text(searchText.isEmpty ? "No projects yet" : "No matching projects")
                            .font(.system(size: 16, weight: .semibold))
                        Text(searchText.isEmpty ? "Create a composition from the + button." : "Try a different search.")
                            .font(.system(size: 12)).foregroundStyle(AetherTheme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 38)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                } else {
                    ForEach(visibleProjects) { project in
                        projectRow(project)
                    }
                }

                if let error = store.lastError {
                    Text(error).font(.footnote).foregroundStyle(.orange)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 25)
            .padding(.bottom, 25)
            .frame(maxWidth: 850)
            .frame(maxWidth: .infinity)
        }
        .background(AetherTheme.background)
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [UTType(filenameExtension: "aetherpjf") ?? .data, UTType(filenameExtension: "aep") ?? .data, .xml], allowsMultipleSelection: false) { result in
            do {
                let url = try result.get().first
                guard let url else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                store.importProject(data: data, fileName: url.lastPathComponent)
            } catch {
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
        .fileExporter(
            isPresented: $showingExporter,
            document: exportDocument,
            contentType: .data,
            defaultFilename: selectedProject?.name.replacingOccurrences(of: " ", with: "-") ?? "Aether-Project"
        ) { result in
            if case .failure(let error) = result {
                store.lastError = "Project export failed: \(error.localizedDescription)"
            }
        }
    }

    private func projectRow(_ project: EditorProject) -> some View {
        HStack(spacing: 12) {
            ProjectThumbnail(project: project, height: 86).frame(width: 94)
            VStack(alignment: .leading, spacing: 5) {
                Text(project.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                Text("\(project.aspectRatioLabel)  ·  \(project.width) × \(project.height)")
                    .font(.system(size: 9, weight: .medium, design: .monospaced)).foregroundStyle(AetherTheme.secondaryText)
                HStack(spacing: 9) {
                    Text("\(project.frameRate) FPS")
                    Text("·")
                    Text(project.modifiedAt, style: .date)
                }
                .font(.system(size: 10)).foregroundStyle(AetherTheme.subtleText)
                Text(projectSize(project))
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(AetherTheme.secondaryText)
            }
            Spacer(minLength: 0)
            Menu {
                Button { onOpen(project) } label: { Label("Select", systemImage: "checkmark.circle") }
                Button {
                    guard let data = store.exportProject(project) else { return }
                    exportDocument = AetherProjectDocument(data: data)
                    selectedProject = project
                    showingExporter = true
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
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(AetherTheme.secondaryText)
                    .frame(width: 32, height: 38)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Project actions for \(project.name)")
        }
        .padding(10)
        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(AetherTheme.separator, lineWidth: 1))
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

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
