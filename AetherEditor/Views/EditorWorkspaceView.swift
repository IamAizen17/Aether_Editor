import SwiftUI
import UniformTypeIdentifiers

struct EditorWorkspaceView: View {
    @EnvironmentObject private var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @State var project: EditorProject
    @State private var showingImporter = false
    @State private var importError: String?

    private let importer = MediaImporter()

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                topBar
                preview
                    .frame(maxHeight: .infinity)
                playbackBar
                timeline
                    .frame(height: max(180, min(geometry.size.height * 0.34, 310)))
                bottomDock
            }
            .background(Color(red: 0.025, green: 0.03, blue: 0.034))
        }
        .navigationBarBackButtonHidden()
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.movie, .video, .image, .audio],
            allowsMultipleSelection: true,
            onCompletion: handleImport
        )
        .alert("Import failed", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK") { importError = nil }
        } message: {
            Text(importError ?? "")
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.headline)
            }
            Text(project.name)
                .font(.headline)
                .lineLimit(1)
            Spacer()
            Button {} label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(true)
            Button {} label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(true)
            Button {} label: { Image(systemName: "square.and.arrow.up") }
                .disabled(true)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(Color.black)
    }

    private var preview: some View {
        ZStack {
            Color(red: 0.07, green: 0.08, blue: 0.085)
            VStack(spacing: 12) {
                Image(systemName: "play.rectangle")
                    .font(.system(size: 42, weight: .light))
                    .foregroundStyle(.white.opacity(0.25))
                Text("Composition Preview")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.5))
                Text("Preview rendering is the next engine milestone")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.3))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Text("00:00:00:00")
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
                .padding(10)
        }
    }

    private var playbackBar: some View {
        HStack {
            Text("00:00:00:00")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
            Spacer()
            Button {} label: { Image(systemName: "backward.end.fill") }
            Button {} label: { Image(systemName: "play.fill").font(.title3) }
            Button {} label: { Image(systemName: "forward.end.fill") }
            Spacer()
            Button { showingImporter = true } label: {
                Image(systemName: "plus")
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .frame(height: 48)
        .background(Color.black)
    }

    private var timeline: some View {
        VStack(spacing: 0) {
            HStack {
                Text("TIMELINE")
                    .font(.caption2.weight(.bold))
                    .tracking(1.5)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(project.media.count) ASSETS")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
            if project.media.isEmpty {
                ContentUnavailableView(
                    "Import Media",
                    systemImage: "plus.square.dashed",
                    description: Text("Add video, images, or audio to this project.")
                )
            } else {
                List {
                    ForEach(project.media) { asset in
                        HStack(spacing: 10) {
                            Image(systemName: icon(for: asset.kind))
                                .foregroundStyle(.green)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(asset.name).font(.subheadline)
                                Text(asset.kind.rawValue.capitalized)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: asset.fileSize, countStyle: .file))
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        .listRowBackground(Color.white.opacity(0.035))
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(Color(red: 0.045, green: 0.05, blue: 0.055))
    }

    private var bottomDock: some View {
        HStack {
            dockItem("Select", icon: "cursorarrow")
            dockItem("Media", icon: "photo.on.rectangle", action: { showingImporter = true })
            dockItem("Transform", icon: "move.3d")
            dockItem("Effects", icon: "slider.horizontal.3")
            dockItem("Text", icon: "textformat")
            dockItem("Layers", icon: "square.3.layers.3d")
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Color.black)
    }

    private func dockItem(_ title: String, icon: String, action: @escaping () -> Void = {}) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 17))
                Text(title).font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(title == "Select" ? Color.green : Color.white.opacity(0.65))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .disabled(title != "Media" && title != "Select")
    }

    private func icon(for kind: MediaKind) -> String {
        switch kind {
        case .video: return "film"
        case .image: return "photo"
        case .audio: return "waveform"
        case .unknown: return "doc"
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            for url in urls {
                do {
                    let asset = try importer.importFile(from: url, into: project, store: store)
                    project.media.append(asset)
                } catch {
                    importError = error.localizedDescription
                }
            }
            store.update(project)
        case .failure(let error):
            importError = error.localizedDescription
        }
    }
}
