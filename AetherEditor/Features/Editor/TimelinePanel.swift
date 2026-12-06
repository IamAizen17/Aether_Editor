import SwiftUI

enum TimelineTrimEdge: Equatable {
    case leading
    case trailing
}

enum TimelineLayerSelection {
    static func rangeSelection(
        layerIDs: [UUID],
        anchorIndex: Int,
        targetIndex: Int,
        adding existing: Set<UUID> = []
    ) -> Set<UUID> {
        guard !layerIDs.isEmpty else { return existing }
        let anchor = min(max(anchorIndex, 0), layerIDs.count - 1)
        let target = min(max(targetIndex, 0), layerIDs.count - 1)
        return existing.union(layerIDs[min(anchor, target)...max(anchor, target)])
    }
}

struct TimelineCoordinateSpace: Equatable {
    let laneWidth: CGFloat
    let pointsPerSecond: CGFloat
    let playheadTime: Double
    var playheadOffset: CGFloat = 0

    var contentOffset: CGFloat {
        laneWidth / 2 + playheadOffset - CGFloat(max(playheadTime, 0)) * pointsPerSecond
    }

    func x(forSeconds seconds: Double) -> CGFloat {
        contentOffset + CGFloat(max(seconds, 0)) * pointsPerSecond
    }

    func x(forFrame frame: Int, frameRate: Int) -> CGFloat {
        x(forSeconds: TimelineTimebase.seconds(for: frame, frameRate: frameRate))
    }

    func centeredX(forSeconds seconds: Double, itemWidth: CGFloat) -> CGFloat {
        x(forSeconds: seconds) - max(itemWidth, 0) / 2
    }

    func centeredX(forFrame frame: Int, frameRate: Int, itemWidth: CGFloat) -> CGFloat {
        x(forFrame: frame, frameRate: frameRate) - max(itemWidth, 0) / 2
    }

    func frameDelta(forTranslation translation: CGFloat, frameRate: Int) -> Int {
        Int((translation / max(pointsPerSecond, 0.001) * CGFloat(TimelineTimebase.normalizedFrameRate(frameRate))).rounded())
    }
}

struct TimelinePanel: View {
    let media: [MediaAsset]
    let clips: [TimelineClip]
    @Binding var selectedAssetID: UUID?
    @Binding var selectedAssetIDs: Set<UUID>
    @Binding var isSelectionMode: Bool
    var isSelectedLayerLocked: Bool = false
    var clipSnappingEnabled: Bool = true
    var magneticTimelineEnabled: Bool = true
    var showKeyframeTracks: Bool = false
    var markers: [TimelineMarker] = []
    var keyframes: [TimelineKeyframe] = []
    var layerKeyframes: [UUID: [TimelineKeyframe]] = [:]
    var waveforms: [UUID: AudioWaveformData] = [:]
    var cacheRanges: [PreviewFrameCacheRange] = []
    var visibilityByAssetID: [UUID: Bool] = [:]
    var onToggleVisibility: (UUID) -> Void = { _ in }
    @Binding var currentTime: Double
    var duration: Double
    var frameRate: Int
    var onSeek: (Double) -> Void
    var onScrub: (Double) -> Void
    var onMoveClip: (UUID, Int, Bool) -> Void
    var onTrimClip: (UUID, TimelineTrimEdge, Int) -> Void
    var onReorderLayer: (UUID, UUID) -> Void

    @State private var panStartTime: Double?
    @State private var rulerStartTime: Double?
    @State private var draggingClipID: UUID?
    @State private var clipDragStartFrame: Int?
    @State private var clipDragTranslation: CGFloat = 0
    @State private var draggingLayerID: UUID?
    @State private var layerDragTranslation: CGFloat = 0
    @State private var draggingTrimClipID: UUID?
    @State private var draggingTrimEdge: TimelineTrimEdge?
    @State private var trimTranslation: CGFloat = 0
    @State private var rangeSelectionAnchorIndex: Int?
    @State private var rangeSelectionBaseIDs: Set<UUID> = []
    @State private var zoomStartScale: CGFloat?
    @State private var zoomScale: CGFloat = 1

