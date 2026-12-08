import CoreImage
import AVFoundation
import AVKit
import SwiftUI
import UIKit
import os
import PhotosUI
import CoreTransferable
import CoreVideo
import QuartzCore
import UniformTypeIdentifiers

private enum ImportMode { case media, audio }

@MainActor
private struct CompositionPlaybackObserverView: View {
    @ObservedObject var state: CompositionPlaybackState
    let onFrame: (Int) -> Void
    let onStateChange: (Bool) -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onChange(of: state.frame, perform: onFrame)
            .onChange(of: state.isPlaying, perform: onStateChange)
    }
}

private enum ImportedPhotoTemporaryFile {
    static func copy(from source: URL, fallbackExtension: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AetherPhotoImport-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let originalName = source.lastPathComponent
        let fileName = originalName.isEmpty
            ? UUID().uuidString + "." + fallbackExtension
            : originalName
        let destination = directory.appendingPathComponent(fileName)
        try FileManager.default.copyItem(at: source, to: destination)
        return destination
    }
}

private struct ImportedPhotoVideo: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            ImportedPhotoVideo(url: try ImportedPhotoTemporaryFile.copy(from: received.file, fallbackExtension: "mov"))
        }
    }
}

private struct ImportedPhotoImage: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            ImportedPhotoImage(url: try ImportedPhotoTemporaryFile.copy(from: received.file, fallbackExtension: "jpg"))
        }
    }
}

struct EditorWorkspaceView: View {
    private static let previewDisplayLog = OSLog(
        subsystem: Bundle.main.bundleIdentifier ?? "com.aether.editor",
        category: "PreviewPerformance"
    )
    @EnvironmentObject private var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var project: EditorProject
    @State private var timelineHistory = TimelineProjectHistory()
    @State private var lastHistoryProject: EditorProject
    @State private var isApplyingHistory = false
    @State private var activeCompositionID: UUID?
    @State private var player: AVPlayer?
    @State private var videoOutput: AVPlayerItemVideoOutput?
    @State private var playerGeneration = UUID()
    @State private var audioMixPlayer: AVPlayer?
    @State private var audioMixTask: Task<Void, Never>?
    @State private var audioExtractionTask: Task<Void, Never>?
    @State private var audioExtractionGeneration = UUID()
    @State private var audioWaveforms: [UUID: AudioWaveformData] = [:]
    @State private var waveformTasks: [UUID: Task<Void, Never>] = [:]
    @State private var waveformTaskTokens: [UUID: UUID] = [:]
    @State private var audioMixGeneration = UUID()
    @State private var audioMixSignature: String?
    @State private var audioMixPendingSignature: String?
    @State private var shouldResumeAfterAudioInterruption = false
    @State private var loopObserver: Any?
    @StateObject private var frameCache = DecodedFrameCache()
    @StateObject private var previewCache = PreviewFrameCache()
    @StateObject private var exportService = CompositionExportService()
    @StateObject private var renderQueueService = RenderQueueService()
    @State private var frameCompositor = TimelineFrameCompositor()
    @AppStorage("aether.preview.cacheWhenIdle") private var cacheFramesWhenIdle = true
    @AppStorage("aether.preview.diskCacheEnabled") private var diskCacheEnabled = true
    @AppStorage("aether.animation.autoKeyframe") private var autoKeyframeEnabled = false
    @AppStorage("aether.editing.showAllLayersWhenSelected") private var showAllLayersWhenSelected = true
    @State private var layerDockExpanded = false
    @State private var selectedAssetID: UUID?
    @State private var selectedAssetIDs: Set<UUID> = []
    @State private var isSelectionMode = false
    @State private var selectedTool: EditorTool = .select
    @State private var showingImporter = false
    @State private var isImportingMedia = false
    @State private var importProgress: MediaImportProgress?
    @State private var failedImportURLs: [URL] = []
    @State private var pendingImportDuplicates: [MediaImportDuplicate] = []
    @State private var showingDuplicateImportDialog = false
    @State private var temporaryImportDirectories: [URL] = []
    @State private var pendingReplacementAsset: MediaAsset?
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var showingPhotosPicker = false
    @State private var showingFullscreenComposition = false
    @State private var isRenamingLayer = false
    @State private var copiedAsset: MediaAsset?
    @State private var copiedStyleColor: String?

    @State private var layerLocked = false
    @State private var layerHidden = false
    @State private var layerSolo = false
    @State private var showKeyframeTracks = false
    @State private var replaceTargetID: UUID?
    @State private var showingImportSourceDialog = false
    @State private var showingSettings = false
    @State private var showingMore = false
    @State private var showingRename = false
    @State private var showingNotice = false
    @State private var showingShapePicker = false
    @State private var showingElementsPanel = false
    @State private var showingVectorDrawing = false
    @State private var showingEffectsPanel = false
    @State private var showingGraphEditor = false
    @State private var showingTimeRemapEditor = false
    @State private var showingAudioSettings = false
    @State private var showingSpeedSettings = false
    @State private var showingTextSettings = false
    @State private var showingTransformSettings = false
    @State private var showingShapeSettings = false
    @State private var showingAppearanceSettings = false
    @State private var showingPresetSettings = false
    @State private var showingBlendSettings = false
    @State private var mediaInformationAsset: MediaAsset?
    @State private var showingExportSheet = false
    @State private var notice = ""
    @State private var renameValue = ""
    @State private var importMode: ImportMode = .media
    @State private var isPlaying = false
    @State private var playbackClipID: UUID?
    @State private var playbackDriver = CompositionPlaybackDriver()
    @State private var currentTime: Double = 0
    @State private var selectedAssetHasAudio = false
    @State private var loopEnabled = false
    @State private var showGrid = false
    @State private var compositionScale = 1.0
    @State private var timelineExpanded = false
    @State private var previewQuality = "Auto"
    @State private var previousPreviewScrubFrame: Int?
    @State private var previewScrubDirection = "forward-scrub"
    @State private var isScrubbingPreview = false
    @State private var compositionPrefetchTask: Task<Void, Never>?
    @State private var compositionPrefetchGeneration = UUID()
    @State private var pendingCompositionPrefetchFrame: Int?
    @State private var previewFrameStore = CompositionPreviewFrameStore()
    @State private var compositionPreviewPump = CompositionPreviewFramePump()
    @State private var previewProxyTask: Task<Void, Never>?
    @State private var previewProxyTaskID: UUID?
    @State private var previewProxyQueue: [MediaAsset] = []
    @State private var generatingPreviewProxyIDs: Set<UUID> = []
    private let previewProxyService = PreviewProxyService()
    @State private var timelineCacheCoverageStore = TimelineCacheCoverageStore()
    @State private var cacheCoverageRefreshID = UUID()
    @State private var memoryPressureRegistration: UUID?

    private let repository = ProjectRepository()

    init(project: EditorProject) {
        _project = State(initialValue: project)
        _lastHistoryProject = State(initialValue: project)
        _previewQuality = State(initialValue: project.previewSettings.quality)
    }

    private var playbackClockConfiguration: String {
        guard let composition = activeComposition else { return "none" }
        let durationFrames = TimelineEngine.timelineDurationFrames(for: composition)
        return "\(composition.id.uuidString):\(composition.frameRate):\(durationFrames)"
    }

    private var rootComposition: TimelineComposition? {
        project.compositions.first { $0.id == project.rootCompositionID }
    }

    private var activeComposition: TimelineComposition? {
        let id = activeCompositionID ?? project.rootCompositionID
        return project.compositions.first { $0.id == id }
    }

    private var parentCompositionID: UUID? {
        guard let activeID = activeCompositionID, activeID != project.rootCompositionID else { return nil }
        return project.compositions.first(where: { composition in
            composition.layers.contains(where: { $0.precompositionID == activeID })
        })?.id
    }

    private var timelineMedia: [MediaAsset] {
        guard let activeComposition else { return project.media }
        let mediaByID = Dictionary(uniqueKeysWithValues: project.media.map { ($0.id, $0) })
        let visibleLayers = activeComposition.layers
            .sorted { $0.trackIndex > $1.trackIndex }
            .compactMap { layer -> MediaAsset? in
                switch layer.source {
                case .media:
                    guard let mediaID = layer.sourceMediaID else { return nil }
                    return mediaByID[mediaID]
                case .precomposition:
                    return MediaAsset(id: layer.id, originalName: layer.name, relativePath: "", kind: .precomposition, compositionID: layer.precompositionID, importedAt: project.createdAt)
                case .shape:
                    return MediaAsset(id: layer.id, originalName: layer.name, relativePath: "", kind: .shape, shape: layer.shape, importedAt: project.createdAt)
                case .text:
                    return MediaAsset(id: layer.id, originalName: layer.name, relativePath: "", kind: .text, textContent: layer.text, importedAt: project.createdAt)
                case .null:
                    return MediaAsset(id: layer.id, originalName: layer.name, relativePath: "", kind: .null, importedAt: project.createdAt)
                case .adjustment:
                    return MediaAsset(id: layer.id, originalName: layer.name, relativePath: "", kind: .adjustment, importedAt: project.createdAt)
                case .group:
                    return MediaAsset(id: layer.id, originalName: layer.name, relativePath: "", kind: .group, importedAt: project.createdAt)
                case .camera:
                    return MediaAsset(id: layer.id, originalName: layer.name, relativePath: "", kind: .camera, importedAt: project.createdAt)
                }
            }
        return visibleLayers
    }

    private var timelineClips: [TimelineClip] {
        guard let activeComposition else { return project.clips }
        return activeComposition.layers.flatMap { layer in
            if layer.source == .media { return layer.clips }
            return [TimelineClip(id: layer.id, mediaID: layer.id, trackIndex: layer.trackIndex, startFrame: layer.startFrame, durationFrames: layer.durationFrames)]
        }
    }

    private var selectedAsset: MediaAsset? { timelineMedia.first { $0.id == selectedAssetID } }
    private var selectedAssets: [MediaAsset] { timelineMedia.filter { selectedAssetIDs.contains($0.id) } }
    private var playheadSeconds: Double {
        playbackDriver.isPlaying
            ? TimelineTimebase.seconds(for: playbackDriver.frame, frameRate: activeComposition?.frameRate ?? project.frameRate)
            : currentTime
    }

    private var currentFrame: Int {
        playbackDriver.isPlaying
            ? playbackDriver.frame
            : TimelineTimebase.frame(for: currentTime, frameRate: activeComposition?.frameRate ?? project.frameRate)
    }

    private var selectedMotionPathPoints: [EditorMotionPathPoint] {
        guard let composition = activeComposition,
              let layerID = selectedAssetID,
              let layer = composition.layers.first(where: { $0.id == layerID }) else { return [] }
        let points = layer.keyframes
            .filter { $0.property == "position" }
            .sorted { $0.frame < $1.frame }
        guard points.count > 1 else { return [] }
        return points.compactMap { keyframe in
            guard keyframe.values.count >= 2 else { return nil }
            return EditorMotionPathPoint(
                id: keyframe.id,
                frame: keyframe.frame,
                position: CGPoint(
                    x: 0.5 + keyframe.values[0] / Double(max(composition.width, 1)),
                    y: 0.5 + keyframe.values[1] / Double(max(composition.height, 1))
                ),
                incomingHandle: keyframe.spatialInTangent.flatMap { tangent in
                    guard tangent.count >= 2 else { return nil }
                    return CGPoint(
                        x: 0.5 + (keyframe.values[0] + tangent[0]) / Double(max(composition.width, 1)),
                        y: 0.5 + (keyframe.values[1] + tangent[1]) / Double(max(composition.height, 1))
                    )
                },
                outgoingHandle: keyframe.spatialOutTangent.flatMap { tangent in
                    guard tangent.count >= 2 else { return nil }
                    return CGPoint(
                        x: 0.5 + (keyframe.values[0] + tangent[0]) / Double(max(composition.width, 1)),
                        y: 0.5 + (keyframe.values[1] + tangent[1]) / Double(max(composition.height, 1))
                    )
                }
            )
        }
    }

    private var selectedMotionPathCurve: [CGPoint] {
        guard let composition = activeComposition,
              let layerID = selectedAssetID,
              let layer = composition.layers.first(where: { $0.id == layerID }) else { return [] }
        let points = layer.keyframes.filter { $0.property == "position" }.sorted { $0.frame < $1.frame }
        guard points.count > 1 else { return [] }
        var curve: [CGPoint] = []
        for pair in zip(points, points.dropFirst()) {
            let span = max(pair.1.frame - pair.0.frame, 1)
            for sample in 0...64 {
                let frame = Double(pair.0.frame) + Double(span) * Double(sample) / 64
                let position = TimelineGraphEngine.evaluate(
                    keyframes: layer.keyframes,
                    property: "position",
                    at: frame,
                    fallback: pair.0.values
                )
                guard position.count >= 2 else { continue }
                curve.append(CGPoint(
                    x: 0.5 + position[0] / Double(max(composition.width, 1)),
                    y: 0.5 + position[1] / Double(max(composition.height, 1))
                ))
            }
        }
        return curve
    }

    private var selectedMotionPathCurrentPosition: CGPoint? {
        guard let composition = activeComposition,
              let layerID = selectedAssetID,
              let layer = composition.layers.first(where: { $0.id == layerID }),
              selectedMotionPathPoints.count > 1 else { return nil }
        let localFrame = max(currentFrame - layer.startFrame, 0)
        let position = TimelineGraphEngine.evaluate(
            keyframes: layer.keyframes,
            property: "position",
            at: localFrame,
            fallback: [layer.transform.positionX, layer.transform.positionY]
        )
        guard position.count >= 2 else { return nil }
        return CGPoint(
            x: 0.5 + position[0] / Double(max(composition.width, 1)),
            y: 0.5 + position[1] / Double(max(composition.height, 1))
        )
    }

