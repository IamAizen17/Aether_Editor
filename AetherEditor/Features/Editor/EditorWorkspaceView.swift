import AVFoundation
import AVKit
import SwiftUI
import PhotosUI
import CoreTransferable
import UniformTypeIdentifiers

private enum ImportMode { case media, audio }

private struct ImportedPhotoVideo: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let fileExtension = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(fileExtension)
            try FileManager.default.copyItem(at: received.file, to: destination)
            return ImportedPhotoVideo(url: destination)
        }
    }
}

struct EditorWorkspaceView: View {
    @EnvironmentObject private var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @State private var project: EditorProject
    @State private var player: AVPlayer?
    @State private var loopObserver: Any?
    @State private var selectedAssetID: UUID?
    @State private var selectedTool: EditorTool = .select
    @State private var showingImporter = false
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var showingSettings = false
    @State private var showingLayerSettings = false
    @State private var showingMore = false
    @State private var showingRename = false
    @State private var showingNotice = false
    @State private var notice = ""
    @State private var renameValue = ""
    @State private var importMode: ImportMode = .media
    @State private var isPlaying = false
    @State private var loopEnabled = false
    @State private var beatMarkers: [Double] = []
    @State private var showGrid = false
    @State private var compositionScale = 1.0
    @State private var cameraMode = "Main Camera"
    @State private var timelineExpanded = false
    @State private var previewQuality = "Auto"

    private let repository = ProjectRepository()

    init(project: EditorProject) {
        _project = State(initialValue: project)
        _previewQuality = State(initialValue: project.previewSettings.quality)
    }

