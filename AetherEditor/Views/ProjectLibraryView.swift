import SwiftUI

struct ProjectLibraryView: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var showingCreateProject = false
    @State private var projectName = "Untitled Project"
    @State private var activeProject: EditorProject?
    @State private var openingCreatedProject = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.035, green: 0.043, blue: 0.047).ignoresSafeArea()
                VStack(alignment: .leading, spacing: 24) {
                    header
                    Button {
                        projectName = "Untitled Project"
                        showingCreateProject = true
                    } label: {
                        Label("New Project", systemImage: "plus")
                            .font(.headline)
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 17)
                            .background(Color.green, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)

                    if store.projects.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "film.stack")
                                .font(.system(size: 36))
                                .foregroundStyle(.secondary)
                            Text("No Projects Yet").font(.headline)
                            Text("Create a project to start building your edit.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(store.projects) { project in
                                    NavigationLink {
                                        EditorWorkspaceView(project: project)
                                    } label: {
                                        projectRow(project)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingCreateProject) {
                createProjectSheet
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
            }
            .navigationDestination(isPresented: $openingCreatedProject) {
                if let activeProject {
                    EditorWorkspaceView(project: activeProject)
                }
            }
            .alert("Aether Editor", isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )) {
                Button("OK") { store.errorMessage = nil }
            } message: {
                Text(store.errorMessage ?? "")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("AETHER")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .tracking(3)
                    .foregroundStyle(.green)
                Spacer()
                Image(systemName: "slider.horizontal.3")
                    .foregroundStyle(.secondary)
            }
            Text("Your workspace")
                .font(.system(size: 30, weight: .bold, design: .rounded))
            Text("Projects")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func projectRow(_ project: EditorProject) -> some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.white.opacity(0.07))
                .frame(width: 58, height: 58)
                .overlay {
                    Image(systemName: "film")
                        .font(.title2)
                        .foregroundStyle(.green)
                }
            VStack(alignment: .leading, spacing: 5) {
                Text(project.name).font(.headline).foregroundStyle(.primary)
                Text("\(project.media.count) media assets")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 14))
    }

    private var createProjectSheet: some View {
        NavigationStack {
            Form {
                Section("Project name") {
                    TextField("Untitled Project", text: $projectName)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .navigationTitle("New Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingCreateProject = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        if let project = store.createProject(name: projectName) {
                            activeProject = project
                            showingCreateProject = false
                            openingCreatedProject = true
                        }
                    }
                    .disabled(projectName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