    private func updateSelectedMotionPathHandle(
        _ id: UUID,
        kind: EditorMotionPathHandle,
        position: CGPoint
    ) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerID = selectedAssetID,
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == layerID }),
              let keyframeIndex = project.compositions[compositionIndex].layers[layerIndex].keyframes.firstIndex(where: {
                  $0.id == id && $0.property == "position"
              }) else { return }
        let composition = project.compositions[compositionIndex]
        var layer = composition.layers[layerIndex]
        var keyframe = layer.keyframes[keyframeIndex]
        guard keyframe.values.count >= 2 else { return }
        let tangent = [
            (position.x - (0.5 + keyframe.values[0] / Double(max(composition.width, 1)))) * Double(composition.width),
            (position.y - (0.5 + keyframe.values[1] / Double(max(composition.height, 1)))) * Double(composition.height)
        ]
        let previousMode = keyframe.spatialBezierMode ?? .independent
        if kind == .incoming {
            keyframe.spatialInTangent = tangent
        } else {
            keyframe.spatialOutTangent = tangent
        }
        if previousMode == .continuous {
            let opposite = kind == .incoming ? keyframe.spatialOutTangent : keyframe.spatialInTangent
            let oppositeLength = sqrt((opposite ?? []).reduce(0) { $0 + $1 * $1 })
            let editedLength = sqrt(tangent.reduce(0) { $0 + $1 * $1 })
            let linkedLength = oppositeLength > 0 ? oppositeLength : editedLength
            if editedLength > 0 {
                let linked = tangent.map { -$0 / editedLength * linkedLength }
                if kind == .incoming {
                    keyframe.spatialOutTangent = linked
                } else {
                    keyframe.spatialInTangent = linked
                }
            }
            keyframe.spatialBezierMode = .continuous
        } else {
            keyframe.spatialBezierMode = .independent
        }
        layer.keyframes[keyframeIndex] = keyframe
        project.compositions[compositionIndex].layers[layerIndex] = layer
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func updateSelectedMotionPathPoint(_ id: UUID, position: CGPoint) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerID = selectedAssetID,
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == layerID }),
              let keyframeIndex = project.compositions[compositionIndex].layers[layerIndex].keyframes.firstIndex(where: {
                  $0.id == id && $0.property == "position"
              }) else { return }
        let composition = project.compositions[compositionIndex]
        var layer = composition.layers[layerIndex]
        var keyframe = layer.keyframes[keyframeIndex]
        if keyframe.values.count < 2 {
            keyframe.values.append(contentsOf: repeatElement(0, count: 2 - keyframe.values.count))
        }
        keyframe.values[0] = (position.x - 0.5) * Double(composition.width)
        keyframe.values[1] = (position.y - 0.5) * Double(composition.height)
        layer.keyframes[keyframeIndex] = keyframe
        project.compositions[compositionIndex].layers[layerIndex] = layer
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }


    private var soloLayerID: UUID? { layerSolo ? selectedAssetID : nil }
    private var hiddenLayerID: UUID? { layerHidden ? selectedAssetID : nil }
    private var hasMarkerAtPlayhead: Bool { project.markers.contains { $0.frame == currentFrame } }
    private var timelineDuration: Double {
        let minimumFrames = activeComposition?.id == project.rootCompositionID
            ? TimelineTimebase.frame(for: project.duration, frameRate: activeComposition?.frameRate ?? project.frameRate)
            : 1
        let frames = activeComposition.map {
            TimelineEngine.timelineDurationFrames(for: $0, minimumFrames: minimumFrames)
        } ?? max(project.clips.map(\.endFrame).max() ?? 0, 1)
        return TimelineTimebase.seconds(for: frames, frameRate: activeComposition?.frameRate ?? project.frameRate)
    }

    private var selectedTimelineClips: [TimelineClip] {
        guard let selectedAssetID else { return [] }
        if let activeComposition,
           let layer = activeComposition.layers.first(where: { $0.id == selectedAssetID }) {
            return layer.clips
        }
        return project.clips.filter { $0.mediaID == selectedAssetID }
    }

    private var selectedURL: URL? {
        guard let selectedAsset else { return nil }
        switch selectedAsset.kind {
        case .video, .image, .audio:
            guard let source = project.media.first(where: { $0.id == selectedAsset.id }) else { return nil }
            return try? repository.mediaURL(for: source, projectID: project.id)
        default:
            return nil
        }
    }

    private var workspaceBase: some View {
        GeometryReader { geometry in
            workspaceLayout(geometry: geometry)
        }
        .background(AetherTheme.background.ignoresSafeArea())
        .modifier(EditorProjectChangeObserver(project: project, action: handleProjectHistoryChange))
        .task(id: activeCompositionPreviewRequestKey) {
            scheduleActiveCompositionPreviewFrameLoad()
        }
    }

    private var workspaceSheetGroupOne: some View {
        workspaceBase
        .fullScreenCover(isPresented: $showingFullscreenComposition) {
            fullscreenCompositionPreview
        }
        .sheet(isPresented: $showingSettings, onDismiss: { store.save(project) }) {
            projectSettingsSheet
        }
        .sheet(isPresented: $showingShapePicker) {
            ShapePickerPanel(onSelect: addShapeLayer)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingElementsPanel) {
            elementsSheet
        }
        .sheet(isPresented: $showingVectorDrawing) {
            vectorDrawingSheet
        }
        .sheet(isPresented: $showingEffectsPanel) {
            effectsSheet
        }
        .sheet(isPresented: $showingTimeRemapEditor) {
            if let layer = activeComposition?.layers.first(where: { $0.id == selectedAssetID }) {
                let orderedClips = layer.clips.sorted { $0.startFrame < $1.startFrame }
                let firstClip = orderedClips.first
                let lastClip = orderedClips.last
                let sourceDuration = orderedClips.compactMap(\.sourceDurationFrames).max() ?? layer.durationFrames
                let startOffset = max(layer.startFrame - (firstClip?.startFrame ?? layer.startFrame), 0)
                let endOffset = lastClip.map { clip in
                    let finalFrame = min(max(layer.endFrame - 1, clip.startFrame), clip.endFrame - 1)
                    return max(finalFrame - clip.startFrame, 0)
                } ?? max(layer.durationFrames - 1, 0)
                TimelineTimeRemapPanel(
                    durationFrames: max(layer.endFrame - layer.startFrame, layer.durationFrames),
                    frameRate: activeComposition?.frameRate ?? project.frameRate,
                    onSeekFrame: { localFrame in
                        let fps = activeComposition?.frameRate ?? project.frameRate
                        seekTimeline(to: TimelineTimebase.seconds(for: layer.startFrame + localFrame, frameRate: fps))
                    },
                    currentOutputFrame: max(currentFrame - layer.startFrame, 0),
                    currentSourceFrame: TimelineFrameScheduler.sourceFrame(for: layer, at: currentFrame) ?? 0,
                    sourceDurationFrames: sourceDuration,
                    defaultStartSourceFrame: firstClip?.sourceFrame(atDestinationOffset: startOffset) ?? 0,
                    defaultEndSourceFrame: lastClip?.sourceFrame(atDestinationOffset: endOffset) ?? max(sourceDuration - 1, 0),
                    keyframes: layer.timeRemapKeyframes,
                    interpolation: layer.timeRemapInterpolation,
                    onApply: updateSelectedTimeRemap
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    private var workspaceSheetGroupTwo: some View {
        workspaceSheetGroupOne
        .sheet(isPresented: $showingAudioSettings) {
            AudioLayerSettingsPanel(
            settings: activeComposition?.layers.first(where: { $0.id == selectedAssetID })?.audioSettings ?? TimelineAudioSettings(),
            frameRate: activeComposition?.frameRate ?? project.frameRate,
            currentFrame: max(currentFrame - (activeComposition?.layers.first(where: { $0.id == selectedAssetID })?.startFrame ?? 0), 0),
            onSeekFrame: { localFrame in
                let layerStart = activeComposition?.layers.first(where: { $0.id == selectedAssetID })?.startFrame ?? 0
                let fps = activeComposition?.frameRate ?? project.frameRate
                seekTimeline(to: TimelineTimebase.seconds(for: layerStart + localFrame, frameRate: fps))
            },
            onChange: updateSelectedLayerAudioSettings
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $mediaInformationAsset) { asset in
            MediaInformationPanel(
            asset: asset,
            url: project.media.first(where: { $0.id == asset.id })
            .flatMap { try? repository.mediaURL(for: $0, projectID: project.id) }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingPresetSettings) {
            if let layer = activeComposition?.layers.first(where: { $0.id == selectedAssetID }) {
                LayerPresetPanel(layer: layer, onApply: applyLayerPreset)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        }

    private var workspaceSheetGroupThree: some View {
        workspaceSheetGroupTwo
        .sheet(isPresented: $showingSpeedSettings) {
            if let clip = selectedTimelineClips.first(where: { currentFrame >= $0.startFrame && currentFrame < $0.endFrame })
            ?? selectedTimelineClips.first {
                TimelineClipSpeedPanel(initialRate: clip.playbackRate, onChange: updateSelectedClipSpeed)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showingExportSheet) {
            if let composition = activeComposition {
                CompositionExportPanel(
                project: project,
                composition: composition,
                repository: repository,
                service: exportService,
                queueService: renderQueueService
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showingMore) {
            moreToolsSheet
        }
    }
    private var importStatusOverlay: some View {
        Group {
            if isImportingMedia {
                HStack(spacing: 10) {
                    ProgressView().tint(AetherTheme.accent)
                    Text(importProgress?.message ?? "Importing media…")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(AetherTheme.primaryText)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 14)
                .padding(.top, 8)
            } else if !failedImportURLs.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(failedImportURLs, id: \.absoluteString) { url in
                        Button("Retry \(url.lastPathComponent)") { importMediaURLs([url]) }
                        .font(.system(size: 11, weight: .semibold))
                    }
                }
                .padding(10)
                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                .padding(.top, 8)
            }
        }
    }

    var body: some View {
        workspaceSheetGroupThree
        .overlay(alignment: .top) { importStatusOverlay }
        .confirmationDialog("Duplicate media detected", isPresented: $showingDuplicateImportDialog, titleVisibility: .visible) {
            Button("Reuse existing asset") { resolveNextDuplicate(.reuse) }
            Button("Import as new copy") { resolveNextDuplicate(.importAsNew) }
            Button("Cancel", role: .cancel) {
                pendingImportDuplicates.removeAll()
                pendingReplacementAsset = nil
                replaceTargetID = nil
                if failedImportURLs.isEmpty { cleanupTemporaryImports() }
            }
        } message: {
            if let duplicate = pendingImportDuplicates.first {
                Text("\(duplicate.sourceURL.lastPathComponent) matches existing asset \(duplicate.existingAsset.originalName).")
            }
        }
        .toolbar(.hidden, for: .navigationBar)

        .alert(Text(isRenamingLayer ? "Rename Layer" : "Rename Project"), isPresented: $showingRename) {
            TextField(isRenamingLayer ? "Layer name" : "Project name", text: $renameValue)
            Button("Cancel", role: .cancel) { isRenamingLayer = false }
            Button("Save", action: saveRename)
        } message: {
            Text(isRenamingLayer ? "Choose a name for this layer." : "Choose a name for this composition.")
        }
        .alert("Aether Editor", isPresented: $showingNotice) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(notice)
        }
    }


    private func workspaceLayout(geometry: GeometryProxy) -> some View {
        let wide = geometry.size.width >= 760
        return ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                header.transition(.move(edge: .top).combined(with: .opacity))
                if wide {
                    wideWorkspace(geometry: geometry)
                } else {
                    compactWorkspace(geometry: geometry)
                }
            }
            .padding(.bottom, 8)

            if !isPropertyPanelPresented {
                bottomDock
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(5)
            }

            if isPropertyPanelPresented {
                propertyPanelOverlay
                    .frame(maxWidth: .infinity)
                    .frame(height: min(max(geometry.size.height * 0.44, 320), 470))
                    .background(AetherTheme.background)
                    .ignoresSafeArea(edges: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(20)
            }
        }
        .background(AetherTheme.background)
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: selectedAssetIDs)
        .animation(.spring(response: 0.4, dampingFraction: 0.86), value: timelineExpanded)
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: isPropertyPanelPresented)
        .onAppear {
            prepareWorkspace()
            refreshTimelineCacheCoverage()
            if project.previewSettings.useVideoProxies { generateMissingPreviewProxies(for: project.media) }
        }
        .onChange(of: selectedAssetID, perform: handleSelectionChange)
        .onChange(of: layerSolo) { _ in
            refreshCompositionPreview(idle: false)
            refreshAudioMix()
        }
        .onChange(of: layerHidden) { _ in
            refreshCompositionPreview(idle: false)
            refreshAudioMix()
        }
        .onChange(of: project.previewSettings.quality) { previewQuality = $0 }
        .onChange(of: exportService.isExporting) { isExporting in
            if !isExporting { schedulePrecompositionPrefetch() }
        }
        .onChange(of: project.previewSettings.useVideoProxies) { enabled in
            Task {
                for asset in project.media where asset.kind == .video {
                    await previewCache.invalidateMediaFrames(projectID: project.id, mediaID: asset.id)
                }
            }
            if enabled { generateMissingPreviewProxies(for: project.media) }
            else {
                previewProxyTask?.cancel()
                previewProxyQueue.removeAll()
            }
            refreshCompositionPreview(idle: false)
        }
         .overlay(alignment: .topLeading) {
             CompositionPlaybackObserverView(
                 state: playbackDriver.state,
                 onFrame: handlePlaybackFrameChange,
                 onStateChange: handlePlaybackStateChange
             )
         }
        .onChange(of: loopEnabled) { playbackDriver.setLoopEnabled($0) }
        .onChange(of: project.media) { media in
            handleMediaChange(media)
            refreshAudioMix()
        }
        .onChange(of: project.compositions) { _ in
            refreshAudioMix()
            refreshTimelineCacheCoverage()
        }
        .onChange(of: playbackClockConfiguration) { _ in configurePlaybackClock() }
        .onChange(of: activeCompositionID) { _ in
            configurePlaybackClock()
            refreshAudioMix()
        }
        .onChange(of: selectedPhotoItems, perform: handleSelectedPhotoItems)
        .onDisappear(perform: closeWorkspace)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            MemoryPressureMonitor.shared.handleUIKitMemoryWarning()
        }
        .onAppear { loadAudioWaveforms() }
        .onChange(of: project.media.map(\.id)) { _ in loadAudioWaveforms() }
        .onChange(of: activeCompositionID) { _ in loadAudioWaveforms() }
        .onChange(of: scenePhase, perform: handleScenePhase)
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification), perform: handleAudioSessionInterruption)
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification), perform: handleAudioRouteChange)
        .onChange(of: cacheFramesWhenIdle, perform: handleCacheSettingChange)
        .onChange(of: diskCacheEnabled, perform: handleDiskCacheSettingChange)
        .photosPicker(isPresented: $showingPhotosPicker, selection: $selectedPhotoItems, maxSelectionCount: 20, matching: .any(of: [.images, .videos]))
        .confirmationDialog("Import Media From", isPresented: $showingImportSourceDialog, titleVisibility: .visible) {
            Button("Photos") { showingPhotosPicker = true }
            Button("Files") { startImport(.media) }
            Button("Cancel", role: .cancel) { replaceTargetID = nil }
        }
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: importMode == .audio ? [.audio] : [.movie, .video, .image, .audio],
            allowsMultipleSelection: replaceTargetID == nil,
            onCompletion: handleImportResult
        )
    }

    private func wideWorkspace(geometry: GeometryProxy) -> some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                preview.frame(maxWidth: .infinity, maxHeight: .infinity)
                transport
            }
            Rectangle().fill(AetherTheme.separator).frame(width: 1)
            VStack(spacing: 0) {
                timelineHeader
                timelinePanel
            }
            .frame(width: min(geometry.size.width * 0.4, 460))
        }
    }

    private func compactWorkspace(geometry: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            preview.frame(maxWidth: .infinity, maxHeight: .infinity)
            transport
            timelineHeader
                .simultaneousGesture(
                    DragGesture(minimumDistance: 18)
                        .onEnded { value in
                            if value.translation.height < -35 {
                                withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) { timelineExpanded = true }
                            } else if value.translation.height > 35 {
                                withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) { timelineExpanded = false }
                            }
                        }
                )
            timelinePanel
                .frame(height: timelineExpanded ? min(geometry.size.height * 0.62, 360) : 184)
        }
    }

    private func prepareWorkspace() {
        activateAudioSession()
        activeCompositionID = project.rootCompositionID
        previewCache.configure(projectID: project.id, diskCacheEnabled: diskCacheEnabled)
        registerMemoryPressureResources()
        ensureTimelineClips()
        configurePlayer()
        refreshAudioMix()
        inspectMediaDurations(project.media)
        schedulePrecompositionPrefetch(idle: false)
    }

    private func registerMemoryPressureResources() {
        guard memoryPressureRegistration == nil else { return }

        let monitor = MemoryPressureMonitor.shared
        let previewFrames = previewCache
        let decodedFrames = frameCache
        let compositor = frameCompositor
        let previewPump = compositionPreviewPump

        memoryPressureRegistration = monitor.register(MemoryPressureParticipant(
            applyBudgets: { budgets in
                previewFrames.updateMemoryBudget(bytes: budgets.previewFrameBytes)
                decodedFrames.updateMemoryBudget(bytes: budgets.decodedFrameBytes)
                compositor.updateMemoryBudget(metalPoolBytes: budgets.metalTextureBytes)
            },
            handleWarning: {
                previewFrames.cancelPrefetch()
                previewFrames.trimMemory(to: monitor.currentBudgets.previewFrameBytes)
                decodedFrames.trimMemory(to: monitor.currentBudgets.decodedFrameBytes)
                compositor.reduceForMemoryPressure(metalPoolBytes: monitor.currentBudgets.metalTextureBytes)
            },
            handleCritical: {
                previewPump.cancelAll()
                compositor.cancelActiveRender()
                previewFrames.cancelPrefetch()
                previewFrames.clearMemory()
                decodedFrames.removeAll()
                compositor.releaseResources()
            },
            prepareForExport: {
                previewPump.cancelAll()
                compositor.cancelActiveRender()
                previewFrames.cancelPrefetch()
                previewFrames.updateMemoryBudget(bytes: 4 * 1_024 * 1_024)
                previewFrames.trimMemory(to: 4 * 1_024 * 1_024)
                decodedFrames.updateMemoryBudget(bytes: 4 * 1_024 * 1_024)
                decodedFrames.trimMemory(to: 4 * 1_024 * 1_024)
                compositor.updateMemoryBudget(metalPoolBytes: 4 * 1_024 * 1_024)
            },
            restoreAfterExport: {
                previewFrames.updateMemoryBudget(bytes: monitor.currentBudgets.previewFrameBytes)
                decodedFrames.updateMemoryBudget(bytes: monitor.currentBudgets.decodedFrameBytes)
                compositor.updateMemoryBudget(metalPoolBytes: monitor.currentBudgets.metalTextureBytes)
            },
            purgePreviewCaches: {
                previewPump.cancelAll()
                compositor.cancelActiveRender()
                previewFrames.cancelPrefetch()
                previewFrames.clearMemory()
                decodedFrames.removeAll()
                compositor.releaseResources()
            },
            purgeAllCaches: {
                previewPump.cancelAll()
                compositor.cancelActiveRender()
                previewFrames.cancelPrefetch()
                previewFrames.clearMemory()
                decodedFrames.removeAll()
                compositor.releaseResources()
                await previewFrames.clearAll()
            },
            cacheUsage: {
                MemoryCacheUsage(
                    previewFrameBytes: previewFrames.memoryCostBytes,
                    decodedFrameBytes: decodedFrames.memoryCostBytes,
                    metalTextureBytes: compositor.pooledMetalTextureBytes
                )
            }
        ))
    }

    private func handleSelectionChange(_ selectedID: UUID?) {
        configurePlayer()
        layerHidden = false
        layerSolo = false
        layerLocked = false
        showKeyframeTracks = false
        layerDockExpanded = false
    }

    private func handleMediaChange(_ media: [MediaAsset]) {
        ensureTimelineClips()
        let availableIDs = Set(timelineMedia.map(\.id))
        selectedAssetIDs = Set(selectedAssetIDs.filter { availableIDs.contains($0) })
        if let selectedAssetID = selectedAssetID, !availableIDs.contains(selectedAssetID) {
            self.selectedAssetID = selectedAssetIDs.first
        }
        inspectMediaDurations(media)
    }

    private func handleSelectedPhotoItems(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        importPhotos(items)
    }

    private func closeWorkspace() {
        MemoryPressureMonitor.shared.unregister(memoryPressureRegistration)
        memoryPressureRegistration = nil
        Task { await store.flushPendingSaves(project) }
        playbackDriver.stop()
        audioMixTask?.cancel()
        audioMixTask = nil
        audioExtractionTask?.cancel()
        audioExtractionTask = nil
        audioExtractionGeneration = UUID()
        for task in waveformTasks.values { task.cancel() }
        waveformTasks.removeAll()
        waveformTaskTokens.removeAll()
        audioWaveforms.removeAll()
        audioMixGeneration = UUID()
        audioMixSignature = nil
        audioMixPendingSignature = nil
        audioMixPlayer?.pause()
        audioMixPlayer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        videoOutput = nil
        playerGeneration = UUID()
        compositionPreviewPump.cancelAll()
        previewProxyTask?.cancel()
        previewProxyTask = nil
        previewProxyTaskID = nil
        previewProxyQueue.removeAll()
        generatingPreviewProxyIDs.removeAll()
        frameCompositor.releaseResources()
        player?.pause()
        removeLoopObserver()
        cancelCompositionPrefetch()
        frameCache.removeAll()
        previewCache.close(projectID: project.id)
    }

    private func activateAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            notice = "Audio session could not be activated: \(error.localizedDescription)"
            showingNotice = true
        }
    }

    private func handleAudioSessionInterruption(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let rawType = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
        switch type {
        case .began:
            shouldResumeAfterAudioInterruption = playbackDriver.isPlaying
            playbackDriver.pause()
        case .ended:
            let rawOptions = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
            if shouldResumeAfterAudioInterruption && options.contains(.shouldResume) {
                activateAudioSession()
                playbackDriver.play()
            }
            shouldResumeAfterAudioInterruption = false
        @unknown default:
            shouldResumeAfterAudioInterruption = false
        }
    }

    private func handleAudioRouteChange(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let rawReason = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: rawReason) else { return }
        if reason == .oldDeviceUnavailable && playbackDriver.isPlaying {
            playbackDriver.pause()
        }
    }

    private func handleScenePhase(_ phase: ScenePhase) {
        if phase == .background {
            Task { await store.flushPendingSaves(project) }
            playbackDriver.pause()
            compositionPreviewPump.cancelAll()
            frameCompositor.cancelActiveRender()
            audioMixPlayer?.pause()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            frameCompositor.releaseResources()
            compositionPrefetchTask?.cancel()
            compositionPrefetchTask = nil
            pendingCompositionPrefetchFrame = nil
            frameCache.removeAll()
            previewCache.clearMemory()
            for task in waveformTasks.values { task.cancel() }
            waveformTasks.removeAll()
            waveformTaskTokens.removeAll()
        } else if phase == .active {
            activateAudioSession()
            loadAudioWaveforms()
            schedulePrecompositionPrefetch()
        }
    }

    private func handleCacheSettingChange(_ enabled: Bool) {
        cancelCompositionPrefetch()
        if !enabled {
            previewCache.cancelPrefetch()
            scheduleActiveCompositionPreviewFrameLoad()
            return
        }
        schedulePrecompositionPrefetch(idle: true)
    }

    private func handleDiskCacheSettingChange(_ enabled: Bool) {
        previewCache.setDiskCacheEnabled(enabled)
        refreshTimelineCacheCoverage()
        if enabled && !playbackDriver.isPlaying {
            schedulePrecompositionPrefetch(idle: true)
        }
    }

    private func handleImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let targetID = replaceTargetID,
               let url = urls.first,
               let oldAsset = project.media.first(where: { $0.id == targetID }) {
                importMediaURLs([url], replacing: oldAsset)
            } else {
                importMediaURLs(urls)
            }
        case .failure(let error):
            replaceTargetID = nil
            store.lastError = "Import failed: \(error.localizedDescription)"
        }
    }

    private func importMediaURLs(_ urls: [URL], decisions: [URL: MediaImportDuplicateChoice] = [:], replacing oldAsset: MediaAsset? = nil, temporaryDirectories: [URL] = []) {
        guard !urls.isEmpty else { return }
        isImportingMedia = true
        failedImportURLs.removeAll(where: { urls.contains($0) })
        temporaryImportDirectories.append(contentsOf: temporaryDirectories)
        let replacementTarget = oldAsset ?? pendingReplacementAsset
        if let replacementTarget { pendingReplacementAsset = replacementTarget }
        Task { @MainActor in
            let previousIDs = Set(project.media.map(\.id))
            let result = await store.importMedia(from: urls, into: project, duplicateDecisions: decisions) { progress in
                importProgress = progress
            }
            project = result.project
            attachNewMediaToActiveComposition(previousMediaIDs: previousIDs)
            if project.previewSettings.useVideoProxies { generateMissingPreviewProxies(for: result.importedAssets + result.reusedAssets) }
            if let replacementTarget, let replacement = result.importedAssets.first ?? result.reusedAssets.first {
                if replacement.id != replacementTarget.id {
                    if copiedAsset?.relativePath == replacementTarget.relativePath { copiedAsset = nil }
                    project = store.removeMedia(replacementTarget, from: project)
                }
                selectedAssetID = replacement.id
                pendingReplacementAsset = nil
                replaceTargetID = nil
            } else if selectedAssetID == nil {
                selectedAssetID = result.importedAssets.first?.id ?? result.reusedAssets.first?.id
            }
            failedImportURLs = Array(result.failures.keys)
            if !result.failures.isEmpty {
                store.lastError = result.failures.map { "\($0.key.lastPathComponent): \($0.value)" }.sorted().joined(separator: "\n")
            }
            if !result.duplicates.isEmpty {
                pendingImportDuplicates.append(contentsOf: result.duplicates)
                showingDuplicateImportDialog = true
            }
            isImportingMedia = false
            importProgress = nil
            if pendingImportDuplicates.isEmpty && failedImportURLs.isEmpty { cleanupTemporaryImports() }
            refreshCompositionPreview(idle: false)
        }
    }


    private func generateMissingPreviewProxies(for assets: [MediaAsset]) {
        guard project.previewSettings.useVideoProxies else { return }
        let known = Set(previewProxyQueue.map(\.id)).union(generatingPreviewProxyIDs)
        previewProxyQueue.append(contentsOf: assets.filter { $0.kind == .video && $0.previewProxyPath == nil && !known.contains($0.id) })
        guard previewProxyTask == nil, !previewProxyQueue.isEmpty else { return }
        let projectID = project.id
        let taskID = UUID()
        previewProxyTaskID = taskID
        previewProxyTask = Task { @MainActor in
            defer {
                if previewProxyTaskID == taskID {
                    previewProxyTask = nil
                    previewProxyTaskID = nil
                    generatingPreviewProxyIDs.removeAll()
                    if project.previewSettings.useVideoProxies && !previewProxyQueue.isEmpty {
                        generateMissingPreviewProxies(for: previewProxyQueue)
                    }
                }
            }
            while !Task.isCancelled && !previewProxyQueue.isEmpty {
                let asset = previewProxyQueue.removeFirst()
                guard project.previewSettings.useVideoProxies, project.id == projectID,
                      project.media.contains(where: { $0.id == asset.id && $0.previewProxyPath == nil }) else { continue }
                generatingPreviewProxyIDs.insert(asset.id)
                do {
                    if let path = try await previewProxyService.makeProxy(for: asset, projectID: projectID, repository: repository),
                       !Task.isCancelled, let index = project.media.firstIndex(where: { $0.id == asset.id }) {
                        project.media[index].previewProxyPath = path
                        await previewCache.invalidateMediaFrames(projectID: projectID, mediaID: asset.id)
                        store.save(project)
                        refreshCompositionPreview(idle: false)
                    }
                } catch {
                    // Proxy creation is optional; original media remains the preview fallback.
                }
                generatingPreviewProxyIDs.remove(asset.id)
            }
        }
    }

    private func resolveNextDuplicate(_ choice: MediaImportDuplicateChoice) {
        guard !pendingImportDuplicates.isEmpty else { return }
        let duplicate = pendingImportDuplicates.removeFirst()
        importMediaURLs([duplicate.sourceURL], decisions: [duplicate.sourceURL: choice], replacing: pendingReplacementAsset)
        if !pendingImportDuplicates.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                showingDuplicateImportDialog = true
            }
        }
    }

    private func cleanupTemporaryImports() {
        for directory in temporaryImportDirectories {
            try? FileManager.default.removeItem(at: directory)
        }
        temporaryImportDirectories.removeAll()
    }

    private var fullscreenCompositionPreview: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Button { showingFullscreenComposition = false } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(.white.opacity(0.10), in: Circle())
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(project.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                        Text("COMPOSITION PREVIEW").font(.system(size: 8, weight: .bold, design: .monospaced)).tracking(1.2).foregroundStyle(.white.opacity(0.48))
                    }
                    Spacer()
                    Menu {
                        ForEach(["Auto", "Full", "Half", "Quarter", "Eighth", "1/16"], id: \.self) { quality in
                            Button(quality) {
                                previewQuality = quality
                                project.previewSettings.quality = quality
                                store.save(project)
                            }
                        }
                    } label: {
                        Text(previewQuality.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(AetherTheme.accent)
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(AetherTheme.accent.opacity(0.12), in: Capsule())
                    }
                }
                .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 10)

                Spacer(minLength: 8)
                EditorPreviewCanvas(
                    project: project,
                    selectedAsset: layerHidden ? nil : selectedAsset,
                    mediaURL: selectedURL,
                    player: player,
                    previewFrameStore: previewFrameStore,
                    compositionPreviewIdentityKey: activeCompositionPreviewIdentityKey,
                    frameRate: activeComposition?.frameRate ?? project.frameRate,
                    jitterScenario: activeCompositionPreviewJitterScenario,
                    cachedFrame: frameCache.pixelBuffer(for: frameCache.latestFrameIndex ?? currentFrame),
                    textStyle: activeComposition?.layers.first(where: { $0.id == selectedAssetID })?.textStyle,
                    isIsolatedLayerMode: layerSolo && selectedAssetID != nil,
                    isolatedLayerName: selectedAsset?.originalName,
                    isCompositionRendering: activeComposition?.layers.isEmpty == false,
                    fitScale: timelineExpanded ? 1 : 0.86,
                    scale: $compositionScale,
                    isScaleLocked: project.previewSettings.lockCompositionScale,
                    showGrid: showGrid,
                    motionPathPoints: selectedMotionPathPoints,
                    motionPathCurve: selectedMotionPathCurve,
                    motionPathCurrentPosition: selectedMotionPathCurrentPosition,
                    onMoveMotionPathPoint: updateSelectedMotionPathPoint,
                    onMoveMotionPathHandle: updateSelectedMotionPathHandle
                )
                .padding(.horizontal, 18)
                .frame(maxHeight: .infinity)
                Spacer(minLength: 12)

                VStack(spacing: 18) {
                    HStack(spacing: 28) {
                        Button { seekTimeline(to: max(playheadSeconds - 1, 0)) } label: {
                            Image(systemName: "gobackward.10").font(.system(size: 20, weight: .medium)).foregroundStyle(.white.opacity(0.82))
                        }
                        Button {
                            togglePlayback()
                        } label: {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 21, weight: .bold))
                                .foregroundStyle(.black)
                                .frame(width: 62, height: 62)
                                .background(AetherTheme.accent, in: Circle())
                                .shadow(color: AetherTheme.accent.opacity(0.28), radius: 18, y: 5)
                        }
                        .disabled(activeComposition == nil)
                        Button { seekTimeline(to: min(currentTime + 1, timelineDuration)) } label: {
                            Image(systemName: "goforward.10").font(.system(size: 20, weight: .medium)).foregroundStyle(.white.opacity(0.82))
                        }
                    }
                    VStack(spacing: 8) {
                        PlaybackScrubber(
                            currentTime: $currentTime,
                            playbackState: playbackDriver.state,
                            frameRate: activeComposition?.frameRate ?? project.frameRate,
                            duration: timelineDuration,
                            onEditingChanged: { editing in
                                if !editing { seekTimeline(to: currentTime) }
                            }
                        )
                        .tint(AetherTheme.accent)
                        HStack {
                            PlaybackTimecodeView(currentTime: currentTime, playbackState: playbackDriver.state, frameRate: activeComposition?.frameRate ?? project.frameRate)
                            Spacer()
                            Text(timecode(timelineDuration))
                        }
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.52))
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 28)
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled()
        .gesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    if value.translation.height > 90 {
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                            showingFullscreenComposition = false
                        }
                    }
                }
        )
    }

    private var projectSettingsSheet: some View {
        ProjectSettingsPanel(project: $project)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }

    private var elementsSheet: some View {
        ElementsPanel(currentProjectID: project.id, onAdd: { source, name in
            guard let id = TimelineGraphEngine.addElement(to: &project, source: source, name: name, compositionID: activeCompositionID) else { return }
            store.save(project)
            selectedAssetID = id
            selectedAssetIDs = [id]
            isSelectionMode = false
            refreshCompositionPreview(idle: false)
        }, onImportProject: { source, includeMedia in
            project = store.mergeProject(source, into: project, includeMedia: includeMedia, compositionID: activeCompositionID)
            selectedAssetID = nil
            selectedAssetIDs.removeAll()
            refreshCompositionPreview(idle: false)
        })
        .environmentObject(store)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var vectorDrawingSheet: some View {
        VectorDrawingPanel { points in
            guard let id = TimelineGraphEngine.addVectorPath(to: &project, points: points, compositionID: activeCompositionID) else { return }
            store.save(project)
            selectedAssetID = id
            selectedAssetIDs = [id]
            isSelectionMode = false
            refreshCompositionPreview(idle: false)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var effectsSheet: some View {
        Group {
            if let selectedAssetID,
               let layer = activeComposition?.layers.first(where: { $0.id == selectedAssetID }) {
                EffectsPanel(
                    effects: layer.effects ?? [],
                    packageEffects: layer.packageEffects ?? [],
                    currentFrame: currentFrame,
                    frameRate: activeComposition?.frameRate ?? project.frameRate,
                    layerStartFrame: layer.startFrame,
                    autoKeyframeEnabled: autoKeyframeEnabled,
                    onSeekFrame: { localFrame in
                        let fps = activeComposition?.frameRate ?? project.frameRate
                        seekTimeline(to: TimelineTimebase.seconds(for: layer.startFrame + localFrame, frameRate: fps))
                    },
                    availableLayers: activeComposition?.layers ?? [],
                    project: project,
                    previewFrameStore: previewFrameStore,
                    onChange: updateSelectedLayerEffects,
                    onPackageChange: updateSelectedLayerPackageEffects,
                    onPackageLibraryChanged: { frameCompositor.reloadInstalledEffectPackages() }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
            }
        }
    }

    private var moreToolsSheet: some View {
        MoreEditorToolsPanel { _ in
            showingMore = false
            showingVectorDrawing = true
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func saveRename() {
        let name = renameValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty {
            if isRenamingLayer, let id = selectedAssetID,
               let index = project.media.firstIndex(where: { $0.id == id }) {
                project.media[index].originalName = name
            } else if !isRenamingLayer {
                project.name = name
            }
            store.save(project)
        }
        isRenamingLayer = false
    }

    @ViewBuilder
    private var header: some View {
        if selectedAssetIDs.count > 1 || isSelectionMode { multiSelectionHeader }
        else if selectedAsset == nil { compositionHeader }
        else { layerHeader }
    }


    private var multiSelectionHeader: some View {
        HStack(spacing: 8) {
            Button {
                selectedAssetIDs.removeAll()
                selectedAssetID = nil
                isSelectionMode = false
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 34, height: 36)
                    .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityLabel("Back to composition")
            Text("\(selectedAssetIDs.count) selected")
                .font(.system(size: 12, weight: .bold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            multiHeaderButton("square.stack.3d.up", "Precompose") {
                precomposeSelected(matteMode: nil, excludeTopLayer: false)
            }
            multiHeaderButton("rectangle.on.rectangle", "Precompose with mask") {
                precomposeSelected(matteMode: .alpha, excludeTopLayer: false)
            }
            multiHeaderButton("rectangle.on.rectangle.slash", "Precompose excluding top matte") {
                precomposeSelected(matteMode: nil, excludeTopLayer: true)
            }
            multiHeaderButton("point.3.connected.trianglepath.dotted", "Parenting") {
                parentSelectedLayers()
            }
            multiHeaderButton("trash", "Delete selected layers", destructive: true) {
                deleteSelectedLayers()
            }
            Menu {
                Button { duplicateSelectedLayers() } label: { Label("Duplicate Selected", systemImage: "plus.square.on.square") }
                Button { copySelectedLayer() } label: { Label("Copy Primary Layer", systemImage: "doc.on.doc") }
                Button { selectAllLayers() } label: { Label("Select All", systemImage: "checkmark.circle") }
                Button { invertLayerSelection() } label: { Label("Invert Selection", systemImage: "arrow.triangle.2.circlepath") }
                Button { clearLayerSelection() } label: { Label("Clear Selection", systemImage: "xmark.circle") }
                Button { groupSelectedLayers() } label: { Label("Group Selected Layers", systemImage: "folder.badge.plus") }
                Divider()
                Button { alignSelectedClips(edge: .left) } label: { Label("Align Left", systemImage: "align.horizontal.left") }
                Button { alignSelectedClips(edge: .center) } label: { Label("Align Center", systemImage: "align.horizontal.center") }
                Button { alignSelectedClips(edge: .right) } label: { Label("Align Right", systemImage: "align.horizontal.right") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 34, height: 36)
                    .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityLabel("More multi-layer actions")
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(AetherTheme.primaryText)
        .padding(.horizontal, 9).padding(.vertical, 7)
        .background(AetherTheme.background)
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private func multiHeaderButton(_ symbol: String, _ accessibility: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(destructive ? Color.red : AetherTheme.primaryText)
                .frame(width: 30, height: 34)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(accessibility)
    }

    private var compositionHeader: some View {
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
            .accessibilityLabel("Rename composition")
            Button { showingSettings = true } label: {
                Image(systemName: "slider.horizontal.3").font(.system(size: 15, weight: .semibold))
                    .frame(width: 38, height: 38).background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
            }
            .accessibilityLabel("Composition settings")
            Button { showingExportSheet = true } label: {
                Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(AetherTheme.background).frame(width: 40, height: 38)
                    .background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 12))
            }
            .accessibilityLabel("Render")
        }
        .foregroundStyle(AetherTheme.primaryText).padding(.horizontal, 13).padding(.vertical, 8)
        .background(AetherTheme.background)
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private var layerHeader: some View {
        HStack(spacing: 7) {
            Button { selectedAssetID = nil } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 34, height: 36)
                    .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityLabel("Back to composition")
            Button {
                renameValue = selectedAsset?.originalName ?? ""
                isRenamingLayer = true
                showingRename = true
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedAsset?.originalName ?? "Layer")
                        .font(.system(size: 11, weight: .bold)).lineLimit(1)
                    Text((selectedAsset?.kind.rawValue ?? "media").uppercased())
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .foregroundStyle(AetherTheme.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Rename layer")
            Button { isSelectionMode = true } label: {
                Image(systemName: "plus.circle").frame(width: 31, height: 34)
            }
            .accessibilityLabel("Select multiple layers")
            Menu {
                Button { createNullParentForSelectedLayer() } label: { Label("Create Null and Parent", systemImage: "point.3.connected.trianglepath.dotted") }
                Button { unparentSelectedLayers() } label: { Label("Unparent Layer", systemImage: "arrow.uturn.backward") }
            } label: {
                Image(systemName: "point.3.connected.trianglepath.dotted").frame(width: 31, height: 34)
            }
            .accessibilityLabel("Parenting")
            Button { deleteSelectedLayer() } label: {
                Image(systemName: "trash").foregroundStyle(.red).frame(width: 31, height: 34)
            }
            .accessibilityLabel("Delete layer")
            Menu {
                Toggle("Lock Layer", isOn: $layerLocked)
                Toggle("Hide Layer", isOn: $layerHidden)
                Toggle("Solo", isOn: $layerSolo)
                Toggle("Show Keyframe Tracks", isOn: $showKeyframeTracks)
                Button { showingGraphEditor = true } label: { Label("Graph Editor", systemImage: "point.topleft.down.curvedto.point.bottomright.up") }
                    .disabled(activeComposition?.layers.first(where: { $0.id == selectedAssetID })?.keyframes.isEmpty != false)
                Button { showingTimeRemapEditor = true } label: { Label("Time Remapping", systemImage: "clock.arrow.2.circlepath") }
                    .disabled(activeComposition?.layers.first(where: { $0.id == selectedAssetID })?.source != .media)
                Divider()
                Button { duplicateSelectedLayer() } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                Button { copySelectedLayer() } label: { Label("Copy Layer", systemImage: "doc.on.doc") }
                Button { pasteLayer() } label: { Label("Paste Layer", systemImage: "doc.on.clipboard") }.disabled(copiedAsset == nil)
                Button { copyStyle() } label: { Label("Copy Style", systemImage: "paintbrush.pointed") }
                Button { pasteStyle() } label: { Label("Paste Style", systemImage: "paintbrush") }.disabled(copiedStyleColor == nil)
                Divider()
                Button { moveSelectedLayer(by: 1) } label: { Label("Bring Forward", systemImage: "arrow.up") }
                Button { moveSelectedLayer(by: -1) } label: { Label("Bring Downward", systemImage: "arrow.down") }
                Menu {
                    ForEach(["Green", "Blue", "Purple", "Orange", "Red", "Yellow", "Grey"], id: \.self) { color in
                        Button {
                            if let id = selectedAssetID, let index = project.media.firstIndex(where: { $0.id == id }) {
                                project.media[index].labelColor = color
                                store.save(project)
                            }
                        } label: {
                            if selectedAsset?.labelColor == color { Label(color, systemImage: "checkmark") } else { Text(color) }
                        }
                    }
                } label: { Label("Label", systemImage: "tag") }
                Divider()
                Button { replaceSelectedMedia() } label: { Label("Replace Media", systemImage: "arrow.triangle.2.circlepath") }
                Button { showMediaInformation() } label: { Label("Media Information", systemImage: "info.circle") }
                Button { extractAudioFromSelectedVideo() } label: { Label("Extract Audio", systemImage: "waveform.badge.plus") }.disabled(selectedAsset?.kind != .video)
                Button { pullSelectedClipsToPlayhead(preserveSpacing: false) } label: { Label("Pull Layer to Playhead", systemImage: "arrow.down.to.line") }
                Divider()
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 34, height: 36)
                    .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityLabel("Layer actions and settings")
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(AetherTheme.primaryText)
        .padding(.horizontal, 9).padding(.vertical, 7)
        .background(AetherTheme.background)
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private var isPropertyPanelPresented: Bool {
        showingTransformSettings || showingShapeSettings || showingTextSettings ||
        showingAppearanceSettings || showingBlendSettings || showingGraphEditor
    }

    @ViewBuilder
    private var propertyPanelOverlay: some View {
        if showingTransformSettings,
           let layer = activeComposition?.layers.first(where: { $0.id == selectedAssetID }),
           let composition = activeComposition {
            LayerTransformPanel(
                transform: layer.transform,
                keyframes: layer.keyframes,
                currentFrame: max(currentFrame - layer.startFrame, 0),
                frameRate: composition.frameRate,
                onSeekFrame: { localFrame in
                    seekTimeline(to: TimelineTimebase.seconds(for: layer.startFrame + localFrame, frameRate: composition.frameRate))
                },
                compositionSize: CGSize(width: CGFloat(composition.width), height: CGFloat(composition.height)),
                onPreviewChange: previewSelectedLayerTransform,
                onCancel: { previewSelectedLayerTransform(layer.transform) },
                onClose: { showingTransformSettings = false },
                onApply: { updatedTransform, editedKeyframes in
                    updateSelectedLayerTransform(updatedTransform, editedKeyframes, baseline: layer.transform)
                }
            )
        } else if showingShapeSettings,
                  let layer = activeComposition?.layers.first(where: { $0.id == selectedAssetID }),
                  let shape = layer.shape {
            ShapeSettingsPanel(
                shape: shape,
                currentFrame: max(currentFrame - layer.startFrame, 0),
                frameRate: activeComposition?.frameRate ?? project.frameRate,
                onSeekFrame: { localFrame in
                    let fps = activeComposition?.frameRate ?? project.frameRate
                    seekTimeline(to: TimelineTimebase.seconds(for: layer.startFrame + localFrame, frameRate: fps))
                },
                onPreviewChange: previewSelectedShape,
                onCancel: { previewSelectedShape(shape) },
                onClose: { showingShapeSettings = false },
                onApply: { updateSelectedShape($0, baseline: shape) }
            )
        } else if showingTextSettings,
                  let layer = activeComposition?.layers.first(where: { $0.id == selectedAssetID }) {
            TextLayerSettingsPanel(
                text: layer.text ?? layer.name,
                style: layer.textStyle ?? TimelineTextStyle(),
                animators: layer.textAnimators ?? [],
                currentFrame: max(currentFrame - layer.startFrame, 0),
                frameRate: activeComposition?.frameRate ?? project.frameRate,
                onSeekFrame: { localFrame in
                    let fps = activeComposition?.frameRate ?? project.frameRate
                    seekTimeline(to: TimelineTimebase.seconds(for: layer.startFrame + localFrame, frameRate: fps))
                },
                onPreviewChange: previewSelectedTextSettings,
                onCancel: {
                    previewSelectedTextSettings(layer.text ?? layer.name, layer.textStyle ?? TimelineTextStyle(), layer.textAnimators ?? [])
                },
                onClose: { showingTextSettings = false },
                onApply: { updatedText, updatedStyle, updatedAnimators in
                    updateSelectedTextSettings(updatedText, updatedStyle, updatedAnimators, baselineAnimators: layer.textAnimators ?? [])
                }
            )
        } else if (showingAppearanceSettings || showingBlendSettings),
                  let layer = activeComposition?.layers.first(where: { $0.id == selectedAssetID }) {
            LayerAppearancePanel(
                border: layer.border,
                shadow: layer.shadow,
                blendMode: layer.blendMode ?? .normal,
                opacity: layer.transform.opacity,
                initialSelectedTab: showingBlendSettings ? "blend" : "border",
                onPreviewChange: previewSelectedLayerAppearance,
                onCancel: {
                    previewSelectedLayerAppearance(layer.border, layer.shadow, layer.blendMode ?? .normal, layer.transform.opacity)
                },
                onClose: {
                    showingAppearanceSettings = false
                    showingBlendSettings = false
                },
                onApply: updateSelectedLayerAppearance
            )
        } else if showingGraphEditor,
                  let layer = activeComposition?.layers.first(where: { $0.id == selectedAssetID }) {
            TimelineGraphEditorPanel(
                keyframes: layer.keyframes,
                currentFrame: max(currentFrame - layer.startFrame, 0),
                frameRate: activeComposition?.frameRate ?? project.frameRate,
                onSeekFrame: { frame in
                    let frameRate = activeComposition?.frameRate ?? project.frameRate
                    seekTimeline(to: TimelineTimebase.seconds(for: layer.startFrame + frame, frameRate: frameRate))
                },
                onPreviewChange: previewSelectedKeyframes,
                onClose: { showingGraphEditor = false },
                onApply: updateSelectedKeyframes
            )
        } else {
            EmptyView()
        }
    }

    @ViewBuilder
    private var bottomDock: some View {
        if selectedAssetIDs.count > 1 || isSelectionMode {
            MultiSelectionDock(
                selectedCount: selectedAssetIDs.count,
                onSelectAll: selectAllLayers,
                onClear: clearLayerSelection,
                onDone: {
                    isSelectionMode = false
                    if selectedAssetIDs.count == 1 { selectedAssetID = selectedAssetIDs.first }
                },
                onPullTogether: { pullSelectedClipsToPlayhead(preserveSpacing: false) },
                onPullPreservingSpacing: { pullSelectedClipsToPlayhead(preserveSpacing: true) },
                onAlignLeft: { alignSelectedClips(edge: .left) },
                onAlignCenter: { alignSelectedClips(edge: .center) },
                onAlignRight: { alignSelectedClips(edge: .right) },
                onPrecompose: precomposeSelectedLayers
            )
        } else if let selectedAsset = selectedAsset {
            LayerActionPanel(asset: selectedAsset, isLocked: layerLocked, hasAudio: selectedAssetHasAudio, isExpanded: $layerDockExpanded) { action in
                handleLayerAction(action)
            }
        } else {
            EditorToolDock(
                selection: $selectedTool,
                onImportMedia: { startImport(.media) },
                onImportPhotosAction: { showingPhotosPicker = true },
                onImportPhotos: { showingPhotosPicker = true },
                onImportAudio: { startImport(.audio) },
                onMore: { showingMore = true },
                onSelectTool: chooseTool
            )
        }
    }

    private var timelinePanel: some View {
        TimelinePanel(
            media: timelineMedia,
            clips: timelineClips,
            selectedAssetID: $selectedAssetID,
            selectedAssetIDs: $selectedAssetIDs,
            isSelectionMode: $isSelectionMode,
            isSelectedLayerLocked: layerLocked,
            clipSnappingEnabled: project.editingSettings.clipSnapping,
            magneticTimelineEnabled: project.editingSettings.magneticTimeline,
            showKeyframeTracks: showKeyframeTracks,
            markers: project.markers,
            keyframes: activeComposition?.layers.first(where: { $0.id == selectedAssetID })?.displayKeyframes ?? [],
            layerKeyframes: Dictionary(
                uniqueKeysWithValues: (activeComposition?.layers ?? []).map { ($0.id, $0.displayKeyframes) }
            ),
            waveforms: audioWaveforms,
            cacheCoverageStore: timelineCacheCoverageStore,
            currentTime: $currentTime,
            playbackState: playbackDriver.state,
            duration: timelineDuration,
            frameRate: activeComposition?.frameRate ?? project.frameRate,
            onSeek: { seekTimeline(to: $0) },
            onScrub: scrubTimeline,
            onMoveClip: moveTimelineClip,
            onTrimClip: trimTimelineClip,
            onReorderLayer: reorderTimelineLayer
        )
    }


    private var activeCompositionPreviewJitterScenario: String {
        if previewScrubDirection == "backward-scrub" { return "backward-scrub" }
        let hasStaticShapeOrText = activeComposition?.layers.contains(where: { layer in
            (layer.source == .shape || layer.source == .text)
                && layer.keyframes.isEmpty
                && (layer.textAnimators?.isEmpty ?? true)
                && (layer.shape?.operators?.allSatisfy { $0.keyframes?.isEmpty != false } ?? true)
        }) == true
        if (activeComposition?.layers.count ?? 0) > 1 && hasStaticShapeOrText {
            return "multi-layer-static-overlays"
        }
        if playbackDriver.isPlaying { return "sustained-playback" }
        return previewScrubDirection
    }

    private var activeCompositionPreviewRequestKey: String {
        guard activeComposition != nil else { return "none" }
        return "\(activeCompositionPreviewIdentityKey):\(currentFrame):\(project.previewSettings.quality)"
    }

    private var activeCompositionPreviewIdentityKey: String {
        guard let composition = activeComposition else { return "none" }
        return "\(project.id.uuidString):\(composition.id.uuidString):\(composition.revision):\(soloLayerID?.uuidString ?? "all"):\(hiddenLayerID?.uuidString ?? "none"):\(project.previewSettings.quality)"
    }

    private var hasActiveCompositionFrame: Bool {
        previewFrameStore.frame?.identityKey == activeCompositionPreviewIdentityKey
    }

    private func scheduleActiveCompositionPreviewFrameLoad() {
        compositionPreviewPump.setMaximumConcurrentRequests(
            playbackDriver.isPlaying ? 1 : CompositionPreviewFramePump.maxInFlight
        )
        guard let initialComposition = activeComposition else {
            previewFrameStore.clear()
            compositionPreviewPump.cancelAll()
            return
        }
        let displayedFrame = previewFrameStore.frame?.identityKey == activeCompositionPreviewIdentityKey
            ? (previewFrameStore.frame?.frameIndex ?? -1)
            : -1
        let isolatedSourceVisible = soloLayerID != nil
            && !hasActiveCompositionFrame
            && selectedAsset != nil
            && selectedURL != nil
        os_signpost(
            .event,
            log: Self.previewDisplayLog,
            name: "CompositionPreviewRequested",
            "requestedFrame=%d displayedFrame=%d rawSourceVisible=%d isolated=%d",
            currentFrame,
            displayedFrame,
            isolatedSourceVisible ? 1 : 0,
            soloLayerID == nil ? 0 : 1
        )

        let projectID = project.id
        let compositionID = initialComposition.id
        let revision = initialComposition.revision
        var snapshot = initialComposition
        snapshot.durationFrames = TimelineEngine.timelineDurationFrames(for: snapshot)
        var projectSnapshot = project
        for index in projectSnapshot.compositions.indices {
            projectSnapshot.compositions[index].durationFrames = TimelineEngine.timelineDurationFrames(for: projectSnapshot.compositions[index])
        }
        if let compositionIndex = projectSnapshot.compositions.firstIndex(where: { $0.id == snapshot.id }) {
            projectSnapshot.compositions[compositionIndex].durationFrames = snapshot.durationFrames
        }
        let identityKey = activeCompositionPreviewIdentityKey
        let solo = soloLayerID
        let hidden = hiddenLayerID
        compositionPreviewPump.submit(frame: currentFrame) { frameToLoad, generation, sequence in
            await self.loadCompositionPreviewFrame(
                frameToLoad,
                generation: generation,
                requestSequence: sequence,
                projectID: projectID,
                compositionID: compositionID,
                revision: revision,
                composition: snapshot,
                projectSnapshot: projectSnapshot,
                identityKey: identityKey,
                soloLayerID: solo,
                hiddenLayerID: hidden
            )
        }
    }

    private func loadCompositionPreviewFrame(
        _ frameToLoad: Int,
        generation: UUID,
        requestSequence: UInt64,
        projectID: UUID,
        compositionID: UUID,
        revision: Int,
        composition snapshot: TimelineComposition,
        projectSnapshot: EditorProject,
        identityKey: String,
        soloLayerID solo: UUID?,
        hiddenLayerID hidden: UUID?
    ) async {
        guard compositionPreviewPump.isCurrent(generation), !Task.isCancelled else { return }
        let cacheVariant = frameCompositor.activeCacheVariant(
            for: snapshot,
            project: projectSnapshot,
            soloLayerID: solo,
            hiddenLayerID: hidden
        )
        var result: (frame: Int, pixelBuffer: CVPixelBuffer)?
        let exactCachedFrame: UIImage?
        if playbackDriver.isPlaying {
            exactCachedFrame = previewCache.cachedPrecompositionFrame(
                projectID: projectID,
                compositionID: compositionID,
                revision: revision,
                frame: frameToLoad,
                cacheVariant: cacheVariant
            )
        } else {
            exactCachedFrame = await previewCache.precompositionFrame(
                projectID: projectID,
                compositionID: compositionID,
                revision: revision,
                frame: frameToLoad,
                cacheVariant: cacheVariant
            )
        }
        if let exact = exactCachedFrame,
           let cachedImage = CIImage(image: exact) ?? exact.cgImage.map({ CIImage(cgImage: $0) }),
           let cachedPixelBuffer = await frameCompositor.previewPixelBuffer(from: cachedImage) {
            result = (frameToLoad, cachedPixelBuffer)
        } else {
            // Foreground requests are independently scheduled. Do not cancel the
            // sequential look-ahead task on every playback tick or it can never fill
            // more than the first frame of its cache window.
            let renderScale = frameCompositor.previewRenderScale(
                for: snapshot,
                project: projectSnapshot,
                soloLayerID: solo,
                hiddenLayerID: hidden
            )
            let rendered = await frameCompositor.renderPreviewCIImage(
                composition: snapshot,
                project: projectSnapshot,
                repository: repository,
                cache: previewCache,
                frame: frameToLoad,
                depth: 0,
                outputSize: CGSize(
                    width: CGFloat(snapshot.width) * renderScale,
                    height: CGFloat(snapshot.height) * renderScale
                ),
                renderScaleOverride: renderScale,
                soloLayerID: solo,
                hiddenLayerID: hidden,
                isRealTimePlayback: playbackDriver.isPlaying
            )
            if let rendered, compositionPreviewPump.isCurrent(generation), !Task.isCancelled {
                if !playbackDriver.isPlaying, !isScrubbingPreview,
                   let cachedStill = frameCompositor.previewCacheImage(from: rendered) {
                    await previewCache.cachePrecompositionFrame(
                        cachedStill,
                        projectID: projectID,
                        compositionID: compositionID,
                        revision: revision,
                        frame: frameToLoad,
                        cacheVariant: cacheVariant,
                        persistToDisk: true
                    )
                }
                if let pixelBuffer = await frameCompositor.previewPixelBuffer(from: rendered) {
                    result = (frameToLoad, pixelBuffer)
                }
            }
        }

        guard compositionPreviewPump.isCurrent(generation),
              !Task.isCancelled,
              project.id == projectID,
              activeComposition?.id == compositionID,
              activeComposition?.revision == revision,
              identityKey == activeCompositionPreviewIdentityKey else { return }
        if let result,
           requestSequence >= previewFrameStore.sequence,
           TimelineEngine.isPreviewFrameFresh(
            renderedFrame: result.frame,
            playheadFrame: currentFrame,
            frameRate: activeComposition?.frameRate ?? project.frameRate
           ) {
            previewFrameStore.publish(
                result.pixelBuffer,
                frameIndex: result.frame,
                identityKey: identityKey,
                sequence: requestSequence
            )
            os_signpost(
                .event,
                log: Self.previewDisplayLog,
                name: "CompositionPreviewPublished",
                "requestedFrame=%d displayedFrame=%d staleFrames=%d isolated=%d",
                frameToLoad,
                result.frame,
                max(currentFrame - result.frame, 0),
                solo == nil ? 0 : 1
            )
        }
        if !playbackDriver.isPlaying {
            refreshTimelineCacheCoverage()
        } else {
            schedulePrecompositionPrefetch(idle: false)
        }
    }

    private var preview: some View {
        VStack(spacing: 8) {
            HStack {
                Label("COMPOSITION", systemImage: "circle.fill")
                    .font(.system(size: 9, weight: .bold)).tracking(1.1)
                    .foregroundStyle(AetherTheme.secondaryText)
                Spacer()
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
            EditorPreviewCanvas(project: project, selectedAsset: (layerHidden || (layerSolo && selectedAssetID == nil)) ? nil : selectedAsset, mediaURL: selectedURL, player: player, previewFrameStore: previewFrameStore, compositionPreviewIdentityKey: activeCompositionPreviewIdentityKey, frameRate: activeComposition?.frameRate ?? project.frameRate, jitterScenario: activeCompositionPreviewJitterScenario, cachedFrame: frameCache.pixelBuffer(for: frameCache.latestFrameIndex ?? currentFrame), cachedImage: selectedAsset?.kind == .precomposition ? selectedAsset?.compositionID.flatMap { id in project.compositions.first(where: { $0.id == id }).flatMap { previewCache.cachedPrecompositionFrame(projectID: project.id, compositionID: id, revision: $0.revision, frame: max(currentFrame - (activeComposition?.layers.first(where: { $0.id == selectedAssetID })?.startFrame ?? 0), 0), cacheVariant: frameCompositor.activeCacheVariant(for: $0, project: project)) } } : nil, textStyle: activeComposition?.layers.first(where: { $0.id == selectedAssetID })?.textStyle, isIsolatedLayerMode: layerSolo && selectedAssetID != nil, isolatedLayerName: selectedAsset?.originalName, isCompositionRendering: activeComposition?.layers.isEmpty == false, scale: $compositionScale, isScaleLocked: project.previewSettings.lockCompositionScale, showGrid: showGrid)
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
            HStack(spacing: 9) {
                Button(action: undoTimelineEdit) { Image(systemName: "arrow.uturn.backward") }
                    .disabled(!timelineHistory.canUndo)
                    .accessibilityLabel("Undo")
                Button(action: redoTimelineEdit) { Image(systemName: "arrow.uturn.forward") }
                    .disabled(!timelineHistory.canRedo)
                    .accessibilityLabel("Redo")
                Button { showingFullscreenComposition = true } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .frame(width: 30, height: 36)
                }
                .accessibilityLabel("Full screen composition")
            }
            .frame(width: 104, alignment: .leading)

            Spacer(minLength: 0)

            Spacer(minLength: 0)

            HStack(spacing: 7) {
                Button { addMarker() } label: {
                    VStack(spacing: 2) {
                        Image(systemName: hasMarkerAtPlayhead ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 12, weight: .bold))
                        Text("MARK").font(.system(size: 7, weight: .heavy, design: .monospaced))
                    }
                    .foregroundStyle(hasMarkerAtPlayhead ? AetherTheme.accent : AetherTheme.secondaryText)
                    .frame(width: 40, height: 38)
                    .background((hasMarkerAtPlayhead ? AetherTheme.accent : AetherTheme.secondaryText).opacity(hasMarkerAtPlayhead ? 0.16 : 0.08), in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke((hasMarkerAtPlayhead ? AetherTheme.accent : AetherTheme.secondaryText).opacity(0.32), lineWidth: 1))
                    .shadow(color: hasMarkerAtPlayhead ? AetherTheme.accent.opacity(0.55) : .clear, radius: 7)
                    
                }
                .accessibilityLabel(hasMarkerAtPlayhead ? "Remove marker at frame \(currentFrame)" : "Add marker at frame \(currentFrame)")
                Menu {
                    Button { selectedAssetID = project.media.first?.id; selectedAssetIDs = Set(project.media.first.map { [$0.id] } ?? []) } label: { Label("Select First Layer", systemImage: "square.stack") }
                    Button { duplicateSelectedLayer() } label: { Label("Duplicate Layer", systemImage: "plus.square.on.square") }.disabled(selectedAsset == nil)
                    Button { copySelectedLayer() } label: { Label("Copy Layer", systemImage: "doc.on.doc") }.disabled(selectedAsset == nil)
                    Button { pasteLayer() } label: { Label("Paste Layer", systemImage: "doc.on.clipboard") }.disabled(copiedAsset == nil)
                    Button { copyStyle() } label: { Label("Copy Style", systemImage: "paintbrush.pointed") }.disabled(selectedAsset == nil)
                    Button { pasteStyle() } label: { Label("Paste Style", systemImage: "paintbrush") }.disabled(copiedStyleColor == nil || selectedAsset == nil)
                } label: { Image(systemName: "square.stack.3d.up").frame(width: 30, height: 38) }
                .accessibilityLabel("Layer clipboard")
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
                    Toggle("Grid", isOn: $showGrid)
                    Toggle("Loop Preview", isOn: $loopEnabled)
                } label: { Image(systemName: "square.dashed").frame(width: 30, height: 38) }
                .accessibilityLabel("Composition view")
            }
            .frame(width: 116, alignment: .trailing)
        }
        .overlay(alignment: .center) {
            HStack(spacing: 13) {
                Button { jumpToMarker(-1) } label: {
                    Image(systemName: "backward.end.fill").frame(width: 26, height: 36)
                }
                .accessibilityLabel("Previous marker")
                Button {
                    togglePlayback()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AetherTheme.background)
                        .frame(width: 40, height: 40)
                        .background(AetherTheme.accent, in: Circle())
                }
                .disabled(activeComposition == nil)
                .accessibilityLabel(isPlaying ? "Pause" : "Play")
                .onLongPressGesture(minimumDuration: 0.45) {
                    loopEnabled.toggle()
                    playbackDriver.setLoopEnabled(loopEnabled)
                    if loopEnabled {
                        playbackDriver.seek(to: 0)
                        playbackDriver.play()
                    }
                }
                Button { jumpToMarker(1) } label: {
                    Image(systemName: "forward.end.fill").frame(width: 26, height: 36)
                }
                .accessibilityLabel("Next marker")
            }
            .frame(width: 124)
        }
        .font(.system(size: 12, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
        .padding(.horizontal, 8).frame(height: 52)
        .background(AetherTheme.surface)
        .overlay(alignment: .top) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private var timelineHeader: some View {
        HStack(spacing: 8) {
            if (activeCompositionID ?? project.rootCompositionID) != project.rootCompositionID {
                Button {
                    returnToParentComposition()
                } label: {
                    Image(systemName: "chevron.left").font(.system(size: 10, weight: .bold))
                        .frame(width: 24, height: 24).background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 7))
                }
                .accessibilityLabel("Return to parent composition")
            }
            Text(activeComposition?.name.uppercased() ?? "TIMELINE").font(.system(size: 9, weight: .bold)).tracking(1.3)
                .foregroundStyle(AetherTheme.secondaryText)
            Text("\(timelineMedia.count) LAYERS").font(.system(size: 8, weight: .semibold))
                .foregroundStyle(AetherTheme.subtleText)
            Spacer()
            PlaybackTimecodeView(currentTime: currentTime, playbackState: playbackDriver.state, frameRate: activeComposition?.frameRate ?? project.frameRate)
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.75))
            Button { withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) { timelineExpanded.toggle() } } label: {
                Image(systemName: timelineExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(AetherTheme.secondaryText)
                    .frame(width: 26, height: 26)
            }
            .accessibilityLabel("Resize timeline")
        }
        .padding(.horizontal, 13).padding(.vertical, 6)
        .overlay(alignment: .top) { Capsule().fill(AetherTheme.secondaryText.opacity(0.32)).frame(width: 34, height: 3).padding(.top, 2) }
        .background(AetherTheme.surface)
        .overlay(alignment: .top) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }


    private enum ClipAlignment { case left, center, right }

    private func selectAllLayers() {
        selectedAssetIDs = Set(timelineMedia.map(\.id))
        selectedAssetID = timelineMedia.first?.id
        isSelectionMode = true
    }

    private func clearLayerSelection() {
        selectedAssetIDs.removeAll()
        selectedAssetID = nil
        isSelectionMode = false
    }

    private func invertLayerSelection() {
        let current = selectedAssetIDs
        selectedAssetIDs = Set(timelineMedia.map(\.id).filter { !current.contains($0) })
        selectedAssetID = selectedAssetIDs.first
        isSelectionMode = true
    }

    private func deleteSelectedLayers() {
        for asset in selectedAssets {
            if ![.video, .image, .audio, .unknown].contains(asset.kind) {
                removeGraphLayer(asset.id)
            } else {
                removeGraphLayer(asset.id)
                if let source = project.media.first(where: { $0.id == asset.id }) {
                    project = store.removeMedia(source, from: project)
                }
            }
        }
        clearLayerSelection()
    }

    private func duplicateSelectedLayers() {
        let assets = selectedAssets
        var duplicatedIDs: [UUID] = []
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }) else { return }

        for asset in assets {
            guard let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == asset.id }) else { continue }
            var copy = project.compositions[compositionIndex].layers[layerIndex]
            copy.id = UUID()
            copy.name += " Copy"
            copy.trackIndex = (project.compositions[compositionIndex].layers.map(\.trackIndex).max() ?? 0) + 1
            copy.startFrame += max(project.frameRate, 1)

            if copy.source == .media, let sourceID = copy.sourceMediaID,
               let source = project.media.first(where: { $0.id == sourceID }) {
                var duplicate = source
                duplicate.id = UUID()
                duplicate.originalName += " Copy"
                project.media.append(duplicate)
                copy.sourceMediaID = duplicate.id
                copy.clips = copy.clips.map { clip in
                    var segment = clip
                    segment.id = UUID()
                    segment.mediaID = duplicate.id
                    segment.startFrame += max(project.frameRate, 1)
                    return segment
                }
                if compositionID == project.rootCompositionID {
                    project.clips.append(contentsOf: copy.clips)
                }
            } else {
                copy.clips = copy.clips.map { clip in
                    var segment = clip
                    segment.id = UUID()
                    segment.startFrame += max(project.frameRate, 1)
                    return segment
                }
            }

            project.compositions[compositionIndex].layers.append(copy)
            duplicatedIDs.append(copy.id)
        }

        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        if compositionID == project.rootCompositionID {
            TimelineGraphEngine.synchronizeRoot(project: &project)
        }
        store.save(project)
        selectedAssetIDs = Set(duplicatedIDs)
        selectedAssetID = duplicatedIDs.first
        isSelectionMode = duplicatedIDs.count > 1
        refreshCompositionPreview(idle: false)
    }

    private func applySelectedTimelineClips(_ operation: ([TimelineClip]) -> [TimelineClip]) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }) else { return }
        let selectedLayers = project.compositions[compositionIndex].layers.filter { selectedAssetIDs.contains($0.id) }
        let clips = selectedLayers.flatMap { layer -> [TimelineClip] in
            if layer.clips.isEmpty {
                return [TimelineClip(id: layer.id, mediaID: layer.id, trackIndex: layer.trackIndex, startFrame: layer.startFrame, durationFrames: layer.durationFrames)]
            }
            return layer.clips
        }
        let updated = operation(clips)
        let updatedByID = Dictionary(uniqueKeysWithValues: updated.map { ($0.id, $0) })

        for layerIndex in project.compositions[compositionIndex].layers.indices where selectedAssetIDs.contains(project.compositions[compositionIndex].layers[layerIndex].id) {
            let layerID = project.compositions[compositionIndex].layers[layerIndex].id
            if project.compositions[compositionIndex].layers[layerIndex].clips.isEmpty {
                if let synthetic = updatedByID[layerID] {
                    project.compositions[compositionIndex].layers[layerIndex].startFrame = synthetic.startFrame
                }
            } else {
                project.compositions[compositionIndex].layers[layerIndex].clips = project.compositions[compositionIndex].layers[layerIndex].clips.map { updatedByID[$0.id] ?? $0 }
            }
            let layerClips = project.compositions[compositionIndex].layers[layerIndex].clips
            if !layerClips.isEmpty {
                let first = layerClips.map(\.startFrame).min() ?? 0
                let last = layerClips.map(\.endFrame).max() ?? first + 1
                project.compositions[compositionIndex].layers[layerIndex].startFrame = first
                project.compositions[compositionIndex].layers[layerIndex].durationFrames = max(last - first, 1)
            }
        }

        if compositionID == project.rootCompositionID {
            project.clips = project.clips.map { updatedByID[$0.id] ?? $0 }
        }
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func pullSelectedClipsToPlayhead(preserveSpacing: Bool) {
        let playhead = TimelineTimebase.frame(for: currentTime, frameRate: activeComposition?.frameRate ?? project.frameRate)
        applySelectedTimelineClips { clips in
            TimelineEngine.pullToPlayhead(clips, frame: playhead, preserveSpacing: preserveSpacing)
        }
    }

    private func alignSelectedClips(edge: ClipAlignment) {
        let alignment: String
        switch edge {
        case .left: alignment = "left"
        case .center: alignment = "center"
        case .right: alignment = "right"
        }
        applySelectedTimelineClips { clips in
            TimelineEngine.align(clips, edge: alignment)
        }
    }

    private func timecode(_ seconds: Double) -> String {
        TimelineTimebase.timecode(for: frameCache.latestFrameIndex ?? TimelineTimebase.frame(for: seconds, frameRate: project.frameRate), frameRate: project.frameRate)
    }

    private func inspectMediaDurations(_ assets: [MediaAsset]) {
        let inspectedProjectID = project.id
        Task { @MainActor in
            for asset in assets where asset.kind == .video || asset.kind == .audio {
                guard let url = try? repository.mediaURL(for: asset, projectID: inspectedProjectID) else { continue }
                do {
                    let source = AVURLAsset(url: url)
                    let assetDuration = try await source.load(.duration)
                    let duration = assetDuration.seconds
                    guard duration.isFinite, duration > 0, project.id == inspectedProjectID else { continue }
                    let rootMeasuredFrames = max(TimelineTimebase.frame(for: duration, frameRate: project.frameRate), 1)
                    var changed = false
                    let rootDefaultDurationFrames = TimelineTimebase.frame(for: project.duration, frameRate: project.frameRate)
                    let rootClips = project.clips.indices.filter { project.clips[$0].mediaID == asset.id }
                    for index in rootClips {
                        var clip = project.clips[index]
                        clip.sourceDurationFrames = rootMeasuredFrames
                        clip.sourceStartFrame = min(clip.sourceStartFrame, rootMeasuredFrames - 1)
                        let availableDuration = clip.maximumSourceBoundedDurationFrames
                        if clip.durationFrames == rootDefaultDurationFrames || clip.durationFrames > availableDuration {
                            clip.durationFrames = availableDuration
                        } else {
                            clip.durationFrames = min(clip.durationFrames, availableDuration)
                        }
                        if clip != project.clips[index] {
                            project.clips[index] = clip
                            changed = true
                        }
                    }

                    var changedCompositionIDs: [UUID] = []
                    for compositionIndex in project.compositions.indices {
                        let compositionFrameDuration = max(
                            TimelineTimebase.frame(for: duration, frameRate: project.compositions[compositionIndex].frameRate),
                            1
                        )
                        let compositionDefaultDuration = TimelineTimebase.frame(
                            for: project.duration,
                            frameRate: project.compositions[compositionIndex].frameRate
                        )
                        var compositionChanged = false
                        for layerIndex in project.compositions[compositionIndex].layers.indices
                        where project.compositions[compositionIndex].layers[layerIndex].sourceMediaID == asset.id {
                            let layer = project.compositions[compositionIndex].layers[layerIndex]
                            for clipIndex in project.compositions[compositionIndex].layers[layerIndex].clips.indices {
                                var clip = project.compositions[compositionIndex].layers[layerIndex].clips[clipIndex]
                                clip.sourceDurationFrames = compositionFrameDuration
                                clip.sourceStartFrame = min(clip.sourceStartFrame, compositionFrameDuration - 1)
                                let availableDuration = clip.maximumSourceBoundedDurationFrames
                                if clip.durationFrames == compositionDefaultDuration || clip.durationFrames > availableDuration {
                                    clip.durationFrames = availableDuration
                                } else {
                                    clip.durationFrames = min(clip.durationFrames, availableDuration)
                                }
                                if clip != project.compositions[compositionIndex].layers[layerIndex].clips[clipIndex] {
                                    project.compositions[compositionIndex].layers[layerIndex].clips[clipIndex] = clip
                                    compositionChanged = true
                                }
                            }

                            let updatedClips = project.compositions[compositionIndex].layers[layerIndex].clips
                            if !updatedClips.isEmpty {
                                let end = updatedClips.map(\.endFrame).max() ?? layer.startFrame
                                let layerDuration = max(end - layer.startFrame, 1)
                                if project.compositions[compositionIndex].layers[layerIndex].durationFrames != layerDuration {
                                    project.compositions[compositionIndex].layers[layerIndex].durationFrames = layerDuration
                                    compositionChanged = true
                                }
                            }
                        }
                        if compositionChanged {
                            changedCompositionIDs.append(project.compositions[compositionIndex].id)
                            changed = true
                        }
                    }

                    guard changed else { continue }
                    TimelineGraphEngine.synchronizeRoot(project: &project)
                    for compositionID in changedCompositionIDs {
                        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
                    }
                    store.save(project)
                } catch {
                    continue
                }
            }
        }
    }

    private func ensureTimelineClips() {
        let durationFrames = TimelineTimebase.frame(for: project.duration, frameRate: project.frameRate)
        let nestedMediaIDs = Set(project.compositions.filter { $0.id != project.rootCompositionID }.flatMap { composition in
            composition.layers.compactMap(\.sourceMediaID)
        })
        let rootMedia = project.media.filter { !nestedMediaIDs.contains($0.id) }
        let clips = TimelineEngine.ensureClips(media: rootMedia, existing: project.clips, frameRate: project.frameRate, defaultDurationFrames: durationFrames)
        let previousClips = project.clips
        let previousCompositions = project.compositions
        project.clips = clips
        TimelineGraphEngine.synchronizeRoot(project: &project)
        guard previousClips != project.clips || previousCompositions != project.compositions else { return }
        store.save(project)
    }

    private func attachNewMediaToActiveComposition(previousMediaIDs: Set<UUID>) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard compositionID != project.rootCompositionID,
              let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }) else { return }
        let newAssets = project.media.filter { !previousMediaIDs.contains($0.id) }
        guard !newAssets.isEmpty else { return }
        for asset in newAssets {
            let clip = project.clips.first(where: { $0.mediaID == asset.id }) ?? TimelineClip(
                mediaID: asset.id,
                trackIndex: project.compositions[compositionIndex].layers.count,
                durationFrames: TimelineTimebase.frame(for: project.duration, frameRate: project.frameRate)
            )
            project.clips.removeAll { $0.mediaID == asset.id }
            let track = (project.compositions[compositionIndex].layers.map(\.trackIndex).max() ?? -1) + 1
            let layer = TimelineLayer(
                id: asset.id,
                name: asset.originalName,
                trackIndex: track,
                source: .media,
                sourceMediaID: asset.id,
                clips: [clip],
                startFrame: clip.startFrame,
                durationFrames: clip.durationFrames
            )
            project.compositions[compositionIndex].layers.append(layer)
        }
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
    }

    private func importPhotos(_ items: [PhotosPickerItem]) {
        Task { @MainActor in
            var temporaryURLs: [URL] = []
            var failures: [String] = []

            for item in items {
                let contentType = item.supportedContentTypes.first
                if contentType?.conforms(to: .movie) == true || contentType?.conforms(to: .video) == true {
                    do {
                        if let movie = try await item.loadTransferable(type: ImportedPhotoVideo.self) {
                            temporaryURLs.append(movie.url)
                        } else {
                            failures.append("A selected video could not be loaded from Photos.")
                        }
                    } catch {
                        failures.append(error.localizedDescription)
                    }
                } else if contentType?.conforms(to: .image) == true {
                    do {
                        if let image = try await item.loadTransferable(type: ImportedPhotoImage.self) {
                            temporaryURLs.append(image.url)
                        } else {
                            failures.append("A selected image could not be loaded from Photos.")
                        }
                    } catch {
                        failures.append(error.localizedDescription)
                    }
                } else {
                    failures.append("A selected Photos item is not an image or video.")
                }
            }

            let previousAsset = replaceTargetID.flatMap { targetID in project.media.first(where: { $0.id == targetID }) }
            if !temporaryURLs.isEmpty {
                importMediaURLs(temporaryURLs, replacing: previousAsset, temporaryDirectories: temporaryURLs.map { $0.deletingLastPathComponent() })
            }
            selectedPhotoItems = []
            if !failures.isEmpty {
                store.lastError = failures.joined(separator: "\n")
            } else if temporaryURLs.isEmpty {
                store.lastError = "No supported photos or videos were imported."
            }
        }
    }

    private func startImport(_ mode: ImportMode) {
        importMode = mode
        showingImporter = true
    }

    private func seekSelectedMedia(to frame: Int, resumePlayback: Bool) {
        let activeClip = selectedTimelineClips.first { frame >= $0.startFrame && frame < $0.endFrame }
        let sourceFrame: Int?
        if let layer = activeComposition?.layers.first(where: { $0.id == selectedAssetID }) {
            sourceFrame = TimelineFrameScheduler.sourceFrame(for: layer, at: frame)
        } else if let activeClip {
            let offset = max(frame - activeClip.startFrame, 0)
            sourceFrame = activeClip.sourceStartFrame + Int((Double(offset) * activeClip.playbackRate).rounded())
        } else if selectedTimelineClips.isEmpty {
            sourceFrame = frame
        } else {
            sourceFrame = nil
        }
        guard let sourceFrame else {
            playbackClipID = nil
            player?.pause()
            return
        }
        let sourceTime = TimelineTimebase.seconds(for: sourceFrame, frameRate: project.frameRate)
        player?.seek(to: CMTime(seconds: sourceTime, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        playbackClipID = activeClip?.id
        guard resumePlayback else { return }
        if let activeClip {
            player?.playImmediately(atRate: Float(activeClip.playbackRate))
        } else if selectedTimelineClips.isEmpty {
            player?.play()
        }
    }

    private func refreshAudioMix() {
        guard let composition = activeComposition else {
            audioMixTask?.cancel()
            audioMixGeneration = UUID()
            audioMixPendingSignature = nil
            audioMixSignature = nil
            audioMixPlayer?.pause()
            audioMixPlayer = nil
            player?.isMuted = false
            return
        }
        let signature = TimelineAudioScheduler.signature(
            in: composition,
            project: project,
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID
        )
        guard signature != audioMixSignature, signature != audioMixPendingSignature else { return }
        audioMixTask?.cancel()
        let generation = UUID()
        audioMixGeneration = generation
        audioMixPendingSignature = signature
        let projectSnapshot = project
        let repositorySnapshot = repository
        audioMixTask = Task { @MainActor in
            do {
                let item = try await TimelineAudioMixer().makePlayerItem(
                    project: projectSnapshot,
                    composition: composition,
                    repository: repositorySnapshot,
                    soloLayerID: soloLayerID,
                    hiddenLayerID: hiddenLayerID
                )
                guard !Task.isCancelled, audioMixGeneration == generation else { return }
                audioMixSignature = signature
                audioMixPendingSignature = nil
                audioMixPlayer?.pause()
                guard let item else {
                    audioMixPlayer = nil
                    player?.isMuted = false
                    return
                }
                let mixedPlayer = AVPlayer(playerItem: item)
                mixedPlayer.actionAtItemEnd = .pause
                await mixedPlayer.seek(to: CMTime(seconds: currentTime, preferredTimescale: 600))
                audioMixPlayer = mixedPlayer
                player?.isMuted = true
                if playbackDriver.isPlaying { mixedPlayer.play() }
            } catch is CancellationError {
                if audioMixGeneration == generation { audioMixPendingSignature = nil }
            } catch {
                guard audioMixGeneration == generation else { return }
                audioMixPendingSignature = nil
                audioMixSignature = nil
                audioMixPlayer?.pause()
                audioMixPlayer = nil
                player?.isMuted = false
                notice = "Audio mix could not be prepared: \(error.localizedDescription)"
                showingNotice = true
            }
        }
    }

    @MainActor
    private func handlePlayerTime(_ time: CMTime, frameRate: Int, generation: UUID) {
        guard generation == playerGeneration, let activePlayer = player else { return }
        let seconds = time.seconds
        let sourceFrame = seconds.isFinite ? TimelineTimebase.frame(for: seconds, frameRate: frameRate) : 0
        let activeClip = selectedTimelineClips.first(where: {
            playbackDriver.frame >= $0.startFrame && playbackDriver.frame < $0.endFrame
        }) ?? selectedTimelineClips.first
        if seconds.isFinite {
            let localFrames = max(sourceFrame - (activeClip?.sourceStartFrame ?? 0), 0)
            let compositionFrame = (activeClip?.startFrame ?? 0) + Int((Double(localFrames) / (activeClip?.playbackRate ?? 1)).rounded())
            if !playbackDriver.isPlaying {
                currentTime = TimelineTimebase.seconds(for: compositionFrame, frameRate: frameRate)
            }
        }
        if cacheFramesWhenIdle, sourceFrame.isMultiple(of: 12) {
            schedulePrecompositionPrefetch(idle: false)
        }
        if let output = videoOutput {
            let outputTime = output.itemTime(forHostTime: CACurrentMediaTime())
            if output.hasNewPixelBuffer(forItemTime: outputTime) {
                var displayTime = CMTime.zero
                if let pixelBuffer = output.copyPixelBuffer(forItemTime: outputTime, itemTimeForDisplay: &displayTime) {
                    let decodedSourceFrame = TimelineTimebase.frame(for: displayTime.seconds, frameRate: frameRate)
                    let decodedLocalFrames = max(decodedSourceFrame - (activeClip?.sourceStartFrame ?? 0), 0)
                    let decodedCompositionFrame = (activeClip?.startFrame ?? 0) + Int((Double(decodedLocalFrames) / (activeClip?.playbackRate ?? 1)).rounded())
                    frameCache.insert(pixelBuffer, for: decodedCompositionFrame)
                }
            }
        }
        guard loopEnabled, let duration = activePlayer.currentItem?.duration.seconds,
              duration.isFinite, duration > 0, seconds >= duration else { return }
        let sourceStart = selectedTimelineClips.first?.sourceStartFrame ?? 0
        activePlayer.seek(
            to: CMTime(seconds: TimelineTimebase.seconds(for: sourceStart, frameRate: frameRate), preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
        if let firstClip = selectedTimelineClips.first {
            activePlayer.playImmediately(atRate: Float(firstClip.playbackRate))
        } else {
            activePlayer.play()
        }
    }

    private func configurePlaybackClock() {
        guard let composition = activeComposition else { playbackDriver.stop(); return }
        let durationFrames = TimelineEngine.timelineDurationFrames(for: composition)
        playbackDriver.configure(frameRate: composition.frameRate, durationFrames: durationFrames, initialFrame: currentFrame, loopEnabled: loopEnabled)
    }

    private func togglePlayback() {
        if playbackDriver.isPlaying {
            playbackDriver.pause()
        } else {
            playbackDriver.play()
        }
    }

    private func handlePlaybackFrameChange(_ frame: Int) {
        guard let composition = activeComposition else { return }
        if !playbackDriver.isPlaying {
            currentTime = TimelineTimebase.seconds(for: frame, frameRate: composition.frameRate)
        }
        let activeClip = selectedTimelineClips.first { frame >= $0.startFrame && frame < $0.endFrame }
        if activeClip?.id != playbackClipID {
            seekSelectedMedia(to: frame, resumePlayback: playbackDriver.isPlaying)
        }
        if frame == 0 && loopEnabled && playbackDriver.isPlaying {
            audioMixPlayer?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            audioMixPlayer?.play()
        }
        scheduleActiveCompositionPreviewFrameLoad()
        let cacheCoverageStride = max(composition.frameRate / 4, 1)
        if frame.isMultiple(of: cacheCoverageStride) {
            refreshTimelineCacheCoverage()
        }
    }

    private func handlePlaybackStateChange(_ playing: Bool) {
        isPlaying = playing
        compositionPreviewPump.setMaximumConcurrentRequests(
            playing ? 1 : CompositionPreviewFramePump.maxInFlight
        )
        if playing {
            scheduleActiveCompositionPreviewFrameLoad()
            audioMixPlayer?.seek(to: CMTime(seconds: currentTime, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            audioMixPlayer?.play()
            player?.isMuted = audioMixPlayer != nil
            if let clip = selectedTimelineClips.first(where: { playbackDriver.frame >= $0.startFrame && playbackDriver.frame < $0.endFrame }) {
                player?.playImmediately(atRate: Float(clip.playbackRate))
            } else if selectedTimelineClips.isEmpty {
                player?.play()
            } else {
                player?.pause()
            }
        } else {
            if let composition = activeComposition {
                currentTime = TimelineTimebase.seconds(for: playbackDriver.frame, frameRate: composition.frameRate)
            }
            audioMixPlayer?.pause()
            player?.pause()
            schedulePrecompositionPrefetch(idle: true)
        }
    }

    private func scrubTimeline(to seconds: Double) {
        isScrubbingPreview = true
        compositionPreviewPump.cancelAll()
        frameCompositor.cancelActiveRender()
        playbackDriver.pause()
        player?.pause()
        isPlaying = false
        let frameRate = activeComposition?.frameRate ?? project.frameRate
        let frame = TimelineTimebase.frame(for: seconds, frameRate: frameRate)
        let maxFrame = max(TimelineTimebase.frame(for: timelineDuration, frameRate: frameRate) - 1, 0)
        let boundedFrame = min(max(frame, 0), maxFrame)
        if let previousPreviewScrubFrame {
            previewScrubDirection = boundedFrame < previousPreviewScrubFrame ? "backward-scrub" : "forward-scrub"
        } else {
            previewScrubDirection = "forward-scrub"
        }
        previousPreviewScrubFrame = boundedFrame
        currentTime = TimelineTimebase.seconds(for: boundedFrame, frameRate: frameRate)
        playbackDriver.seek(to: boundedFrame)
        audioMixPlayer?.seek(to: CMTime(seconds: currentTime, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        seekSelectedMedia(to: boundedFrame, resumePlayback: false)
    }

    private func seekTimeline(to seconds: Double) {
        isScrubbingPreview = false
        previousPreviewScrubFrame = nil
        previewScrubDirection = "forward-scrub"
        compositionPreviewPump.cancelAll()
        frameCompositor.cancelActiveRender()
        playbackDriver.pause()
        let frameRate = activeComposition?.frameRate ?? project.frameRate
        let frame = TimelineTimebase.frame(for: seconds, frameRate: frameRate)
        let boundedFrame = min(frame, max(TimelineTimebase.frame(for: timelineDuration, frameRate: frameRate) - 1, 0))
        let bounded = TimelineTimebase.seconds(for: boundedFrame, frameRate: frameRate)
        currentTime = bounded
        playbackDriver.seek(to: boundedFrame)
        audioMixPlayer?.seek(to: CMTime(seconds: bounded, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        frameCache.removeAll()
        previewCache.cancelPrefetch()
        cancelCompositionPrefetch()
        player?.pause()
        isPlaying = false
        seekSelectedMedia(to: boundedFrame, resumePlayback: false)
        schedulePrecompositionPrefetch(idle: false)
    }

    private func configurePlayer() {
        compositionPreviewPump.cancelAll()
        playbackDriver.pause()
        isPlaying = false
        frameCompositor.cancelActiveRender()
        removeLoopObserver()
        previewCache.cancelPrefetch()
        cancelCompositionPrefetch()
        frameCache.removeAll()
        guard let selectedAsset,
              selectedAsset.kind == .video || selectedAsset.kind == .audio,
              let url = try? repository.mediaURL(for: selectedAsset, projectID: project.id) else {
            selectedAssetHasAudio = false
            player?.pause()
            player = nil
            videoOutput = nil
            playerGeneration = UUID()
            playbackClipID = nil
            isPlaying = false
            configurePlaybackClock()
            schedulePrecompositionPrefetch()
            return
        }
        selectedAssetHasAudio = selectedAsset.kind == .audio
        if selectedAsset.kind == .video {
            let source = AVURLAsset(url: url)
            let inspectedAssetID = selectedAsset.id
            Task { @MainActor in
                do {
                    let audioTracks = try await source.loadTracks(withMediaType: .audio)
                    guard selectedAssetID == inspectedAssetID else { return }
                    selectedAssetHasAudio = !audioTracks.isEmpty
                } catch {
                    guard selectedAssetID == inspectedAssetID else { return }
                    selectedAssetHasAudio = false
                }
            }
        }
        player?.pause()
        let playerItem = AVPlayerItem(url: url)
        let output = selectedAsset.kind == .video ? AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]) : nil
        if let output { playerItem.add(output) }
        videoOutput = output
        let newPlayer = AVPlayer(playerItem: playerItem)
        player = newPlayer
        let frameRate = project.frameRate
        let generation = UUID()
        playerGeneration = generation
        loopObserver = newPlayer.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1.0 / Double(max(frameRate, 1)), preferredTimescale: 600), queue: .main) { time in
            MainActor.assumeIsolated {
                handlePlayerTime(time, frameRate: frameRate, generation: generation)
            }
        }
        if let selectedClip = selectedTimelineClips.first {
            playbackClipID = selectedClip.id
            currentTime = TimelineTimebase.seconds(for: selectedClip.startFrame, frameRate: frameRate)
            let sourceStart = TimelineTimebase.seconds(for: selectedClip.sourceStartFrame, frameRate: frameRate)
            newPlayer.seek(to: CMTime(seconds: sourceStart, preferredTimescale: 600))
        } else {
            playbackClipID = nil
            currentTime = 0
        }
        isPlaying = false
        configurePlaybackClock()
        schedulePrecompositionPrefetch()
    }

    private func removeLoopObserver() {
        if let loopObserver, let player { player.removeTimeObserver(loopObserver) }
        loopObserver = nil
    }


    private func trimTimelineClip(_ id: UUID, edge: TimelineTrimEdge, to frame: Int) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: {
                  $0.id == id || $0.clips.contains(where: { $0.id == id })
              }) else { return }

        if project.compositions[compositionIndex].layers[layerIndex].id == id,
           project.compositions[compositionIndex].layers[layerIndex].clips.isEmpty {
            var layer = project.compositions[compositionIndex].layers[layerIndex]
            let originalEnd = layer.endFrame
            switch edge {
            case .leading:
                layer.startFrame = min(max(frame, 0), max(originalEnd - 1, 0))
                layer.durationFrames = max(originalEnd - layer.startFrame, 1)
            case .trailing:
                layer.durationFrames = max(frame - layer.startFrame, 1)
            }
            project.compositions[compositionIndex].layers[layerIndex] = layer
        } else if let clipIndex = project.compositions[compositionIndex].layers[layerIndex].clips.firstIndex(where: { $0.id == id }) {
            let clip = project.compositions[compositionIndex].layers[layerIndex].clips[clipIndex]
            let trimmed: TimelineClip?
            switch edge {
            case .leading: trimmed = TimelineEngine.trimStart(clip, to: frame)
            case .trailing: trimmed = TimelineEngine.trimEnd(clip, to: frame)
            }
            guard let trimmed else { return }
            project.compositions[compositionIndex].layers[layerIndex].clips[clipIndex] = trimmed
            if compositionID == project.rootCompositionID,
               let projectClipIndex = project.clips.firstIndex(where: { $0.id == id }) {
                project.clips[projectClipIndex] = trimmed
            }
            let layerClips = project.compositions[compositionIndex].layers[layerIndex].clips
            let first = layerClips.map(\.startFrame).min() ?? 0
            let last = layerClips.map(\.endFrame).max() ?? first + 1
            project.compositions[compositionIndex].layers[layerIndex].startFrame = first
            project.compositions[compositionIndex].layers[layerIndex].durationFrames = max(last - first, 1)
        }

        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshAudioMix()
        refreshCompositionPreview(idle: false)
    }

    private func moveTimelineClip(_ id: UUID, to startFrame: Int, commit: Bool) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: {
                  $0.id == id || $0.clips.contains(where: { $0.id == id })
              }) else { return }

        if project.compositions[compositionIndex].layers[layerIndex].id == id,
           project.compositions[compositionIndex].layers[layerIndex].clips.isEmpty {
            project.compositions[compositionIndex].layers[layerIndex].startFrame = max(startFrame, 0)
        } else if let clipIndex = project.compositions[compositionIndex].layers[layerIndex].clips.firstIndex(where: { $0.id == id }) {
            var clip = project.compositions[compositionIndex].layers[layerIndex].clips[clipIndex]
            clip = TimelineEngine.move(clip, to: startFrame)
            project.compositions[compositionIndex].layers[layerIndex].clips[clipIndex] = clip
            if compositionID == project.rootCompositionID,
               let projectClipIndex = project.clips.firstIndex(where: { $0.id == id }) {
                project.clips[projectClipIndex] = clip
            }
        }

        let layerClips = project.compositions[compositionIndex].layers[layerIndex].clips
        if !layerClips.isEmpty {
            let first = layerClips.map(\.startFrame).min() ?? 0
            let last = layerClips.map(\.endFrame).max() ?? first + 1
            project.compositions[compositionIndex].layers[layerIndex].startFrame = first
            project.compositions[compositionIndex].layers[layerIndex].durationFrames = max(last - first, 1)
        }
        let maximumLayerEnd = project.compositions[compositionIndex].layers.map(\.endFrame).max() ?? 1
        if maximumLayerEnd > project.compositions[compositionIndex].durationFrames {
            project.compositions[compositionIndex].durationFrames = maximumLayerEnd
            if compositionID == project.rootCompositionID {
                project.duration = max(project.duration, TimelineTimebase.seconds(for: maximumLayerEnd, frameRate: project.compositions[compositionIndex].frameRate))
            }
        }
        if commit {
            TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
            store.save(project)
            refreshCompositionPreview(idle: false)
        }
    }

    private func reorderTimelineLayer(_ sourceID: UUID, before targetID: UUID) {
        guard sourceID != targetID else { return }
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }) else { return }

        let composition = project.compositions[compositionIndex]
        let isAudioLayer: (TimelineLayer) -> Bool = { layer in
            guard let mediaID = layer.sourceMediaID,
                  let asset = project.media.first(where: { $0.id == mediaID }) else { return false }
            return asset.kind == .audio
        }
        guard let sourceLayer = composition.layers.first(where: { $0.id == sourceID }),
              let targetLayer = composition.layers.first(where: { $0.id == targetID }),
              isAudioLayer(sourceLayer) == isAudioLayer(targetLayer) else { return }

        let visualOrder = composition.layers.filter { !isAudioLayer($0) }
            .sorted { $0.trackIndex == $1.trackIndex ? $0.id.uuidString < $1.id.uuidString : $0.trackIndex > $1.trackIndex }
            .map(\.id)
        let audioOrder = composition.layers.filter(isAudioLayer)
            .sorted { $0.trackIndex == $1.trackIndex ? $0.id.uuidString < $1.id.uuidString : $0.trackIndex > $1.trackIndex }
            .map(\.id)
        let displayOrder = visualOrder + audioOrder
        let groupOrder = isAudioLayer(sourceLayer) ? audioOrder : visualOrder
        guard let targetIndex = groupOrder.firstIndex(of: targetID) else { return }
        let destinationIndex = isAudioLayer(sourceLayer) ? visualOrder.count + targetIndex : targetIndex
        let reordered = TimelineEngine.reorderLayers(
            composition.layers,
            displayOrder: displayOrder,
            movingLayerID: sourceID,
            toIndex: destinationIndex
        )
        project.compositions[compositionIndex].layers = reordered

        if compositionID == project.rootCompositionID {
            let clipTrackIndices = Dictionary(
                uniqueKeysWithValues: reordered.flatMap(\.clips).map { ($0.id, $0.trackIndex) }
            )
            project.clips = project.clips.map { clip in
                var updated = clip
                updated.trackIndex = clipTrackIndices[clip.id] ?? clip.trackIndex
                return updated
            }
        }
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }


    private func returnToParentComposition() {
        guard let childID = activeCompositionID,
              let parent = project.compositions.first(where: { composition in
                  composition.layers.contains(where: { $0.precompositionID == childID })
              }),
              let parentLayer = parent.layers.first(where: { $0.precompositionID == childID }) else {
            activeCompositionID = project.rootCompositionID
            return
        }
        activeCompositionID = parent.id
        currentTime = TimelineTimebase.seconds(for: parentLayer.startFrame + currentFrame, frameRate: parent.frameRate)
        selectedAssetID = nil
        selectedAssetIDs.removeAll()
        configurePlayer()
    }


    private func parentSelectedLayers() {
        guard let parentID = selectedAssetID, selectedAssetIDs.count > 1 else {
            showNotice("Select at least two layers. The primary selected layer becomes the parent.")
            return
        }
        let children = selectedAssetIDs.subtracting([parentID])
        guard TimelineGraphEngine.parentLayers(in: &project, childLayerIDs: children, to: parentID, compositionID: activeCompositionID) else {
            showNotice("That parenting relationship would create a hierarchy cycle.")
            return
        }
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func createNullParentForSelectedLayer() {
        guard let childID = selectedAssetID,
              let nullID = TimelineGraphEngine.addElement(to: &project, source: .null, name: "Null Object", compositionID: activeCompositionID),
              TimelineGraphEngine.parentLayers(in: &project, childLayerIDs: [childID], to: nullID, compositionID: activeCompositionID) else { return }
        store.save(project)
        selectedAssetID = nullID
        selectedAssetIDs = [nullID]
        refreshCompositionPreview(idle: false)
    }

    private func unparentSelectedLayers() {
        guard !selectedAssetIDs.isEmpty else { return }
        TimelineGraphEngine.unparentLayers(in: &project, layerIDs: selectedAssetIDs, compositionID: activeCompositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func groupSelectedLayers() {
        guard let groupID = TimelineGraphEngine.groupLayers(in: &project, selectedLayerIDs: selectedAssetIDs, compositionID: activeCompositionID) else {
            showNotice("Select at least two layers to create a group.")
            return
        }
        store.save(project)
        selectedAssetID = groupID
        selectedAssetIDs = [groupID]
        isSelectionMode = false
        refreshCompositionPreview(idle: false)
    }

    private func precomposeSelected(matteMode: TimelineMatteMode?, excludeTopLayer: Bool) {
        guard selectedAssetIDs.count >= 2 else {
            showNotice("Select at least two layers to precompose.")
            return
        }
        let name = "Precomp \(project.compositions.count)"
        guard let compositionID = TimelineGraphEngine.precomposeProject(
            &project,
            selectedLayerIDs: selectedAssetIDs,
            name: name,
            compositionID: activeCompositionID,
            matteMode: matteMode,
            excludeTopLayer: excludeTopLayer
        ) else {
            showNotice("The selected layers could not be precomposed.")
            return
        }
        store.save(project)
        let newRevision = project.compositions.first(where: { $0.id == compositionID })?.revision ?? 0
        previewCache.invalidatePrecomposition(projectID: project.id, compositionID: compositionID, keeping: newRevision)
        let parentID = activeCompositionID ?? project.rootCompositionID
        selectedAssetIDs = Set(project.compositions.first(where: { $0.id == parentID })?.layers.filter { $0.precompositionID == compositionID }.map(\.id) ?? [])
        selectedAssetID = selectedAssetIDs.first
        isSelectionMode = false
        refreshCompositionPreview(idle: false)
    }

    private func removeGraphLayer(_ id: UUID) {
        let activeID = activeCompositionID ?? project.rootCompositionID
        guard let rootIndex = project.compositions.firstIndex(where: { $0.id == activeID }),
              let layer = project.compositions[rootIndex].layers.first(where: { $0.id == id }) else { return }
        project.compositions[rootIndex].layers.removeAll { $0.id == id }
        project.compositions[rootIndex].revision += 1
        if let compositionID = layer.precompositionID {
            let stillReferenced = project.compositions.contains { composition in
                composition.layers.contains { $0.precompositionID == compositionID }
            }
            if !stillReferenced { project.compositions.removeAll { $0.id == compositionID } }
        }
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: activeID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func refreshCompositionPreview(idle: Bool = true) {
        os_signpost(
            .event,
            log: Self.previewDisplayLog,
            name: "CompositionPreviewRefreshRequested",
            "idle=%d frame=%d revision=%d",
            idle ? 1 : 0,
            currentFrame,
            activeComposition?.revision ?? -1
        )
        compositionPreviewPump.cancelAll()
        frameCompositor.cancelActiveRender()
        cancelCompositionPrefetch()
        schedulePrecompositionPrefetch(idle: idle)
    }

    private func cancelCompositionPrefetch() {
        compositionPrefetchGeneration = UUID()
        compositionPrefetchTask?.cancel()
        compositionPrefetchTask = nil
        pendingCompositionPrefetchFrame = nil
    }

    private func schedulePrecompositionPrefetch(idle: Bool = true) {
        guard let active = activeComposition else { return }
        guard compositionPrefetchTask == nil else {
            pendingCompositionPrefetchFrame = currentFrame
            return
        }
        let cacheEnabled = cacheFramesWhenIdle
        if !cacheEnabled && (idle || playbackDriver.isPlaying) {
            if !playbackDriver.isPlaying { scheduleActiveCompositionPreviewFrameLoad() }
            return
        }
        var snapshot = project
        for index in snapshot.compositions.indices {
            snapshot.compositions[index].durationFrames = TimelineEngine.timelineDurationFrames(for: snapshot.compositions[index])
        }
        guard let active = snapshot.compositions.first(where: { $0.id == active.id }) else { return }
        let projectID = project.id
        let rootID = project.rootCompositionID
        let activeID = active.id
        let activeFrame = pendingCompositionPrefetchFrame ?? currentFrame
        pendingCompositionPrefetchFrame = nil
        let soloLayerID = self.soloLayerID
        let hiddenLayerID = self.hiddenLayerID
        let prefetchGeneration = UUID()
        compositionPrefetchGeneration = prefetchGeneration

        compositionPrefetchTask = Task(priority: .utility) { @MainActor in
            let coalescingDelay: UInt64 = idle && cacheEnabled ? 120_000_000 : (playbackDriver.isPlaying ? 0 : 40_000_000)
            try? await Task.sleep(nanoseconds: coalescingDelay)
            guard !Task.isCancelled, compositionPrefetchGeneration == prefetchGeneration, project.id == projectID else {
                if compositionPrefetchGeneration == prefetchGeneration { compositionPrefetchTask = nil }
                return
            }

            var targets: [UUID: (TimelineComposition, Int, UUID?, UUID?)] = [
                active.id: (active, activeFrame, soloLayerID, hiddenLayerID)
            ]
            for layer in active.layers where
                (soloLayerID == nil || layer.id == soloLayerID) && layer.id != hiddenLayerID {
                guard let childID = layer.precompositionID,
                      let child = snapshot.compositions.first(where: { $0.id == childID }) else { continue }
                let parentLocalFrame = max(activeFrame - layer.startFrame, 0)
                let childFrame = TimelineFrameScheduler.nestedCompositionFrame(
                    parentLocalFrame: parentLocalFrame,
                    parentFrameRate: active.frameRate,
                    nestedFrameRate: child.frameRate,
                    nestedDurationFrames: TimelineEngine.timelineDurationFrames(for: child)
                )
                targets[childID] = (child, childFrame, nil, nil)
            }

            var childID = activeID
            var childComposition = active
            var frameInChild = activeFrame
            while childID != rootID {
                guard let parent = snapshot.compositions.first(where: { composition in
                    composition.layers.contains(where: { $0.precompositionID == childID })
                }), let parentLayer = parent.layers.first(where: { $0.precompositionID == childID }) else { break }
                let parentLocalFrame = TimelineFrameScheduler.parentCompositionFrame(
                    nestedFrame: frameInChild,
                    parentFrameRate: parent.frameRate,
                    nestedFrameRate: childComposition.frameRate
                )
                let frameInParent = parentLayer.startFrame + parentLocalFrame
                if parent.id != rootID {
                    targets[parent.id] = (parent, frameInParent, nil, nil)
                }
                frameInChild = frameInParent
                childComposition = parent
                childID = parent.id
            }

            let orderedTargets = targets.values.sorted {
                if $0.0.id == active.id { return true }
                if $1.0.id == active.id { return false }
                return $0.0.id.uuidString < $1.0.id.uuidString
            }
            let compositor = frameCompositor
            for target in orderedTargets {
                if Task.isCancelled { break }
                let composition = target.0
                let startFrame = min(max(target.1, 0), max(composition.durationFrames - 1, 0))
                previewCache.invalidatePrecomposition(projectID: projectID, compositionID: composition.id, keeping: composition.revision)
                await compositor.preRender(
                    composition: composition,
                    project: snapshot,
                    repository: repository,
                    cache: previewCache,
                    startFrame: startFrame,
                    frameCount: composition.id == active.id
                        ? (playbackDriver.isPlaying
                            ? min(
                                max(composition.frameRate / 2, 12),
                                ProcessInfo.processInfo.physicalMemory <= 4 * 1_024 * 1_024 * 1_024 ? 12 : 26
                            )
: (cacheEnabled && idle
                                ? min(
                                    max(composition.frameRate / 2, 12),
                                    ProcessInfo.processInfo.physicalMemory <= 4 * 1_024 * 1_024 * 1_024 ? 12 : 26
                                )
                                : 1))
                        : (cacheEnabled
                            ? (idle ? 8 : (playbackDriver.isPlaying ? min(max(composition.frameRate / 3, 8), 12) : 2))
                            : 1),
                    soloLayerID: target.2,
                    hiddenLayerID: target.3,
                    isRealTimePlayback: playbackDriver.isPlaying
                )
            }
            guard compositionPrefetchGeneration == prefetchGeneration else { return }
            refreshTimelineCacheCoverage()
            scheduleActiveCompositionPreviewFrameLoad()
            compositionPrefetchTask = nil
            if pendingCompositionPrefetchFrame != nil {
                schedulePrecompositionPrefetch(idle: false)
            }
        }
    }

    private func refreshTimelineCacheCoverage() {
        let refreshID = UUID()
        cacheCoverageRefreshID = refreshID
        guard let composition = activeComposition else {
            timelineCacheCoverageStore.ranges = []
            return
        }
        let projectID = project.id
        let compositionID = composition.id
        let revision = composition.revision
        let frameCount = TimelineEngine.timelineDurationFrames(for: composition)
        let snapshot = project
        let variant = frameCompositor.activeCacheVariant(
            for: composition,
            project: snapshot,
            soloLayerID: soloLayerID,
            hiddenLayerID: hiddenLayerID
        )
        let previewIdentity = activeCompositionPreviewIdentityKey
        Task { @MainActor in
            let ranges = await previewCache.cacheCoverage(
                projectID: projectID,
                compositionID: compositionID,
                revision: revision,
                frameCount: frameCount,
                cacheVariant: variant,
                includeDisk: !playbackDriver.isPlaying
            )
            guard cacheCoverageRefreshID == refreshID,
                  project.id == projectID,
                  activeComposition?.id == compositionID,
                  activeComposition?.revision == revision,
                  TimelineEngine.timelineDurationFrames(for: activeComposition ?? composition) == frameCount,
                  activeCompositionPreviewIdentityKey == previewIdentity,
                  let currentComposition = activeComposition,
                  frameCompositor.activeCacheVariant(
                    for: currentComposition,
                    project: project,
                    soloLayerID: soloLayerID,
                    hiddenLayerID: hiddenLayerID
                  ) == variant else { return }
            timelineCacheCoverageStore.ranges = ranges
        }
    }

    private func handleProjectHistoryChange(_ updatedProject: EditorProject) {
        if isApplyingHistory {
            isApplyingHistory = false
        } else {
            timelineHistory.record(lastHistoryProject)
        }
        lastHistoryProject = updatedProject
    }

    private func undoTimelineEdit() {
        guard let snapshot = timelineHistory.undo(current: project) else { return }
        isApplyingHistory = true
        project = snapshot
        selectedAssetID = nil
        selectedAssetIDs.removeAll()
        isSelectionMode = false
        store.save(project)
        refreshAudioMix()
        refreshCompositionPreview(idle: false)
    }

    private func redoTimelineEdit() {
        guard let snapshot = timelineHistory.redo(current: project) else { return }
        isApplyingHistory = true
        project = snapshot
        selectedAssetID = nil
        selectedAssetIDs.removeAll()
        isSelectionMode = false
        store.save(project)
        refreshAudioMix()
        refreshCompositionPreview(idle: false)
    }

    private func editSelectedClip(_ action: String) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == selectedAssetID }),
              let clipIndex = project.compositions[compositionIndex].layers[layerIndex].clips.firstIndex(where: {
                  currentFrame >= $0.startFrame && currentFrame <= $0.endFrame
              }) else {
            showNotice("Move the playhead onto the selected clip before trimming or splitting.")
            return
        }

        let clip = project.compositions[compositionIndex].layers[layerIndex].clips[clipIndex]
        switch action {
        case "Cut From Left":
            guard let trimmed = TimelineEngine.trimStart(clip, to: currentFrame) else {
                showNotice("The playhead must be inside the clip to trim its start.")
                return
            }
            project.compositions[compositionIndex].layers[layerIndex].clips[clipIndex] = trimmed
        case "Cut From Right":
            guard let trimmed = TimelineEngine.trimEnd(clip, to: currentFrame) else {
                showNotice("The playhead must be after the clip's first frame.")
                return
            }
            project.compositions[compositionIndex].layers[layerIndex].clips[clipIndex] = trimmed
        case "Split From Center":
            guard let splitLayerID = TimelineEngine.splitClipIntoNewLayer(
                clip.id,
                at: currentFrame,
                in: &project.compositions[compositionIndex]
            ) else {
                showNotice("The playhead must be inside the clip to split it.")
                return
            }
            let originalMediaID = project.compositions[compositionIndex].layers[layerIndex].sourceMediaID
            if let splitMediaID = project.compositions[compositionIndex].layers
                .first(where: { $0.id == splitLayerID })?.sourceMediaID,
               let originalMediaID,
               let sourceAsset = project.media.first(where: { $0.id == originalMediaID }) {
                var splitAsset = sourceAsset
                splitAsset.id = splitMediaID
                splitAsset.originalName = "\(sourceAsset.originalName) Split"
                project.media.append(splitAsset)
            }
            if compositionID == project.rootCompositionID {
                project.clips = project.compositions[compositionIndex].layers.flatMap(\.clips)
            }
            selectedAssetID = splitLayerID
            selectedAssetIDs = [splitLayerID]
            isSelectionMode = false
            TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
            store.save(project)
            refreshAudioMix()
            refreshCompositionPreview(idle: false)
            return
        default:
            return
        }

        let clips = project.compositions[compositionIndex].layers[layerIndex].clips
        let first = clips.map(\.startFrame).min() ?? 0
        let last = clips.map(\.endFrame).max() ?? first + 1
        project.compositions[compositionIndex].layers[layerIndex].startFrame = first
        project.compositions[compositionIndex].layers[layerIndex].durationFrames = max(last - first, 1)
        if compositionID == project.rootCompositionID {
            let updatedByID = Dictionary(uniqueKeysWithValues: clips.map { ($0.id, $0) })
            project.clips.removeAll { $0.mediaID == project.compositions[compositionIndex].layers[layerIndex].sourceMediaID && !updatedByID.keys.contains($0.id) }
            project.clips = project.clips.map { updatedByID[$0.id] ?? $0 }
            project.clips.append(contentsOf: clips.filter { clip in !project.clips.contains(where: { $0.id == clip.id }) })
        }
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }


    private func addCurrentKeyframe(interpolation: TimelineInterpolation = .easeInOut) {
        guard let layerID = selectedAssetID,
              let compositionIndex = project.compositions.firstIndex(where: { $0.id == (activeCompositionID ?? project.rootCompositionID) }) else { return }
        var composition = project.compositions[compositionIndex]
        let frame = TimelineTimebase.frame(for: currentTime, frameRate: composition.frameRate)
        let targetLayerIDs: Set<UUID>
        if project.editingSettings.keyframeAllLayers {
            targetLayerIDs = Set(composition.layers.filter { !$0.isLocked }.map(\.id))
        } else {
            guard let selectedLayer = composition.layers.first(where: { $0.id == layerID }),
                  !selectedLayer.isLocked else {
                showNotice("Unlock the selected layer before adding keyframes.")
                return
            }
            targetLayerIDs = [layerID]
        }
        guard !targetLayerIDs.isEmpty else {
            showNotice("There are no unlocked layers to keyframe.")
            return
        }
        for index in composition.layers.indices where targetLayerIDs.contains(composition.layers[index].id) {
            composition.layers[index] = TimelineEngine.addTransformKeyframes(
                to: composition.layers[index],
                at: frame,
                interpolation: interpolation
            )
        }
        composition.revision += 1
        project.compositions[compositionIndex] = composition
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: composition.id)
        store.save(project)
        showKeyframeTracks = true
        refreshCompositionPreview(idle: false)
    }

    private func addMarker() {
        project.markers = TimelineEngine.toggleMarker(project.markers, at: currentFrame)
        store.save(project)
    }

    private func jumpToMarker(_ direction: Int) {
        let frames = project.markers.map(\.frame).sorted()
        let target = direction < 0 ? frames.last(where: { $0 < currentFrame }) : frames.first(where: { $0 > currentFrame })
        if let target { seekTimeline(to: TimelineTimebase.seconds(for: target, frameRate: project.frameRate)) }
        else if direction < 0 { seekTimeline(to: 0) }
    }

    private func handleLayerAction(_ action: String) {
        switch action {
        case "Speed":
            showingSpeedSettings = true
        case "Edit Text":
            showingTextSettings = true
        case "Move and Transform":
            showingTransformSettings = true
        case "Volume":
            showingAudioSettings = true
        case "Cut From Left", "Split From Center", "Cut From Right":
            editSelectedClip(action)
        case "Open Precomposition":
            guard let compositionID = selectedAsset?.compositionID else { return }
            activeCompositionID = compositionID
            selectedAssetID = nil
            selectedAssetIDs.removeAll()
            currentTime = 0
            configurePlayer()
            schedulePrecompositionPrefetch()
        case "Add Keyframe":
            addCurrentKeyframe()
        case "Effects":
            showingEffectsPanel = true
        case "Blending and Opacity":
            showingBlendSettings = true
        case "Edit Shape":
            showingShapeSettings = true
        case "Border and Shadow":
            showingAppearanceSettings = true
        case "Presets":
            showingPresetSettings = true
        default:
            showNotice("\(action) is not available yet.")
        }
    }

    private func precomposeSelectedLayers() {
        guard selectedAssetIDs.count >= 2 else {
            showNotice("Select at least two layers to create a precomposition.")
            return
        }
        let compositionID = activeCompositionID ?? project.rootCompositionID
        let selectedNames = activeComposition?.layers
            .filter { selectedAssetIDs.contains($0.id) }
            .sorted { $0.trackIndex < $1.trackIndex }
            .map(\.name) ?? []
        let name = selectedNames.first.map { "\($0) Precomp" } ?? "Precomposition"
        guard let nestedID = TimelineGraphEngine.precomposeProject(
            &project,
            selectedLayerIDs: selectedAssetIDs,
            name: name,
            compositionID: compositionID
        ) else {
            showNotice("The selected layers could not be precomposed.")
            return
        }
        guard let replacement = project.compositions.first(where: { $0.id == compositionID })?
            .layers.first(where: { $0.precompositionID == nestedID }) else {
            showNotice("The precomposition was created, but its parent layer could not be selected.")
            return
        }
        selectedAssetID = replacement.id
        selectedAssetIDs = [replacement.id]
        isSelectionMode = false
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func duplicateSelectedLayer() {
        guard let selectedAssetID else { return }
        selectedAssetIDs = [selectedAssetID]
        duplicateSelectedLayers()
    }

    private func copySelectedLayer() {
        copiedAsset = selectedAsset
        if copiedAsset != nil { showNotice("Layer copied. Use Paste Layer to create another layer referencing the same imported media.") }
    }

    private func pasteLayer() {
        guard var copy = copiedAsset else { return }
        copy.id = UUID()
        copy.originalName = "\(copy.originalName) Copy"
        project.media.append(copy)
        store.save(project)
        selectedAssetID = copy.id
    }

    private func copyStyle() {
        copiedStyleColor = selectedAsset?.labelColor
        showNotice("Layer label style copied.")
    }

    private func pasteStyle() {
        guard let copiedStyleColor = copiedStyleColor else { return }
        guard let selectedAssetID = selectedAssetID else { return }
        guard let index = project.media.firstIndex(where: { $0.id == selectedAssetID }) else { return }
        project.media[index].labelColor = copiedStyleColor
        store.save(project)
        showNotice("Copied layer label style applied.")
    }

    private func moveSelectedLayer(by direction: Int) {
        guard let id = selectedAssetID,
              let compositionIndex = project.compositions.firstIndex(where: { $0.id == (activeCompositionID ?? project.rootCompositionID) }),
              let index = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == id }) else { return }
        let target = direction > 0 ? index - 1 : index + 1
        guard project.compositions[compositionIndex].layers.indices.contains(target) else { return }
        project.compositions[compositionIndex].layers.swapAt(index, target)
        for index in project.compositions[compositionIndex].layers.indices {
            project.compositions[compositionIndex].layers[index].trackIndex = index
        }
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: project.compositions[compositionIndex].id)
        store.save(project)
    }

    private func deleteSelectedLayer() {
        guard let asset = selectedAsset else { return }
        if [.precomposition, .shape, .text].contains(asset.kind) {
            removeGraphLayer(asset.id)
        } else if let source = project.media.first(where: { $0.id == asset.id }) {
            if copiedAsset?.relativePath == source.relativePath { copiedAsset = nil }
            removeGraphLayer(asset.id)
            project = store.removeMedia(source, from: project)
        }
        selectedAssetID = nil
        layerHidden = false
        layerSolo = false
        layerLocked = false
    }

    private func replaceSelectedMedia() {
        guard let selectedAsset, [.video, .image, .audio].contains(selectedAsset.kind) else { return }
        replaceTargetID = selectedAssetID
        showingImportSourceDialog = true
    }

    private func loadAudioWaveforms() {
        let activeAudioIDs = Set((activeComposition?.layers ?? []).compactMap { layer -> UUID? in
            guard layer.source == .media,
                  let mediaID = layer.sourceMediaID,
                  project.media.first(where: { $0.id == mediaID })?.kind == .audio else { return nil }
            return mediaID
        })

        for id in Array(waveformTasks.keys) where !activeAudioIDs.contains(id) {
            waveformTasks[id]?.cancel()
            waveformTasks[id] = nil
            waveformTaskTokens[id] = nil
            audioWaveforms[id] = nil
        }

        for mediaID in activeAudioIDs where audioWaveforms[mediaID] == nil && waveformTasks[mediaID] == nil {
            guard let asset = project.media.first(where: { $0.id == mediaID }),
                  let url = try? repository.mediaURL(for: asset, projectID: project.id) else { continue }
            let token = UUID()
            waveformTaskTokens[mediaID] = token
            waveformTasks[mediaID] = Task { @MainActor in
                defer {
                    if waveformTaskTokens[mediaID] == token {
                        waveformTasks[mediaID] = nil
                        waveformTaskTokens[mediaID] = nil
                    }
                }
                do {
                    let waveform = try await AudioWaveformService().waveform(for: url)
                    guard !Task.isCancelled, waveformTaskTokens[mediaID] == token else { return }
                    audioWaveforms[mediaID] = waveform
                } catch {
                    if !Task.isCancelled, waveformTaskTokens[mediaID] == token {
                        audioWaveforms[mediaID] = nil
                    }
                }
            }
        }
    }

    private func extractAudioFromSelectedVideo() {
        guard let videoAsset = selectedAsset, videoAsset.kind == .video,
              let mediaRecord = project.media.first(where: { $0.id == videoAsset.id }),
              let sourceURL = try? repository.mediaURL(for: mediaRecord, projectID: project.id),
              let compositionIndex = project.compositions.firstIndex(where: { $0.id == (activeCompositionID ?? project.rootCompositionID) }),
              let videoLayerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == videoAsset.id }) else {
            showNotice("Select a video layer with an available source file.")
            return
        }

        let compositionID = project.compositions[compositionIndex].id
        let videoLayer = project.compositions[compositionIndex].layers[videoLayerIndex]
        let mediaDirectory: URL
        do {
            mediaDirectory = try repository.mediaDirectory(for: project.id)
        } catch {
            showNotice("Audio extraction could not prepare project storage: \(error.localizedDescription)")
            return
        }
        let fileName = UUID().uuidString + ".m4a"
        let outputURL = mediaDirectory.appendingPathComponent(fileName)
        audioExtractionTask?.cancel()
        audioExtractionGeneration = UUID()
        let extractionGeneration = audioExtractionGeneration
        audioExtractionTask = Task { @MainActor in
            do {
                try await AudioExtractionService().extractAudio(from: sourceURL, to: outputURL)
                guard !Task.isCancelled,
                      extractionGeneration == audioExtractionGeneration,
                      let currentCompositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
                      let currentVideoLayerIndex = project.compositions[currentCompositionIndex].layers.firstIndex(where: { $0.id == videoLayer.id }) else {
                    try? FileManager.default.removeItem(at: outputURL)
                    return
                }

                let audioAsset = MediaAsset(
                    originalName: URL(fileURLWithPath: videoAsset.originalName).deletingPathExtension().lastPathComponent + " Audio.m4a",
                    relativePath: "Media/\(fileName)",
                    kind: .audio,
                    labelColor: videoAsset.labelColor
                )
                let sourceClips = videoLayer.clips.isEmpty
                    ? [TimelineClip(mediaID: videoAsset.id, trackIndex: videoLayer.trackIndex,
                        startFrame: videoLayer.startFrame, durationFrames: videoLayer.durationFrames)]
                    : videoLayer.clips
                let nextTrack = (project.compositions[currentCompositionIndex].layers.map(\.trackIndex).max() ?? -1) + 1
                let audioClips = sourceClips.map { source -> TimelineClip in
                    var clip = source
                    clip.id = UUID()
                    clip.mediaID = audioAsset.id
                    clip.trackIndex = nextTrack
                    return clip
                }
                let audioStart = audioClips.map(\.startFrame).min() ?? videoLayer.startFrame
                let audioEnd = audioClips.map(\.endFrame).max() ?? videoLayer.endFrame
                let originalAudioSettings = videoLayer.audioSettings ?? TimelineAudioSettings()
                project.compositions[currentCompositionIndex].layers[currentVideoLayerIndex].audioSettings = TimelineAudioSettings(
                    volume: originalAudioSettings.volume,
                    isMuted: true,
                    fadeInFrames: originalAudioSettings.fadeInFrames,
                    fadeOutFrames: originalAudioSettings.fadeOutFrames
                )
                let audioLayer = TimelineLayer(
                    id: audioAsset.id,
                    name: audioAsset.originalName,
                    trackIndex: nextTrack,
                    source: .media,
                    sourceMediaID: audioAsset.id,
                    clips: audioClips,
                    startFrame: audioStart,
                    durationFrames: max(audioEnd - audioStart, 1),
                    audioSettings: originalAudioSettings
                )
                project.media.append(audioAsset)
                project.compositions[currentCompositionIndex].layers.append(audioLayer)
                if compositionID == project.rootCompositionID {
                    project.clips.append(contentsOf: audioClips)
                }
                TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
                selectedAssetID = audioAsset.id
                selectedAssetIDs = [audioAsset.id]
                isSelectionMode = false
                store.save(project)
                refreshAudioMix()
                loadAudioWaveforms()
                refreshCompositionPreview(idle: false)
                showNotice("Audio extracted to a new track. The original video layer's audio has been muted to prevent duplicate playback.")
            } catch {
                try? FileManager.default.removeItem(at: outputURL)
                if extractionGeneration == audioExtractionGeneration, !Task.isCancelled {
                    showNotice(error.localizedDescription)
                }
            }
            if extractionGeneration == audioExtractionGeneration {
                audioExtractionTask = nil
            }
        }
    }

    private func showMediaInformation() {
        guard let asset = selectedAsset else { return }
        mediaInformationAsset = asset
    }

    private func chooseTool(_ tool: EditorTool) {
        selectedTool = tool
        switch tool {
        case .shape:
            showingShapePicker = true
        case .text:
            addTextLayer()
        case .media, .audio, .select:
            break
        case .elements:
            showingElementsPanel = true
        case .effects:
            showingMore = true
        }
    }

    private func updateSelectedLayerBlendSettings(_ mode: TimelineBlendMode, _ opacity: Double) {
        guard let id = selectedAssetID else { return }
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let index = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[index].layers.firstIndex(where: { $0.id == id }) else { return }
        project.compositions[index].layers[layerIndex].blendMode = mode
        project.compositions[index].layers[layerIndex].transform.opacity = min(max(opacity.isFinite ? opacity : 100, 0), 100)
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func updateSelectedClipSpeed(_ requestedRate: Double) {
        let rate = min(max(requestedRate.isFinite ? requestedRate : 1, 0.25), 4)
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerID = selectedAssetID,
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == layerID }) else { return }
        var layer = project.compositions[compositionIndex].layers[layerIndex]
        guard let clipIndex = layer.clips.firstIndex(where: { currentFrame >= $0.startFrame && currentFrame < $0.endFrame })
                ?? layer.clips.indices.first else { return }
        var clip = layer.clips[clipIndex]
        let oldSourceFrameSpan = max(
            Int((Double(max(clip.durationFrames - 1, 0)) * clip.playbackRate).rounded()) + 1,
            1
        )
        let destinationDuration = max(
            Int(ceil((Double(oldSourceFrameSpan) - 0.5) / rate)),
            1
        )
        clip.playbackRate = rate
        clip.durationFrames = destinationDuration
        clip.durationFrames = min(clip.durationFrames, clip.maximumPlayableDurationFrames)
        guard clip.durationFrames > 0 else { return }
        layer.clips[clipIndex] = clip
        let firstFrame = layer.clips.map(\.startFrame).min() ?? clip.startFrame
        let lastFrame = layer.clips.map(\.endFrame).max() ?? clip.endFrame
        layer.startFrame = firstFrame
        layer.durationFrames = max(lastFrame - firstFrame, 1)
        project.compositions[compositionIndex].layers[layerIndex] = layer
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)

        if compositionID == project.rootCompositionID, let mediaID = layer.sourceMediaID {
            let updatedByID = Dictionary(uniqueKeysWithValues: layer.clips.map { ($0.id, $0) })
            project.clips.removeAll { $0.mediaID == mediaID && !updatedByID.keys.contains($0.id) }
            project.clips = project.clips.map { updatedByID[$0.id] ?? $0 }
            project.clips.append(contentsOf: layer.clips.filter { clip in !project.clips.contains(where: { $0.id == clip.id }) })
        }
        store.save(project)
        refreshAudioMix()
        refreshCompositionPreview(idle: false)
        if playbackDriver.isPlaying {
            player?.playImmediately(atRate: Float(rate))
        }
    }

    private func updateSelectedLayerAudioSettings(_ settings: TimelineAudioSettings) {
        guard let id = selectedAssetID else { return }
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let index = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[index].layers.firstIndex(where: { $0.id == id }) else { return }
        var layer = project.compositions[index].layers[layerIndex]
        let previous = layer.audioSettings ?? TimelineAudioSettings()
        var updated = settings
        let localFrame = max(currentFrame - layer.startFrame, 0)
        if previous.volume != settings.volume,
           autoKeyframeEnabled || (updated.volumeKeyframes ?? []).contains(where: { $0.property == "audioVolume" }) {
            updated.volumeKeyframes = TimelineGraphEngine.addKeyframe(
                updated.volumeKeyframes ?? [],
                property: "audioVolume",
                frame: localFrame,
                values: [settings.volume],
                interpolation: .easeInOut
            )
        }
        layer.audioSettings = updated
        project.compositions[index].layers[layerIndex] = layer
        store.save(project)
        refreshAudioMix()
    }

    private func updateSelectedLayerPackageEffects(_ effects: [TimelinePackageEffect]) {
        guard let id = selectedAssetID else { return }
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let index = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[index].layers.firstIndex(where: { $0.id == id }) else { return }
        var layer = project.compositions[index].layers[layerIndex]
        let previousEffects = layer.packageEffects ?? []
        var updatedEffects = effects
        let localFrame = max(currentFrame - layer.startFrame, 0)
        for effectIndex in updatedEffects.indices {
            guard let previous = previousEffects.first(where: { $0.id == updatedEffects[effectIndex].id }) else { continue }
            let changedParameters = updatedEffects[effectIndex].parameters.filter { name, value in
                previous.parameters[name] != value
            }
            guard !changedParameters.isEmpty else { continue }
            var keyframes = updatedEffects[effectIndex].keyframes ?? []
            for (name, value) in changedParameters where autoKeyframeEnabled || keyframes.contains(where: { $0.property == name }) {
                keyframes = TimelineGraphEngine.addKeyframe(
                    keyframes,
                    property: name,
                    frame: localFrame,
                    values: [value],
                    interpolation: .easeInOut
                )
            }
            updatedEffects[effectIndex].keyframes = keyframes.isEmpty ? nil : keyframes
        }
        layer.packageEffects = updatedEffects
        project.compositions[index].layers[layerIndex] = layer
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func updateSelectedLayerEffects(_ effects: [TimelineEffect]) {
        guard let id = selectedAssetID else { return }
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard
              let index = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[index].layers.firstIndex(where: { $0.id == id }) else { return }
        project.compositions[index].layers[layerIndex].effects = effects
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func addShapeLayer(_ kind: TimelineShapeKind) {
        guard let id = TimelineGraphEngine.addShape(to: &project, kind: kind, name: kind.title, compositionID: activeCompositionID) else { return }
        store.save(project)
        selectedAssetID = id
        selectedAssetIDs = [id]
        isSelectionMode = false
        refreshCompositionPreview(idle: false)
        layerHidden = false
        layerSolo = false
    }

    private func addTextLayer() {
        guard let id = TimelineGraphEngine.addTextLayer(to: &project, text: "Text", compositionID: activeCompositionID) else { return }
        store.save(project)
        selectedAssetID = id
        selectedAssetIDs = [id]
        isSelectionMode = false
        showingTextSettings = true
    }

    private func applyLayerPreset(_ preset: TimelineLayerPreset) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == selectedAssetID }) else { return }
        var layer = project.compositions[compositionIndex].layers[layerIndex]
        layer.transform = preset.transform
        layer.border = preset.border
        layer.shadow = preset.shadow
        layer.blendMode = preset.blendMode
        layer.effects = preset.effects
        layer.packageEffects = preset.packageEffects
        if layer.source == .shape, let shape = preset.shape {
            layer.shape = shape
        }
        if layer.source == .text, let textStyle = preset.textStyle {
            layer.textStyle = textStyle
        }
        project.compositions[compositionIndex].layers[layerIndex] = layer
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshAudioMix()
        refreshCompositionPreview(idle: false)
    }

    private func previewSelectedLayerAppearance(
        _ border: TimelineLayerBorder?,
        _ shadow: TimelineLayerShadow?,
        _ blendMode: TimelineBlendMode,
        _ opacity: Double
    ) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == selectedAssetID }) else { return }
        project.compositions[compositionIndex].layers[layerIndex].border = border
        project.compositions[compositionIndex].layers[layerIndex].shadow = shadow
        project.compositions[compositionIndex].layers[layerIndex].blendMode = blendMode
        project.compositions[compositionIndex].layers[layerIndex].transform.opacity = min(max(opacity.isFinite ? opacity : 100, 0), 100)
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        refreshCompositionPreview(idle: false)
    }

    private func updateSelectedLayerAppearance(
        _ border: TimelineLayerBorder?,
        _ shadow: TimelineLayerShadow?,
        _ blendMode: TimelineBlendMode,
        _ opacity: Double
    ) {
        previewSelectedLayerAppearance(border, shadow, blendMode, opacity)
        store.save(project)
    }

    private func previewSelectedShape(_ shape: TimelineShape) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == selectedAssetID }) else { return }
        project.compositions[compositionIndex].layers[layerIndex].shape = shape
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        refreshCompositionPreview(idle: false)
    }

    private func updateSelectedShape(_ shape: TimelineShape, baseline: TimelineShape? = nil) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == selectedAssetID }) else { return }
        var layer = project.compositions[compositionIndex].layers[layerIndex]
        var updatedShape = shape
        let previousOperators = baseline?.operators ?? layer.shape?.operators ?? []
        let localFrame = max(currentFrame - layer.startFrame, 0)
        if var operators = updatedShape.operators {
            for operatorIndex in operators.indices {
                guard let previous = previousOperators.first(where: { $0.id == operators[operatorIndex].id }) else { continue }
                let current = operators[operatorIndex]
                var keyframes = current.keyframes ?? []
                if previous.startPercent != current.startPercent,
                   autoKeyframeEnabled || keyframes.contains(where: { $0.property == "trimStart" }) {
                    keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: "trimStart", frame: localFrame, values: [current.startPercent], interpolation: .easeInOut)
                }
                if previous.endPercent != current.endPercent,
                   autoKeyframeEnabled || keyframes.contains(where: { $0.property == "trimEnd" }) {
                    keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: "trimEnd", frame: localFrame, values: [current.endPercent], interpolation: .easeInOut)
                }
                if previous.offsetPercent != current.offsetPercent,
                   autoKeyframeEnabled || keyframes.contains(where: { $0.property == "trimOffset" }) {
                    keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: "trimOffset", frame: localFrame, values: [current.offsetPercent], interpolation: .easeInOut)
                }
                operators[operatorIndex].keyframes = keyframes.isEmpty ? nil : keyframes
            }
            updatedShape.operators = operators
        }
        layer.shape = updatedShape
        project.compositions[compositionIndex].layers[layerIndex] = layer
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func updateSelectedTimeRemap(
        _ keyframes: [TimelineKeyframe]?,
        _ interpolation: TimelineTimeRemapInterpolation
    ) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == selectedAssetID }) else { return }
        let normalized = keyframes?.map { keyframe -> TimelineKeyframe in
            var updated = keyframe
            updated.property = "timeRemap"
            return updated
        }.sorted { $0.frame < $1.frame }
        project.compositions[compositionIndex].layers[layerIndex].timeRemapKeyframes = normalized?.isEmpty == false ? normalized : nil
        project.compositions[compositionIndex].layers[layerIndex].timeRemapInterpolation = normalized?.isEmpty == false ? interpolation : nil
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func previewSelectedKeyframes(_ keyframes: [TimelineKeyframe]) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == selectedAssetID }) else { return }
        project.compositions[compositionIndex].layers[layerIndex].keyframes = keyframes
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        refreshCompositionPreview(idle: false)
    }

    private func updateSelectedKeyframes(_ keyframes: [TimelineKeyframe]) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == selectedAssetID }) else { return }
        project.compositions[compositionIndex].layers[layerIndex].keyframes = keyframes.sorted {
            $0.frame == $1.frame ? $0.property < $1.property : $0.frame < $1.frame
        }
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func previewSelectedLayerTransform(_ transform: TimelineTransform) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == selectedAssetID }) else { return }
        project.compositions[compositionIndex].layers[layerIndex].transform = transform
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        refreshCompositionPreview(idle: false)
    }

    private func updateSelectedLayerTransform(
        _ transform: TimelineTransform,
        _ editedKeyframes: [TimelineKeyframe],
        baseline: TimelineTransform? = nil
    ) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == selectedAssetID }) else { return }
        var layer = project.compositions[compositionIndex].layers[layerIndex]
        let previous = baseline ?? layer.transform
        let localFrame = max(currentFrame - layer.startFrame, 0)
        var keyframes = editedKeyframes

        func shouldKeyframe(_ property: String, changed: Bool) -> Bool {
            changed && (autoKeyframeEnabled || keyframes.contains(where: { $0.property == property }))
        }
        if shouldKeyframe("anchor", changed: previous.anchorX != transform.anchorX || previous.anchorY != transform.anchorY) {
            keyframes = TimelineGraphEngine.addKeyframe(
                keyframes, property: "anchor", frame: localFrame,
                values: [transform.anchorX, transform.anchorY], interpolation: .easeInOut
            )
        }
        if shouldKeyframe("position", changed: previous.positionX != transform.positionX || previous.positionY != transform.positionY) {
            keyframes = TimelineGraphEngine.addKeyframe(
                keyframes, property: "position", frame: localFrame,
                values: [transform.positionX, transform.positionY], interpolation: .easeInOut
            )
        }
        if shouldKeyframe("scale", changed: previous.scaleX != transform.scaleX || previous.scaleY != transform.scaleY) {
            keyframes = TimelineGraphEngine.addKeyframe(
                keyframes, property: "scale", frame: localFrame,
                values: [transform.scaleX, transform.scaleY], interpolation: .easeInOut
            )
        }
        if shouldKeyframe("rotation", changed: previous.rotation != transform.rotation) {
            keyframes = TimelineGraphEngine.addKeyframe(
                keyframes, property: "rotation", frame: localFrame,
                values: [transform.rotation], interpolation: .easeInOut
            )
        }
        if shouldKeyframe("opacity", changed: previous.opacity != transform.opacity) {
            keyframes = TimelineGraphEngine.addKeyframe(
                keyframes, property: "opacity", frame: localFrame,
                values: [transform.opacity], interpolation: .easeInOut
            )
        }

        layer.transform = transform
        layer.keyframes = keyframes.sorted {
            $0.frame == $1.frame ? $0.property < $1.property : $0.frame < $1.frame
        }
        project.compositions[compositionIndex].layers[layerIndex] = layer
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
    }

    private func previewSelectedTextSettings(_ text: String, _ style: TimelineTextStyle, _ animators: [TimelineTextAnimator]) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == selectedAssetID }) else { return }
        var layer = project.compositions[compositionIndex].layers[layerIndex]
        let value = text.trimmingCharacters(in: .newlines)
        layer.text = value
        layer.name = value.isEmpty ? "Text" : String(value.prefix(32))
        layer.textStyle = style
        layer.textAnimators = animators.isEmpty ? nil : animators
        project.compositions[compositionIndex].layers[layerIndex] = layer
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        refreshCompositionPreview(idle: false)
    }

    private func updateSelectedTextSettings(
        _ text: String,
        _ style: TimelineTextStyle,
        _ animators: [TimelineTextAnimator],
        baselineAnimators: [TimelineTextAnimator]? = nil
    ) {
        let compositionID = activeCompositionID ?? project.rootCompositionID
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }),
              let layerIndex = project.compositions[compositionIndex].layers.firstIndex(where: { $0.id == selectedAssetID }) else { return }
        var layer = project.compositions[compositionIndex].layers[layerIndex]
        let value = text.trimmingCharacters(in: .newlines)
        let previousAnimators = baselineAnimators ?? layer.textAnimators ?? []
        var updatedAnimators = animators
        let localFrame = max(currentFrame - layer.startFrame, 0)
        for animatorIndex in updatedAnimators.indices {
            guard let previous = previousAnimators.first(where: { $0.id == updatedAnimators[animatorIndex].id }) else { continue }
            let current = updatedAnimators[animatorIndex]
            var keyframes = current.keyframes ?? []
            if previous.opacity != current.opacity,
               autoKeyframeEnabled || keyframes.contains(where: { $0.property == "opacity" }) {
                keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: "opacity", frame: localFrame, values: [current.opacity], interpolation: .easeInOut)
            }
            if previous.positionX != current.positionX || previous.positionY != current.positionY,
               autoKeyframeEnabled || keyframes.contains(where: { $0.property == "position" }) {
                keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: "position", frame: localFrame, values: [current.positionX, current.positionY], interpolation: .easeInOut)
            }
            if previous.scaleX != current.scaleX || previous.scaleY != current.scaleY,
               autoKeyframeEnabled || keyframes.contains(where: { $0.property == "scale" }) {
                keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: "scale", frame: localFrame, values: [current.scaleX, current.scaleY], interpolation: .easeInOut)
            }
            if previous.tracking != current.tracking,
               autoKeyframeEnabled || keyframes.contains(where: { $0.property == "tracking" }) {
                keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: "tracking", frame: localFrame, values: [current.tracking], interpolation: .easeInOut)
            }
            if previous.rangeSelector.start != current.rangeSelector.start,
               autoKeyframeEnabled || keyframes.contains(where: { $0.property == "rangeStart" }) {
                keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: "rangeStart", frame: localFrame, values: [current.rangeSelector.start], interpolation: .easeInOut)
            }
            if previous.rangeSelector.end != current.rangeSelector.end,
               autoKeyframeEnabled || keyframes.contains(where: { $0.property == "rangeEnd" }) {
                keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: "rangeEnd", frame: localFrame, values: [current.rangeSelector.end], interpolation: .easeInOut)
            }
            if previous.rangeSelector.offset != current.rangeSelector.offset,
               autoKeyframeEnabled || keyframes.contains(where: { $0.property == "rangeOffset" }) {
                keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: "rangeOffset", frame: localFrame, values: [current.rangeSelector.offset], interpolation: .easeInOut)
            }
            updatedAnimators[animatorIndex].keyframes = keyframes.isEmpty ? nil : keyframes
        }
        layer.text = value
        layer.name = value.isEmpty ? "Text" : String(value.prefix(32))
        layer.textStyle = style
        layer.textAnimators = updatedAnimators.isEmpty ? nil : updatedAnimators
        project.compositions[compositionIndex].layers[layerIndex] = layer
        TimelineGraphEngine.invalidateCompositionAndAncestors(project: &project, compositionID: compositionID)
        store.save(project)
        refreshCompositionPreview(idle: false)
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
        ("Vector Drawing", "point.topleft.down.to.point.bottomright.curvepath")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Capsule().fill(Color.white.opacity(0.2)).frame(width: 38, height: 4).frame(maxWidth: .infinity).padding(.top, 10)
            Text("More Tools").font(.system(size: 18, weight: .bold)).padding(.horizontal, 18)
            Text("Create editable vector paths on the composition canvas.").font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText).padding(.horizontal, 18)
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

private struct EditorProjectChangeObserver: ViewModifier {
    let project: EditorProject
    let action: (EditorProject) -> Void

    func body(content: Content) -> some View {
        content.onChange(of: project, perform: action)
    }
}
