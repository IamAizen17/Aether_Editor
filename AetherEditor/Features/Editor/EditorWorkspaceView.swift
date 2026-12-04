import SwiftUI
import UniformTypeIdentifiers

struct EditorWorkspaceView: View {
    @EnvironmentObject private var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @State private var project: EditorProject
    @State private var showingImporter = false

    init(project: EditorProject) {
        _project = State(initialValue: project)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.headline)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(project.name).font(.headline)
                    Text("1080 × 1920 · 30 FPS").font(.caption2).foregroundStyle(AetherTheme.secondaryText)
                }
                Spacer()
                Button { showingImporter = true } label: {
                    Image(systemName: "plus").font(.headline).frame(width: 38, height: 38)
                        .background(AetherTheme.elevated, in: Circle())
                }
                .accessibilityLabel("Import media")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Spacer(minLength: 12)
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Color.black)
                VStack(spacing: 10) {
                    Image(systemName: "rectangle.portrait").font(.system(size: 42)).foregroundStyle(.white.opacity(0.2))
                    Text("Composition preview").font(.caption).foregroundStyle(.white.opacity(0.4))
                }
            }
            .aspectRatio(9 / 16, contentMode: .fit)
            .frame(maxHeight: 380)
            .padding(.horizontal, 32)
            Spacer(minLength: 12)

            TimelinePanel(media: project.media)
                .frame(height: 230)
        }
        .background(AetherTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.movie, .video, .image, .audio],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                project = store.importMedia(from: urls, into: project)
            case .failure(let error):
                store.lastError = "Import failed: \(error.localizedDescription)"
            }
        }
    }
}
