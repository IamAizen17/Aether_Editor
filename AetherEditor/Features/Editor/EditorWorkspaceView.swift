import AVFoundation
import AVKit
import SwiftUI
import UniformTypeIdentifiers

struct EditorWorkspaceView: View {
    @EnvironmentObject private var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @State private var project: EditorProject
    @State private var showingImporter = false
    @State private var isPlaying = false
    @State private var selectedTool: EditorTool = .select
    @State private var timelineExpanded = false
    @State private var selectedAssetID: UUID?
    @State private var player: AVPlayer?

    private let repository = ProjectRepository()

    private var selectedAsset: MediaAsset? {
        project.media.first { $0.id == selectedAssetID }
    }

    private var selectedMediaURL: URL? {
        guard let selectedAsset else { return nil }
        return try? repository.mediaURL(for: selectedAsset, projectID: project.id)
    }

    init(project: EditorProject) {
        _project = State(initialValue: project)
    }

    var body: some View {
        GeometryReader { geometry in
            let isWide = geometry.size.width >= 760
            VStack(spacing: 0) {
                editorHeader
                if isWide {
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            previewArea
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            transportBar(showTimelineControl: false)
                        }
                        Rectangle().fill(AetherTheme.separator).frame(width: 1)
                        timelineColumn(isWide: true)
                            .frame(width: min(geometry.size.width * 0.38, 430))
                    }
                } else {
                    previewArea
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    transportBar(showTimelineControl: true)
                    timelineColumn(isWide: false)
                        .frame(height: timelineExpanded ? geometry.size.height * 0.58 : 245)
                    EditorToolDock(selection: $selectedTool, onImport: { showingImporter = true })
                }
            }
            .background(AetherTheme.background)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                if selectedAssetID == nil, let firstAsset = project.media.first {
                    selectedAssetID = firstAsset.id
                }
                configurePreview(for: selectedAssetID)
            }
            .onChange(of: selectedAssetID) { newValue in
                configurePreview(for: newValue)
            }
            .onChange(of: project.media) { assets in
                if selectedAssetID == nil, let firstAsset = assets.first {
                    selectedAssetID = firstAsset.id
                }
            }
            .onDisappear {
                player?.pause()
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.movie, .video, .image, .audio],
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    project = store.importMedia(from: urls, into: project)
                    if selectedAssetID == nil, let firstAsset = project.media.first {
                        selectedAssetID = firstAsset.id
                    }
                case .failure(let error):
                    store.lastError = "Import failed: \(error.localizedDescription)"
                }
            }
        }
        .background(AetherTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .statusBarHidden(false)
    }

    private var editorHeader: some View {
        HStack(spacing: 13) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .background(AetherTheme.elevated, in: Circle())
            }
            .accessibilityLabel("Back to projects")
            VStack(alignment: .leading, spacing: 3) {
                Text(project.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text("\(project.width) × \(project.height) · \(project.frameRate) FPS")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(AetherTheme.secondaryText)
            }
            Spacer(minLength: 4)
            Button { } label: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 36, height: 36)
            }
            .disabled(true)
            .accessibilityLabel("Undo unavailable")
            Button { } label: {
                Image(systemName: "arrow.uturn.forward")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 36, height: 36)
            }
            .disabled(true)
            .accessibilityLabel("Redo unavailable")
            Button { showingImporter = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(AetherTheme.background)
                    .frame(width: 38, height: 38)
                    .background(AetherTheme.accent, in: Circle())
            }
            .accessibilityLabel("Import media")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(AetherTheme.background)
    }

    private var previewArea: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 4)
            EditorPreviewCanvas(
                project: project,
                selectedAsset: selectedAsset,
                mediaURL: selectedMediaURL,
                player: player
            )
                .frame(maxWidth: 430, maxHeight: .infinity)
                .padding(.horizontal, 22)
            if let error = store.lastError {
                Text(error)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.red.opacity(0.9))
                    .lineLimit(2)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }
            if selectedTool != .select {
                HStack(spacing: 7) {
                    Image(systemName: selectedTool.symbol).foregroundStyle(AetherTheme.accent)
                    Text(selectedTool.title).font(.caption.weight(.semibold))
                    Text("Workspace").font(.caption).foregroundStyle(AetherTheme.secondaryText)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(AetherTheme.elevated, in: Capsule())
            }
            Spacer(minLength: 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AetherTheme.background)
    }

    private func transportBar(showTimelineControl: Bool) -> some View {
        HStack(spacing: 24) {
            Button { player?.seek(to: .zero) } label: { Image(systemName: "backward.end.fill") }
                .disabled(player == nil)
                .accessibilityLabel("Go to beginning")
            Button {
                if isPlaying {
                    player?.pause()
                } else {
                    player?.play()
                }
                isPlaying.toggle()
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AetherTheme.background)
                    .frame(width: 42, height: 42)
                    .background(AetherTheme.accent, in: Circle())
            }
            .disabled(player == nil)
            .accessibilityLabel(isPlaying ? "Pause preview" : "Play preview")
            Button {
                guard let player else { return }
                let current = player.currentTime().seconds
                let target = current.isFinite ? current + 5 : 5
                player.seek(to: CMTime(seconds: target, preferredTimescale: 600))
            } label: { Image(systemName: "forward.end.fill") }
                .disabled(player == nil)
                .accessibilityLabel("Skip forward five seconds")
            Spacer()
            TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                Text(timecode(for: player?.currentTime().seconds ?? 0))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(AetherTheme.secondaryText)
                    .monospacedDigit()
            }
            if showTimelineControl {
                Button { timelineExpanded.toggle() } label: {
                    Image(systemName: timelineExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 13, weight: .semibold))
                }
                .accessibilityLabel(timelineExpanded ? "Collapse timeline" : "Expand timeline")
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .frame(height: 54)
        .background(AetherTheme.surface)
    }

    private func timecode(for seconds: Double) -> String {
        let frameRate = max(project.frameRate, 1)
        let safeSeconds = seconds.isFinite ? max(seconds, 0) : 0
        let totalFrames = Int((safeSeconds * Double(frameRate)).rounded(.down))
        let frames = totalFrames % frameRate
        let totalSeconds = totalFrames / frameRate
        let hours = totalSeconds / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let remainingSeconds = totalSeconds % 60
        return String(format: "%02d:%02d:%02d:%02d", hours, minutes, remainingSeconds, frames)
    }

    private func configurePreview(for assetID: UUID?) {
        guard
            let assetID,
            let asset = project.media.first(where: { $0.id == assetID }),
            asset.kind == .video || asset.kind == .audio,
            let url = try? repository.mediaURL(for: asset, projectID: project.id)
        else {
            player?.pause()
            player = nil
            isPlaying = false
            return
        }

        player?.pause()
        player = AVPlayer(url: url)
        isPlaying = false
    }

    @ViewBuilder
    private func timelineColumn(isWide: Bool) -> some View {
        VStack(spacing: 0) {
            if isWide {
                HStack {
                    Text("TIMELINE").font(.system(size: 11, weight: .bold)).tracking(1.5)
                    Spacer()
                    Button { showingImporter = true } label: {
                        Label("Media", systemImage: "plus").font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(AetherTheme.accent)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(AetherTheme.surface)
            }
            TimelinePanel(media: project.media, selectedAssetID: $selectedAssetID)
            if isWide {
                EditorToolDock(selection: $selectedTool, onImport: { showingImporter = true })
            }
        }
    }
}