    private var selectedAsset: MediaAsset? { project.media.first { $0.id == selectedAssetID } }
    private var selectedURL: URL? {
        guard let selectedAsset else { return nil }
        return try? repository.mediaURL(for: selectedAsset, projectID: project.id)
    }

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 760
            VStack(spacing: 0) {
                header
                if wide {
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            preview.frame(maxWidth: .infinity, maxHeight: .infinity)
                            transport
                        }
                        Rectangle().fill(AetherTheme.separator).frame(width: 1)
                        VStack(spacing: 0) {
                            timelineHeader
                            TimelinePanel(media: project.media, selectedAssetID: $selectedAssetID)
                        }
                        .frame(width: min(geometry.size.width * 0.4, 460))
                    }
                    EditorToolDock(selection: $selectedTool, onImportMedia: { startImport(.media) }, onImportAudio: { startImport(.audio) }, onMore: { showingMore = true }, onSelectTool: chooseTool)
                } else {
                    preview.frame(maxWidth: .infinity, maxHeight: .infinity)
                    transport
                    timelineHeader
                    TimelinePanel(media: project.media, selectedAssetID: $selectedAssetID)
                        .frame(height: timelineExpanded ? geometry.size.height * 0.52 : 190)
                    EditorToolDock(selection: $selectedTool, onImportMedia: { startImport(.media) }, onImportAudio: { startImport(.audio) }, onMore: { showingMore = true }, onSelectTool: chooseTool)
                }
            }
            .background(AetherTheme.background)
            .onAppear {
                configurePlayer()
            }
            .onChange(of: selectedAssetID) { _ in configurePlayer() }
            .onChange(of: project.previewSettings.quality) { value in previewQuality = value }
        .onChange(of: project.previewSettings.quality) { value in previewQuality = value }
            .onChange(of: project.previewSettings.quality) { quality in previewQuality = quality }
            .onChange(of: project.media) { _ in
                selectedAssetID = project.media.last?.id
            }
            .onChange(of: selectedPhotoItems) { items in
                guard !items.isEmpty else { return }
                importPhotos(items)
            }
            .onDisappear {
                player?.pause()
                removeLoopObserver()
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: importMode == .audio ? [.audio] : [.movie, .video, .image, .audio], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    project = store.importMedia(from: urls, into: project)
                    if selectedAssetID == nil { selectedAssetID = project.media.last?.id }
                case .failure(let error):
                    store.lastError = "Import failed: \(error.localizedDescription)"
                }
            }
        }
        .background(AetherTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingSettings, onDismiss: { store.save(project) }) {
            ProjectSettingsPanel(project: $project, onImportFFX: { showNotice("FFX preset decoding is not connected yet.") }, onImportPreset: { showNotice("Aether Preset decoding is not connected yet.") })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showingLayerSettings) {
            if let selectedAsset {
                LayerSettingsPanel(asset: selectedAsset)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showingMore) {
            MoreEditorToolsPanel { title in
                showingMore = false
                showNotice("\(title) will be enabled as its editor engine is implemented.")
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .alert("Rename Project", isPresented: $showingRename) {
            TextField("Project name", text: $renameValue)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let name = renameValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { project.name = name; store.save(project) }
            }
        } message: { Text("Choose a name for this composition.") }
        .alert("Aether Editor", isPresented: $showingNotice) {
            Button("OK", role: .cancel) {}
        } message: { Text(notice) }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold))
                    .frame(width: 38, height: 38)
                    .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherTheme.separator, lineWidth: 1))
            }
            .accessibilityLabel("Back")
            Button {
                renameValue = project.name
                showingRename = true
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(project.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text("\(project.width) × \(project.height) · \(project.frameRate) FPS")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(AetherTheme.secondaryText)
                }
                .foregroundStyle(AetherTheme.primaryText).frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Rename project")
            Button { if selectedAsset == nil { showingSettings = true } else { showingLayerSettings = true } } label: {
                Image(systemName: "slider.horizontal.3").font(.system(size: 15, weight: .semibold))
                    .frame(width: 38, height: 38).background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
            }
            .accessibilityLabel(selectedAsset == nil ? "Project settings" : "Layer settings")
            Button { showNotice("Video rendering and export are not available yet. You can export the project file from Projects.") } label: {
                Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(AetherTheme.background).frame(width: 40, height: 38)
                    .background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 12))
            }
            .accessibilityLabel("Export")
        }
        .foregroundStyle(AetherTheme.primaryText).padding(.horizontal, 13).padding(.vertical, 8)
        .background(AetherTheme.background)
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private var preview: some View {
        VStack(spacing: 8) {
            HStack {
                Label("COMPOSITION", systemImage: "circle.fill")
                    .font(.system(size: 9, weight: .bold)).tracking(1.1)
                    .foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                PhotosPicker(
                    selection: $selectedPhotoItems,
                    maxSelectionCount: 20,
                    matching: .any(of: [.images, .videos]),
                    photoLibrary: .shared()
                ) {
                    Label("Photos", systemImage: "photo.on.rectangle.angled")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(AetherTheme.accent)
                }
                .accessibilityLabel("Import photos and videos from Photos")
                Menu {
                    ForEach(["Auto", "Full", "Half", "Quarter", "Eighth"], id: \.self) { quality in
                        Button {
                            previewQuality = quality
                            project.previewSettings.quality = quality
                            store.save(project)
                        } label: {
                            if previewQuality == quality { Label(quality, systemImage: "checkmark") }
                            else { Text(quality) }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(previewQuality.uppercased())
                        Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
                    }
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(AetherTheme.accent)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(AetherTheme.accent.opacity(0.10), in: Capsule())
                    .overlay(Capsule().stroke(AetherTheme.accent.opacity(0.25), lineWidth: 1))
                }
                .accessibilityLabel("Preview quality: \(previewQuality)")
            }
            .padding(.horizontal, 16).padding(.top, 9)
            EditorPreviewCanvas(project: project, selectedAsset: selectedAsset, mediaURL: selectedURL, player: player, scale: $compositionScale, isScaleLocked: project.previewSettings.lockCompositionScale, showGrid: showGrid)
                .frame(maxWidth: 560, maxHeight: .infinity).padding(.horizontal, 12)
            if let error = store.lastError {
                Text(error).font(.system(size: 9)).foregroundStyle(.red)
                    .lineLimit(2).padding(.horizontal, 12).padding(.vertical, 6)
            }
            if selectedTool != .select {
                HStack(spacing: 7) {
                    Image(systemName: selectedTool.symbol).foregroundStyle(AetherTheme.accent)
                    Text(selectedTool.title).font(.caption.weight(.semibold))
                    Text("Tool selected").font(.caption).foregroundStyle(AetherTheme.secondaryText)
                }
                .padding(.horizontal, 11).padding(.vertical, 7)
                .background(AetherTheme.elevated, in: Capsule())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AetherTheme.background)
    }

    private var transport: some View {
        HStack(spacing: 0) {
            Button {} label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(true).accessibilityLabel("Undo")
            Button {} label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(true).accessibilityLabel("Redo")
            Spacer(minLength: 2)
            Button { jumpToMarker(-1) } label: { Image(systemName: "backward.end.alt").frame(width: 30, height: 38) }
                .accessibilityLabel("Previous beat marker")
            Button {
                if isPlaying { player?.pause() } else { player?.play() }
                isPlaying.toggle()
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .bold)).foregroundStyle(AetherTheme.background)
                    .frame(width: 39, height: 39).background(AetherTheme.accent, in: Circle())
            }
            .disabled(player == nil)
            .accessibilityLabel(isPlaying ? "Pause" : "Play")
            .onLongPressGesture(minimumDuration: 0.45) {
                loopEnabled.toggle()
                if loopEnabled { player?.seek(to: .zero); player?.play(); isPlaying = true }
            }
            Button { addMarker() } label: {
                Image(systemName: "waveform.path").frame(width: 34, height: 38)
                    .foregroundStyle(beatMarkers.isEmpty ? AetherTheme.secondaryText : AetherTheme.accent)
            }
            .accessibilityLabel("Add beat marker")
            Button { jumpToMarker(1) } label: { Image(systemName: "forward.end.alt").frame(width: 30, height: 38) }
                .accessibilityLabel("Next beat marker")
            Menu {
                Button { selectedAssetID = project.media.first?.id } label: { Label("Select All Layers", systemImage: "square.stack") }
                Divider()
                Button { showNotice("Layer duplication requires the clip model.") } label: { Label("Duplicate Layer", systemImage: "plus.square.on.square") }.disabled(selectedAsset == nil)
                Button { showNotice("Preset saving is not connected yet.") } label: { Label("Save Preset", systemImage: "bookmark") }.disabled(selectedAsset == nil)
                Button { showNotice("Layer copying is not connected yet.") } label: { Label("Copy Layer", systemImage: "doc.on.doc") }.disabled(selectedAsset == nil)
                Button { showNotice("There is no copied layer.") } label: { Label("Paste Layer", systemImage: "doc.on.clipboard") }
                Button { showNotice("Style clipboard is not connected yet.") } label: { Label("Paste Style", systemImage: "paintbrush.pointed") }
            } label: { Image(systemName: "square.stack.3d.up").frame(width: 34, height: 38) }
            .accessibilityLabel("Layer actions")
            Menu {
                Picker("Composition Scale", selection: $compositionScale) {
                    Text("25%").tag(0.25)
                    Text("50%").tag(0.50)
                    Text("75%").tag(0.75)
                    Text("100%").tag(1.0)
                    Text("200%").tag(2.0)
                }
                .disabled(project.previewSettings.lockCompositionScale)
                Button("Reset to 100%") { compositionScale = 1.0 }
                    .disabled(project.previewSettings.lockCompositionScale)
                Divider()
                Picker("Camera", selection: $cameraMode) {
                    Text("Main Camera").tag("Main Camera")
                    Text("3D Camera · Coming Soon").tag("3D Camera").disabled(true)
                }
                Toggle("Grid", isOn: $showGrid)
                Toggle("Loop Preview", isOn: $loopEnabled)
            } label: { Image(systemName: "square.dashed").frame(width: 34, height: 38) }
            .accessibilityLabel("Composition view")
        }
        .font(.system(size: 13, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
        .padding(.horizontal, 8).frame(height: 51)
        .background(AetherTheme.surface)
        .overlay(alignment: .top) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private var timelineHeader: some View {
        HStack(spacing: 8) {
            Text("TIMELINE").font(.system(size: 9, weight: .bold)).tracking(1.3)
                .foregroundStyle(AetherTheme.secondaryText)
            Text("\(project.media.count) LAYERS").font(.system(size: 8, weight: .semibold))
                .foregroundStyle(AetherTheme.subtleText)
            Spacer()
            Text(timecode(player?.currentTime().seconds ?? 0))
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.75))
            Button { startImport(.media) } label: {
                Image(systemName: "plus").foregroundStyle(AetherTheme.accent).frame(width: 26, height: 26)
            }
            .accessibilityLabel("Add layer")
            Button { timelineExpanded.toggle() } label: {
                Image(systemName: timelineExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(AetherTheme.secondaryText)
                    .frame(width: 26, height: 26)
            }
            .accessibilityLabel("Resize timeline")
        }
        .padding(.horizontal, 13).padding(.vertical, 6)
        .background(AetherTheme.surface)
        .overlay(alignment: .top) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private func timecode(_ seconds: Double) -> String {
        let fps = max(project.frameRate, 1)
        let safe = seconds.isFinite ? max(seconds, 0) : 0
        let frames = Int((safe * Double(fps)).rounded(.down))
        let totalSeconds = frames / fps
        return String(format: "%02d:%02d:%02d:%02d", totalSeconds / 3600, (totalSeconds % 3600) / 60, totalSeconds % 60, frames % fps)
    }

    private func importPhotos(_ items: [PhotosPickerItem]) {
        Task { @MainActor in
            var temporaryURLs: [URL] = []
            var failures = 0

            for item in items {
                let contentType = item.supportedContentTypes.first
                if contentType?.conforms(to: .movie) == true || contentType?.conforms(to: .video) == true {
                    do {
                        if let movie = try await item.loadTransferable(type: ImportedPhotoVideo.self) {
                            temporaryURLs.append(movie.url)
                        } else {
                            failures += 1
                        }
                    } catch {
                        failures += 1
                    }
                } else if contentType?.conforms(to: .image) == true {
                    do {
                        guard let data = try await item.loadTransferable(type: Data.self) else {
                            failures += 1
                            continue
                        }
                        let fileExtension = contentType?.preferredFilenameExtension ?? "jpg"
                        let destination = FileManager.default.temporaryDirectory
                            .appendingPathComponent(UUID().uuidString)
                            .appendingPathExtension(fileExtension)
                        try data.write(to: destination, options: .atomic)
                        temporaryURLs.append(destination)
                    } catch {
                        failures += 1
                    }
                } else {
                    failures += 1
                }
            }

            if !temporaryURLs.isEmpty {
                project = store.importMedia(from: temporaryURLs, into: project)
                selectedAssetID = project.media.last?.id
            }
            for url in temporaryURLs {
                try? FileManager.default.removeItem(at: url)
            }
            selectedPhotoItems = []

            if failures > 0 {
                store.lastError = "\(failures) selected item(s) could not be imported from Photos."
            } else if temporaryURLs.isEmpty {
                store.lastError = "No supported photos or videos were imported."
            }
        }
    }

    private func startImport(_ mode: ImportMode) {
        importMode = mode
        showingImporter = true
    }

    private func configurePlayer() {
        removeLoopObserver()
        guard let selectedAsset,
              selectedAsset.kind == .video || selectedAsset.kind == .audio,
              let url = try? repository.mediaURL(for: selectedAsset, projectID: project.id) else {
            player?.pause()
            player = nil
            isPlaying = false
            return
        }
        player?.pause()
        let newPlayer = AVPlayer(url: url)
        player = newPlayer
        let loopBinding = $loopEnabled
        loopObserver = newPlayer.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main) { time in
            guard loopBinding.wrappedValue, let duration = newPlayer.currentItem?.duration.seconds,
                  duration.isFinite, duration > 0, time.seconds >= duration else { return }
            newPlayer.seek(to: .zero)
            newPlayer.play()
        }
        isPlaying = false
    }

    private func removeLoopObserver() {
        if let loopObserver, let player { player.removeTimeObserver(loopObserver) }
        loopObserver = nil
    }

    private func addMarker() {
        let time = player?.currentTime().seconds ?? 0
        if time.isFinite { beatMarkers.append(max(0, time)); beatMarkers.sort() }
    }

    private func jumpToMarker(_ direction: Int) {
        let current = player?.currentTime().seconds ?? 0
        let target = direction < 0 ? beatMarkers.filter { $0 < current - 0.02 }.last : beatMarkers.first { $0 > current + 0.02 }
        if let target { player?.seek(to: CMTime(seconds: target, preferredTimescale: 600)) }
        else if direction < 0 { player?.seek(to: .zero) }
    }

    private func chooseTool(_ tool: EditorTool) {
        selectedTool = tool
        if tool != .media && tool != .audio && tool != .select {
            showNotice("\(tool.title) tool UI is ready for its editing engine, which is not connected yet.")
        }
    }

    private func showNotice(_ message: String) {
        notice = message
        showingNotice = true
    }
}

private struct MoreEditorToolsPanel: View {
    let onSelect: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    private let tools: [(String, String)] = [
        ("Drawing Tools", "pencil.tip.crop.circle"),
        ("3D Workspace", "cube.transparent"),
        ("Vector Drawing", "point.topleft.down.to.point.bottomright.curvepath"),
        ("Presets", "square.grid.2x2"),
        ("Masking", "circle.lefthalf.filled"),
        ("Camera", "camera")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Capsule().fill(Color.white.opacity(0.2)).frame(width: 38, height: 4).frame(maxWidth: .infinity).padding(.top, 10)
            Text("More Tools").font(.system(size: 18, weight: .bold)).padding(.horizontal, 18)
            Text("Additional creative workspaces").font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText).padding(.horizontal, 18)
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                    ForEach(tools, id: \.0) { item in
                        Button { dismiss(); onSelect(item.0) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.1).font(.system(size: 17)).foregroundStyle(AetherTheme.accent)
                                Text(item.0).font(.system(size: 11, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                                Spacer(minLength: 0)
                            }
                            .padding(13).background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 11))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
            }
            Spacer(minLength: 0)
        }
        .background(AetherTheme.surface).preferredColorScheme(.dark)
    }
}