    private let labelWidth: CGFloat = 44
    private let reorderControlWidth: CGFloat = 32
    private let rowHeight: CGFloat = 38
    private let basePointsPerSecond: CGFloat = 68.0 / 30.0
    private var pointsPerSecond: CGFloat { basePointsPerSecond * zoomScale }

    private var orderedMedia: [MediaAsset] {
        let visual = media.filter { $0.kind != .audio }
        let audio = media.filter { $0.kind == .audio }
        let trackByMediaID = Dictionary(grouping: clips, by: \.mediaID).mapValues { group in
            group.map(\.trackIndex).max() ?? Int.min
        }
        let orderedVisual = visual.sorted {
            let left = trackByMediaID[$0.id] ?? Int.min
            let right = trackByMediaID[$1.id] ?? Int.min
            return left == right ? $0.id.uuidString < $1.id.uuidString : left > right
        }
        let orderedAudio = audio.sorted {
            let left = trackByMediaID[$0.id] ?? Int.min
            let right = trackByMediaID[$1.id] ?? Int.min
            return left == right ? $0.id.uuidString < $1.id.uuidString : left > right
        }
        return orderedVisual + orderedAudio
    }

    var body: some View {
        GeometryReader { geometry in
            let laneWidth = max(geometry.size.width - labelWidth - reorderControlWidth, 1)
            let layout = TimelineCoordinateSpace(
                laneWidth: laneWidth,
                pointsPerSecond: pointsPerSecond,
                playheadTime: currentTime,
                playheadOffset: -6
            )
            let safeDuration = max(duration.isFinite ? duration : 60, 1)
            let clipsByMediaID = Dictionary(grouping: clips, by: \.mediaID)
            let rows = orderedMedia
            let rowIndices = Dictionary(uniqueKeysWithValues: rows.enumerated().map { ($0.element.id, $0.offset) })
            let primaryID = rows.first(where: { $0.kind != .audio })?.id
            let firstAudioID = rows.first(where: { $0.kind == .audio })?.id

            VStack(spacing: 0) {
                ruler(layout: layout, duration: safeDuration)
                cacheStatusStrip(layout: layout)
                if rows.isEmpty {
                    emptyState
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 4) {
                            ForEach(rows) { asset in
                                if asset.id == firstAudioID {
                                    audioSectionHeader
                                }
                                let assetClips = (clipsByMediaID[asset.id] ?? []).sorted { $0.startFrame < $1.startFrame }
                                if !assetClips.isEmpty {
                                    trackRow(
                                        asset,
                                        clips: assetClips,
                                        index: rowIndices[asset.id] ?? 0,
                                        isPrimary: asset.id == primaryID,
                                        layout: layout
                                    )
                                }
                                if showKeyframeTracks && selectedAssetID == asset.id {
                                    keyframeTrackRow(layout: layout)
                                }
                            }
                        }
                        .padding(.bottom, 18)
                    }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 8)
                            .onChanged { value in
                                guard draggingClipID == nil,
                                      draggingTrimClipID == nil,
                                      abs(value.translation.width) > abs(value.translation.height) else { return }
                                if panStartTime == nil { panStartTime = currentTime }
                                let delta = value.translation.width / max(layout.pointsPerSecond, 0.001)
                                onScrub(frameAlignedTime(max((panStartTime ?? currentTime) - Double(delta), 0)))
                            }
                            .onEnded { _ in
                                let didPan = panStartTime != nil
                                panStartTime = nil
                                if didPan { onSeek(currentTime) }
                            }
                    )
                }
            }
            .overlay(alignment: .topLeading) {
                VStack(spacing: 0) {
                    TimelinePlayheadCap()
                        .fill(AetherTheme.accent)
                        .frame(width: 10, height: 10)
                    Rectangle()
                        .fill(Color.white)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                        .shadow(color: Color.white.opacity(0.25), radius: 2)
                }
                .frame(width: 10, height: geometry.size.height)
                .offset(x: labelWidth + layout.laneWidth / 2 + layout.playheadOffset - 5)
                .allowsHitTesting(false)
            }
        }
        .simultaneousGesture(
            MagnificationGesture()
                .onChanged { magnification in
                    if zoomStartScale == nil { zoomStartScale = zoomScale }
                    let start = zoomStartScale ?? zoomScale
                    zoomScale = min(max(start * max(CGFloat(magnification), 0.01), 0.25), 8)
                }
                .onEnded { _ in zoomStartScale = nil }
        )
        .background(AetherTheme.background)
    }

    private func ruler(layout: TimelineCoordinateSpace, duration: Double) -> some View {
        HStack(spacing: 0) {
            Image(systemName: "eye")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AetherTheme.secondaryText)
                .frame(width: labelWidth, height: 24, alignment: .center)

            let tickInterval = rulerTickInterval(for: layout.pointsPerSecond)
            let visibleHalfSpan = Double(layout.laneWidth / 2) / Double(max(layout.pointsPerSecond, 0.001))
            let firstTick = max(Int(floor((layout.playheadTime - visibleHalfSpan) / tickInterval)), 0)
            let lastTick = min(Int(ceil((layout.playheadTime + visibleHalfSpan) / tickInterval)), Int(ceil(duration / tickInterval)))
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    guard firstTick <= lastTick else { return }
                    for tick in firstTick...lastTick {
                        let tickTime = Double(tick) * tickInterval
                        let x = layout.x(forSeconds: tickTime)
                        let label = Text(rulerLabel(tickTime))
                            .font(.system(size: 8, weight: .medium, design: .monospaced))
                            .foregroundColor(AetherTheme.secondaryText)
                        context.draw(label, at: CGPoint(x: x, y: 7), anchor: .center)
                        var majorTick = Path()
                        majorTick.move(to: CGPoint(x: x, y: 15))
                        majorTick.addLine(to: CGPoint(x: x, y: 23))
                        context.stroke(majorTick, with: .color(AetherTheme.separator), lineWidth: 1)

                        if layout.pointsPerSecond >= 12 && tickInterval <= 5 {
                            for subdivision in 1..<6 {
                                let subX = layout.x(forSeconds: tickTime + Double(subdivision) / 6)
                                var minorTick = Path()
                                minorTick.move(to: CGPoint(x: subX, y: 19))
                                minorTick.addLine(to: CGPoint(x: subX, y: 23))
                                context.stroke(minorTick, with: .color(AetherTheme.separator.opacity(0.65)), lineWidth: 1)
                            }
                        }
                    }
                }
                .frame(width: layout.laneWidth, height: 24)

                ForEach(markers) { marker in
                    let markerColor: Color = marker.color == "Orange" ? .orange : AetherTheme.accent
                    Button {
                        onSeek(TimelineTimebase.seconds(for: marker.frame, frameRate: frameRate))
                    } label: {
                        VStack(spacing: 0) {
                            Image(systemName: "diamond.fill")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(markerColor)
                            Rectangle().fill(markerColor.opacity(0.85)).frame(width: 1, height: 10)
                        }
                        .frame(width: 16, height: 24)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Marker at frame \(marker.frame), \(TimelineTimebase.timecode(for: marker.frame, frameRate: frameRate))")
                    .contextMenu {
                        Text("Frame \(marker.frame)")
                        Text("Time \(TimelineTimebase.timecode(for: marker.frame, frameRate: frameRate))")
                        Text("Timeline position \(marker.positionInFrames) frames")
                    }
                    .offset(x: layout.centeredX(forFrame: marker.frame, frameRate: frameRate, itemWidth: 16))
                }
            }
            .frame(width: layout.laneWidth, height: 24, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if rulerStartTime == nil {
                            rulerStartTime = layout.playheadTime + Double(value.startLocation.x - layout.laneWidth / 2) / Double(max(layout.pointsPerSecond, 0.001))
                        }
                        let delta = Double(value.translation.width) / Double(max(layout.pointsPerSecond, 0.001))
                        onScrub(frameAlignedTime(max((rulerStartTime ?? layout.playheadTime) - delta, 0)))
                    }
                    .onEnded { _ in
                        rulerStartTime = nil
                        onSeek(currentTime)
                    }
            )
            .frame(width: layout.laneWidth, height: 24)
            .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
            Color.clear.frame(width: reorderControlWidth, height: 24)
        }
        .frame(height: 24)
        .background(AetherTheme.surface)
    }

    private var audioSectionHeader: some View {
        HStack(spacing: 7) {
            Image(systemName: "waveform").font(.system(size: 8, weight: .bold))
            Text("AUDIO TRACKS").font(.system(size: 7, weight: .bold, design: .monospaced)).tracking(1)
            Spacer()
        }
        .foregroundStyle(AetherTheme.secondaryText)
        .padding(.leading, 12)
        .frame(height: 17)
        .background(AetherTheme.surface.opacity(0.95))
        .overlay(alignment: .top) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private func cacheStatusStrip(layout: TimelineCoordinateSpace) -> some View {
        let memoryFrames = cacheRanges.filter { $0.level == .memory }
            .reduce(0) { $0 + max($1.endFrame - $1.startFrame, 0) }
        let diskFrames = cacheRanges.filter { $0.level == .disk }
            .reduce(0) { $0 + max($1.endFrame - $1.startFrame, 0) }
        let playheadFrame = TimelineTimebase.frame(for: currentTime, frameRate: frameRate)
        let memoryAtPlayhead = cacheRanges.contains {
            $0.level == .memory && playheadFrame >= $0.startFrame && playheadFrame < $0.endFrame
        }
        let diskAtPlayhead = cacheRanges.contains {
            $0.level == .disk && playheadFrame >= $0.startFrame && playheadFrame < $0.endFrame
        }

        return HStack(spacing: 0) {
            HStack(spacing: 2) {
                Circle()
                    .fill(memoryAtPlayhead ? Color.green : Color.green.opacity(0.35))
                    .frame(width: 5, height: 5)
                Text("M\(memoryFrames)")
                    .font(.system(size: 7, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.green)
                Circle()
                    .fill(diskAtPlayhead ? Color.blue : Color.blue.opacity(0.35))
                    .frame(width: 5, height: 5)
                Text("D\(diskFrames)")
                    .font(.system(size: 7, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.blue)
            }
            .frame(width: labelWidth, alignment: .leading)
            .padding(.leading, 8)

            Canvas { context, size in
                let width = max(size.width, 1)
                for range in cacheRanges {
                    let startX = layout.x(forFrame: range.startFrame, frameRate: frameRate)
                    let endX = layout.x(forFrame: range.endFrame, frameRate: frameRate)
                    let left = max(min(startX, endX), 0)
                    let right = min(max(startX, endX), width)
                    guard right > left else { continue }
                    let rect = CGRect(x: left, y: 3, width: right - left, height: 5)
                    let color = range.level == .memory ? Color.green : Color.blue
                    context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
                }

                let playheadX = layout.x(forSeconds: currentTime)
                if playheadX >= 0 && playheadX <= width {
                    var marker = Path()
                    marker.move(to: CGPoint(x: playheadX, y: 1))
                    marker.addLine(to: CGPoint(x: playheadX, y: 10))
                    context.stroke(marker, with: .color(AetherTheme.primaryText), lineWidth: 1)
                }
            }
            .frame(width: layout.laneWidth, height: 12)
            .background(AetherTheme.elevated.opacity(0.55))
            .clipped()
        }
        .frame(height: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Cache. Memory frames: \(memoryFrames). Disk frames: \(diskFrames). " +
            "Playhead in memory: \(memoryAtPlayhead). Playhead on disk: \(diskAtPlayhead)."
        )
    }

    private func trackRow(
        _ asset: MediaAsset,
        clips: [TimelineClip],
        index: Int,
        isPrimary: Bool,
        layout: TimelineCoordinateSpace
    ) -> some View {
        let selected = selectedAssetIDs.contains(asset.id) || selectedAssetID == asset.id
        let tint = trackTint(for: asset)
        let rowKeyframes = layerKeyframes[asset.id] ?? []
        let fps = TimelineTimebase.normalizedFrameRate(frameRate)

        let isVisible = visibilityByAssetID[asset.id] ?? true
        return HStack(spacing: 0) {
            Button {
                onToggleVisibility(asset.id)
            } label: {
                Image(systemName: isVisible ? "eye.fill" : "eye.slash.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isVisible ? AetherTheme.secondaryText : Color(hex: "#F87171"))
                    .frame(width: labelWidth, height: rowHeight)
                    .background(isPrimary ? AetherTheme.elevated.opacity(0.95) : (selected ? AetherTheme.elevated : AetherTheme.surface))
                    .overlay(alignment: .leading) {
                        if isPrimary {
                            Rectangle().fill(AetherTheme.accent).frame(width: 2)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isVisible ? "Hide \(asset.originalName)" : "Show \(asset.originalName)")
            .contextMenu {
                Button { selectLayer(asset.id) } label: { Label("Select Layer", systemImage: "cursorarrow") }
                Button {
                    isSelectionMode = true
                    selectedAssetIDs.insert(asset.id)
                    selectedAssetID = asset.id
                } label: { Label("Select Multiple", systemImage: "checkmark.circle.badge.plus") }
            }
            .highPriorityGesture(
                DragGesture(minimumDistance: 14)
                    .onChanged { value in
                        guard abs(value.translation.height) > abs(value.translation.width) * 1.2 else { return }
                        if rangeSelectionAnchorIndex == nil {
                            rangeSelectionAnchorIndex = index
                            rangeSelectionBaseIDs = selectedAssetIDs
                            isSelectionMode = true
                        }
                        let layerRows = orderedMedia
                        guard let anchor = rangeSelectionAnchorIndex, !layerRows.isEmpty else { return }
                        let delta = Int((value.translation.height / (rowHeight + 4)).rounded())
                        let target = min(max(anchor + delta, 0), layerRows.count - 1)
                        selectedAssetIDs = TimelineLayerSelection.rangeSelection(
                            layerIDs: layerRows.map(\.id),
                            anchorIndex: anchor,
                            targetIndex: target,
                            adding: rangeSelectionBaseIDs
                        )
                        selectedAssetID = asset.id
                    }
                    .onEnded { _ in
                        rangeSelectionAnchorIndex = nil
                        rangeSelectionBaseIDs.removeAll()
                    }
            )
            .accessibilityHint("Swipe vertically in the visibility gutter to select a range")

            ZStack(alignment: .topLeading) {
                Color.clear
                    .frame(width: layout.laneWidth, height: rowHeight)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selectedAssetID = nil
                        selectedAssetIDs.removeAll()
                        isSelectionMode = false
                    }

                ForEach(clips) { clip in
                    let startSeconds = TimelineTimebase.seconds(for: clip.startFrame, frameRate: fps)
                    let durationSeconds = Double(clip.durationFrames) / Double(fps)
                    let clipWidth = max(CGFloat(durationSeconds) * layout.pointsPerSecond, 10)
                    let clipOffset = max(
                        layout.x(forSeconds: startSeconds) + (draggingClipID == clip.id ? clipDragTranslation : 0),
                        layout.x(forFrame: 0, frameRate: fps)
                    )
                    let trimming = draggingTrimClipID == clip.id
                    let leadingDelta = trimming && draggingTrimEdge == .leading ? trimTranslation : 0
                    let trailingDelta = trimming && draggingTrimEdge == .trailing ? trimTranslation : 0
                    let visibleOffset = clipOffset + leadingDelta
                    let visibleWidth = max(clipWidth - leadingDelta + trailingDelta, 10)

                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(selected ? tint.opacity(0.28) : tint.opacity(0.16))
                        if asset.kind == .audio, let waveform = waveforms[asset.id] {
                            let startFraction = min(max(Double(clip.sourceStartFrame) / Double(fps) / max(waveform.durationSeconds, 0.001), 0), 1)
                            let sourceDuration = Double(clip.durationFrames) * clip.playbackRate / Double(fps)
                            let endFraction = min(max(startFraction + sourceDuration / max(waveform.durationSeconds, 0.001), startFraction), 1)
                            AudioWaveformShape(
                                samples: waveform.samples,
                                startFraction: startFraction,
                                endFraction: endFraction,
                                reversed: clip.reversesPlayback
                            )
                            .stroke(tint.opacity(selected ? 0.95 : 0.72), lineWidth: 0.8)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                        }
                        HStack(spacing: 5) {
                            Capsule().fill(tint).frame(width: 3, height: 18)
                            Image(systemName: icon(for: asset.kind)).font(.system(size: 10, weight: .semibold))
                            if asset.previewProxyPath != nil {
                                Text("P").font(.system(size: 6, weight: .heavy, design: .monospaced))
                                    .foregroundStyle(AetherTheme.accent).padding(.horizontal, 3).padding(.vertical, 2)
                                    .background(AetherTheme.accent.opacity(0.14), in: Capsule())
                                    .accessibilityLabel("540p preview proxy available")
                            }
                            Text(asset.originalName)
                                .font(.system(size: 10, weight: .semibold))
                                .lineLimit(1)
                            Spacer(minLength: 4)
                        }
                        .foregroundStyle(selected ? tint : AetherTheme.primaryText)
                        .padding(.horizontal, 6)
                    }
                    .frame(width: visibleWidth, height: 32)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected ? tint : tint.opacity(0.42), lineWidth: selected ? 1.5 : 0.8))
                    .overlay(alignment: .leading) {
                        trimHandle(clip: clip, edge: .leading, layout: layout)
                    }
                    .overlay(alignment: .trailing) {
                        trimHandle(clip: clip, edge: .trailing, layout: layout)
                    }
                    .offset(x: max(visibleOffset, layout.x(forFrame: 0, frameRate: fps)), y: 3)
                    .opacity(isVisible ? 1 : 0.38)
                    .contentShape(Rectangle())
                    .onTapGesture { selectLayer(asset.id) }
                    .gesture(
                        DragGesture(minimumDistance: 5)
                            .onChanged { value in
                                guard !isSelectedLayerLocked, draggingTrimClipID == nil else { return }
                                if abs(value.translation.height) > abs(value.translation.width) {
                                    draggingLayerID = asset.id
                                    layerDragTranslation = value.translation.height
                                    return
                                }
                                if draggingClipID != clip.id {
                                    draggingClipID = clip.id
                                    clipDragStartFrame = clip.startFrame
                                }
                                clipDragTranslation = value.translation.width
                            }
                            .onEnded { value in
                                if abs(value.translation.height) > abs(value.translation.width) {
                                    if !isSelectedLayerLocked,
                                       let targetID = reorderTargetID(for: asset, translationY: value.translation.height) {
                                        onReorderLayer(asset.id, targetID)
                                    }
                                    draggingLayerID = nil
                                    layerDragTranslation = 0
                                    return
                                }
                                guard let origin = clipDragStartFrame else {
                                    draggingClipID = nil
                                    clipDragTranslation = 0
                                    return
                                }
                                let delta = layout.frameDelta(forTranslation: value.translation.width, frameRate: fps)
                                let target = snappedFrame(origin + delta, excluding: clip.id, frameRate: fps)
                                onMoveClip(clip.id, target, true)
                                draggingClipID = nil
                                clipDragStartFrame = nil
                                clipDragTranslation = 0
                            }
                    )
                }

                ForEach(rowKeyframes) { keyframe in
                    Button {
                        onSeek(TimelineTimebase.seconds(for: keyframe.frame, frameRate: fps))
                    } label: {
                        Image(systemName: "diamond.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(AetherTheme.accent)
                            .frame(width: 14, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: layout.centeredX(forFrame: keyframe.frame, frameRate: fps, itemWidth: 14), y: 0)
                    .accessibilityLabel("\(keyframe.property) keyframe at frame \(keyframe.frame)")
                }
            }
            .frame(width: layout.laneWidth, height: rowHeight, alignment: .topLeading)
            .background(isPrimary ? AetherTheme.surface.opacity(0.75) : AetherTheme.background.opacity(0.8))
            .clipped()
            reorderHandle(for: asset, selected: selected, isPrimary: isPrimary)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
        .offset(y: draggingLayerID == asset.id ? layerDragTranslation : 0)
    }

    private func reorderTargetID(for asset: MediaAsset, translationY: CGFloat) -> UUID? {
        let group = orderedMedia.filter { ($0.kind == .audio) == (asset.kind == .audio) }
        guard let currentIndex = group.firstIndex(where: { $0.id == asset.id }), !group.isEmpty else { return nil }
        let rowDelta = Int((translationY / (rowHeight + 4)).rounded())
        let targetIndex = min(max(currentIndex + rowDelta, 0), group.count - 1)
        return group[targetIndex].id
    }
    
    private func reorderHandle(for asset: MediaAsset, selected: Bool, isPrimary: Bool) -> some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(selected ? AetherTheme.accent : AetherTheme.secondaryText)
            .frame(width: reorderControlWidth, height: rowHeight)
            .background(isPrimary ? AetherTheme.elevated.opacity(0.95) : (selected ? AetherTheme.elevated : AetherTheme.surface))
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        guard !isSelectedLayerLocked else { return }
                        draggingLayerID = asset.id
                        layerDragTranslation = value.translation.height
                    }
                    .onEnded { value in
                        if !isSelectedLayerLocked,
                           let targetID = reorderTargetID(for: asset, translationY: value.translation.height) {
                            onReorderLayer(asset.id, targetID)
                        }
                        draggingLayerID = nil
                        layerDragTranslation = 0
                    }
            )
            .accessibilityLabel("Reorder \(asset.originalName)")
            .accessibilityHint("Drag vertically to change this layer position")
    }

    private func trimHandle(
        clip: TimelineClip,
        edge: TimelineTrimEdge,
        layout: TimelineCoordinateSpace
    ) -> some View {
        Rectangle()
            .fill(Color.white.opacity(0.96))
            .frame(width: 3, height: 25)
            .overlay(Capsule().stroke(Color.black.opacity(0.25), lineWidth: 0.5))
            .frame(width: 14, height: 36)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        guard !isSelectedLayerLocked else { return }
                        if draggingTrimClipID != clip.id || draggingTrimEdge != edge {
                            draggingTrimClipID = clip.id
                            draggingTrimEdge = edge
                        }
                        trimTranslation = value.translation.width
                    }
                    .onEnded { value in
                        guard !isSelectedLayerLocked else { return }
                        let delta = layout.frameDelta(forTranslation: value.translation.width, frameRate: frameRate)
                        let target: Int
                        switch edge {
                        case .leading:
                            let proposed = snappedFrame(clip.startFrame + delta, excluding: clip.id, frameRate: frameRate)
                            target = min(max(proposed, 0), max(clip.endFrame - 1, 0))
                        case .trailing:
                            let proposed = snappedFrame(clip.endFrame + delta, excluding: clip.id, frameRate: frameRate)
                            target = max(clip.startFrame + 1, proposed)
                        }
                        onTrimClip(clip.id, edge, target)
                        draggingTrimClipID = nil
                        draggingTrimEdge = nil
                        trimTranslation = 0
                    }
            )
            .accessibilityLabel(edge == .leading ? "Trim clip start" : "Trim clip end")
    }

    private func snappedFrame(_ proposedFrame: Int, excluding clipID: UUID, frameRate: Int) -> Int {
        var candidates: [Int] = []
        if clipSnappingEnabled {
            candidates += clips
                .filter { $0.id != clipID }
                .flatMap { [$0.startFrame, $0.endFrame] }
        }
        if magneticTimelineEnabled {
            candidates += markers.map(\.frame)
            candidates.append(TimelineTimebase.frame(for: currentTime, frameRate: frameRate))
        }
        return max(
            TimelineEngine.snappedFrame(
                proposedFrame,
                candidates: candidates,
                tolerance: max(frameRate / 8, 1)
            ),
            0
        )
    }

    private func selectLayer(_ id: UUID) {
        if isSelectionMode {
            if selectedAssetIDs.contains(id) {
                selectedAssetIDs.remove(id)
            } else {
                selectedAssetIDs.insert(id)
            }
            selectedAssetID = selectedAssetIDs.first
        } else {
            let isCurrent = selectedAssetID == id
            selectedAssetID = isCurrent ? nil : id
            selectedAssetIDs = isCurrent ? [] : [id]
        }
    }

    private func keyframeTrackRow(layout: TimelineCoordinateSpace) -> some View {
        HStack(spacing: 0) {
            Text("KEYFRAMES")
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(AetherTheme.secondaryText)
                .frame(width: labelWidth, alignment: .leading)
                .padding(.leading, 12)
            ZStack(alignment: .leading) {
                Rectangle().fill(AetherTheme.accent.opacity(0.22)).frame(height: 1)
                ForEach(keyframes) { keyframe in
                    Button {
                        onSeek(TimelineTimebase.seconds(for: keyframe.frame, frameRate: frameRate))
                    } label: {
                        Image(systemName: "diamond.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(AetherTheme.accent)
                            .frame(width: 14, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: layout.centeredX(forFrame: keyframe.frame, frameRate: frameRate, itemWidth: 14))
                    .accessibilityLabel("\(keyframe.property) keyframe at frame \(keyframe.frame)")
                }
            }
            .frame(width: layout.laneWidth, height: 22)
            .clipped()
        }
        .background(AetherTheme.surface.opacity(0.65))
    }

    private var emptyState: some View {
        VStack(spacing: 9) {
            Image(systemName: "rectangle.stack").font(.system(size: 23, weight: .light)).foregroundStyle(AetherTheme.accent.opacity(0.7))
            Text("Your timeline is empty").font(.system(size: 11, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
            Text("Import media to create your first layer").font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func rulerTickInterval(for pointsPerSecond: CGFloat) -> Double {
        if pointsPerSecond >= 42 { return 1 }
        if pointsPerSecond >= 21 { return 2 }
        if pointsPerSecond >= 8.4 { return 5 }
        if pointsPerSecond >= 4.2 { return 10 }
        if pointsPerSecond >= 2.8 { return 15 }
        if pointsPerSecond >= 1.4 { return 30 }
        return 60
    }

    private func rulerLabel(_ seconds: Double) -> String {
        let wholeSeconds = max(Int(seconds.rounded()), 0)
        return String(format: "%02d:%02d", wholeSeconds / 60, wholeSeconds % 60)
    }

    private func frameAlignedTime(_ seconds: Double) -> Double {
        let frame = TimelineTimebase.frame(for: seconds, frameRate: frameRate)
        return TimelineTimebase.seconds(for: max(frame, 0), frameRate: frameRate)
    }

    private func trackTint(for asset: MediaAsset) -> Color {
        switch asset.kind {
        case .video, .image:
            return Color(hex: "#194859")
        case .audio:
            return Color(hex: "#164C39")
        case .text:
            return Color(hex: "#552A52")
        case .shape:
            return Color(hex: "#3C306D")
        case .group, .precomposition:
            return Color(hex: "#553E16")
        case .camera, .null:
            return Color(hex: "#582630")
        case .adjustment:
            return Color(hex: "#1D4947")
        case .unknown:
            return color(for: asset.labelColor)
        }
    }

    private func color(for name: String) -> Color {
        switch name {
        case "Blue": return .blue
        case "Purple": return .purple
        case "Orange": return .orange
        case "Red": return .red
        case "Yellow": return .yellow
        case "Grey": return .gray
        default: return AetherTheme.accent
        }
    }

    private func icon(for kind: MediaKind) -> String {
        switch kind {
        case .video: return "video.fill"
        case .image: return "photo.fill"
        case .audio: return "waveform"
        case .unknown: return "doc.fill"
        case .precomposition: return "square.stack.3d.up.fill"
        case .shape: return "shapes"
        case .text: return "textformat"
        case .null: return "scope"
        case .adjustment: return "slider.horizontal.3"
        case .group: return "square.stack.3d.up"
        case .camera: return "camera"
        }
    }
}

private struct TimelinePlayheadCap: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY * 0.62))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY * 0.62))
        path.closeSubpath()
        return path
    }
}

private struct AudioWaveformShape: Shape {
    let samples: [Float]
    let startFraction: Double
    let endFraction: Double
    let reversed: Bool

    func path(in rect: CGRect) -> Path {
        guard !samples.isEmpty, endFraction > startFraction else { return Path() }
        let start = min(max(Int((startFraction * Double(samples.count)).rounded(.down)), 0), samples.count - 1)
        let end = min(max(Int((endFraction * Double(samples.count)).rounded(.up)), start + 1), samples.count)
        var visible = Array(samples[start..<end])
        if reversed { visible.reverse() }
        let step = rect.width / CGFloat(max(visible.count, 1))
        var path = Path()
        for (index, value) in visible.enumerated() {
            let amplitude = max(CGFloat(min(max(value, 0), 1)), 0.025) * rect.height * 0.46
            let x = rect.minX + (CGFloat(index) + 0.5) * step
            path.move(to: CGPoint(x: x, y: rect.midY - amplitude))
            path.addLine(to: CGPoint(x: x, y: rect.midY + amplitude))
        }
        return path
    }
}
