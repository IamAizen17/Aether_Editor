import SwiftUI

struct ProjectLibraryView: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var showingNewProject = false
    @State private var projectName = ""

    var body: some View {
        NavigationStack {
            ZStack {
                AetherTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("AETHER")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .tracking(3)
                                    .foregroundStyle(AetherTheme.accent)
                                Text("Your projects")
                                    .font(.system(size: 30, weight: .bold))
                            }
                            Spacer()
                            Button {
                                showingNewProject = true
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 17, weight: .semibold))
                                    .frame(width: 44, height: 44)
                                    .background(AetherTheme.elevated, in: Circle())
                            }
                            .accessibilityLabel("New project")
                        }

                        Button {
                            showingNewProject = true
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "plus")
                                    .font(.system(size: 22, weight: .medium))
                                    .frame(width: 48, height: 48)
                                    .background(AetherTheme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Create a project").font(.headline)
                                    Text("Start with a new composition").font(.caption).foregroundStyle(AetherTheme.secondaryText)
                                }
                                Spacer()
                                Image(systemName: "arrow.up.right").foregroundStyle(AetherTheme.accent)
                            }
                            .padding(16)
                            .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 20))
                        }
                        .buttonStyle(.plain)

                        if !store.projects.isEmpty {
                            Text("RECENT").font(.caption.weight(.bold)).tracking(1.5).foregroundStyle(AetherTheme.secondaryText)
                            ForEach(store.projects) { project in
                                NavigationLink {
                                    EditorWorkspaceView(project: project)
                                } label: {
                                    ProjectRow(project: project)
                                }
                                .buttonStyle(.plain)
                            }
                        } else {
                            VStack(spacing: 10) {
                                Image(systemName: "film").font(.system(size: 30)).foregroundStyle(AetherTheme.secondaryText)
                                Text("No projects yet").font(.headline)
                                Text("Create a project to start editing.")
                                    .font(.caption).foregroundStyle(AetherTheme.secondaryText)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 44)
                        }
                        if let error = store.lastError {
                            Text(error).font(.footnote).foregroundStyle(.red)
                        }
                    }
                    .padding(20)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .alert("New project", isPresented: $showingNewProject) {
                TextField("Project name", text: $projectName)
                Button("Cancel", role: .cancel) { projectName = "" }
                Button("Create") { _ = store.createProject(name: projectName); projectName = "" }
            } message: {
                Text("You can change composition settings later.")
            }
        }
    }
}

private struct ProjectRow: View {
    let project: EditorProject

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 12)
                .fill(AetherTheme.elevated)
                .frame(width: 58, height: 68)
                .overlay(Image(systemName: "film").font(.title2).foregroundStyle(AetherTheme.accent))
            VStack(alignment: .leading, spacing: 5) {
                Text(project.name).font(.headline).foregroundStyle(.white)
                Text("\(project.width) × \(project.height) · \(project.frameRate) FPS")
                    .font(.caption).foregroundStyle(AetherTheme.secondaryText)
                Text("\(project.media.count) media items").font(.caption2).foregroundStyle(AetherTheme.secondaryText)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(AetherTheme.secondaryText)
        }
        .padding(12)
        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}
