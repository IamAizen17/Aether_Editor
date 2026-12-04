import SwiftUI

struct TimelinePanel: View {
    let media: [MediaAsset]
    let clips: [TimelineClip]
    @Binding var selectedAssetID: UUID?
    @Binding var selectedAssetIDs: Set<UUID>
    @Binding var isSelectionMode: Bool
    var isSelectedLayerLocked: Bool = false
    var showKeyframeTracks: Bool = false
    var markers: [TimelineMarker] = []
    var keyframes: [TimelineKeyframe] = []
    var waveforms: [UUID: AudioWaveformData] = [:]
    @Binding var currentTime: Double
    var duration: Double
    var frameRate: Int
    var onSeek: (Double) -> Void
    var onScrub: (Double) -> Void
    var onMoveClip: (UUID, Int, Bool) -> Void

    @State private var panStartTime: Double?
    @State private var rulerStartTime: Double?
    @State private var draggingClipID: UUID?
    @State private var clipDragStartFrame: Int?
    @State private var clipDragTranslation: CGFloat = 0
    @State private var zoomStartScale: CGFloat?
    @State private var zoomScale: CGFloat = 1

    private let labelWidth: CGFloat = 78
    private let basePointsPerSecond: CGFloat = 68.0 / 30.0
    private var pointsPerSecond: CGFloat { basePointsPerSecond * zoomScale }

    var body: some View {
        GeometryReader { geometry in
            let laneWidth = max(geometry.size.width - labelWidth, 1)
            let safeDuration = max(duration.isFinite ? duration : 60, 1)
            let clipsByMediaID = Dictionary(grouping: clips, by: \.mediaID)
            let offset = laneWidth / 2 - CGFloat(max(currentTime, 0)) * pointsPerSecond

            VStack(spacing: 0) {
                ruler(laneWidth: laneWidth, offset: offset, duration: safeDuration)
                if media.isEmpty {
                    emptyState
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 0) {
                            ForEach(media.indices, id: \.self) { index in
                                let asset = media[index]
                                let assetClips = (clipsByMediaID[asset.id] ?? []).sorted { $0.startFrame < $1.startFrame }
                                if !assetClips.isEmpty {
                                    trackRow(asset, clips: assetClips, index: index, laneWidth: laneWidth, offset: offset)
                                }
                                if showKeyframeTracks && selectedAssetID == asset.id {
                                    keyframeTrackRow(laneWidth: laneWidth, offset: offset)
                                }
                            }
                        }
                        .padding(.bottom, 18)
                    }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 8)
                            .onChanged { value in
                                guard draggingClipID == nil, abs(value.translation.width) > abs(value.translation.height) else { return }
                                if panStartTime == nil { panStartTime = currentTime }
                                let delta = value.translation.width / pointsPerSecond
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
                Rectangle()
                    .fill(AetherTheme.accent)
                    .frame(width: 1.5, height: max(geometry.size.height - 35, 1))
                    .shadow(color: AetherTheme.accent.opacity(0.35), radius: 3)
                    .offset(x: labelWidth + laneWidth / 2, y: 35)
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

    private func ruler(laneWidth: CGFloat, offset: CGFloat, duration: Double) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "square.stack.3d.up").font(.system(size: 10, weight: .semibold))
                Text("LAYERS").font(.system(size: 8, weight: .bold)).tracking(1)
            }
            .foregroundStyle(AetherTheme.secondaryText)
            .frame(width: labelWidth, alignment: .leading)
            .padding(.leading, 12)

            GeometryReader { proxy in
                let tickInterval = rulerTickInterval
                let visibleHalfSpan = Double(laneWidth / 2) / Double(pointsPerSecond)
                let firstTick = max(Int(floor((currentTime - visibleHalfSpan) / tickInterval)), 0)
                let lastTick = min(Int(ceil((currentTime + visibleHalfSpan) / tickInterval)), Int(ceil(duration / tickInterval)))
                ZStack(alignment: .topLeading) {
                    ForEach(firstTick...max(lastTick, firstTick), id: \.self) { tick in
                        let tickTime = Double(tick) * tickInterval
                        VStack(alignment: .leading, spacing: 5) {
                            Text(rulerLabel(tickTime))
                                .font(.system(size: 8, weight: .medium, design: .monospaced))
                                .foregroundStyle(AetherTheme.secondaryText)
                            Rectangle().fill(AetherTheme.separator).frame(width: 1, height: 8)
                        }
                        .offset(x: offset + CGFloat(tickTime) * pointsPerSecond)
                    }

                    ForEach(markers) { marker in
                        let markerColor: Color = marker.color == "Orange" ? .orange : AetherTheme.accent
                        Button {
                            onSeek(TimelineTimebase.seconds(for: marker.frame, frameRate: frameRate))
                        } label: {
                            VStack(spacing: 0) {
                                Image(systemName: "diamond.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(markerColor)
                                Rectangle().fill(markerColor.opacity(0.85)).frame(width: 1, height: 17)
                            }
                            .frame(width: 16, height: 28)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Marker at frame \(marker.frame), \(TimelineTimebase.timecode(for: marker.frame, frameRate: frameRate))")
                        .contextMenu {
                            Text("Frame \(marker.frame)")
                            Text("Time \(TimelineTimebase.timecode(for: marker.frame, frameRate: frameRate))")
                            Text("Timeline position \(marker.positionInFrames) frames")
                        }
                        .offset(x: offset + CGFloat(TimelineTimebase.seconds(for: marker.frame, frameRate: frameRate)) * pointsPerSecond)
                    }
                }
                .frame(width: proxy.size.width, height: 35, alignment: .topLeading)
                .clipped()
                .contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if rulerStartTime == nil {
                                rulerStartTime = currentTime + Double(value.startLocation.x - laneWidth / 2) / Double(pointsPerSecond)
                            }
                            let delta = Double(value.translation.width) / Double(pointsPerSecond)
                            onScrub(frameAlignedTime(max((rulerStartTime ?? currentTime) - delta, 0)))
                        }
                        .onEnded { _ in
                            rulerStartTime = nil
                            onSeek(currentTime)
                        }
                )
            }
            .frame(width: laneWidth, height: 35)
            .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
        }
        .frame(height: 35)
        .background(AetherTheme.surface)
    }

    private func trackRow(_ asset: MediaAsset, clips: [TimelineClip], index: Int, laneWidth: CGFloat, offset: CGFloat) -> some View {
        let selected = selectedAssetIDs.contains(asset.id) || selectedAssetID == asset.id
        let tint = color(for: asset.labelColor)

        return HStack(spacing: 0) {
            Button {
                selectLayer(asset.id)
            } label: {
                HStack(spacing: 5) {
                    Text(String(format: "%02d", index + 1))
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .foregroundStyle(selected ? AetherTheme.background : AetherTheme.secondaryText)
                        .frame(width: 14, height: 14)
                        .background(selected ? tint : AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 4))
                    Image(systemName: icon(for: asset.kind))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(selected ? tint : AetherTheme.secondaryText)
                        .frame(width: 12)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(asset.originalName)
                            .font(.system(size: 7.5, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(asset.kind.rawValue.uppercased())
                            .font(.system(size: 5.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(AetherTheme.secondaryText)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 5)
                .frame(width: labelWidth, height: 38)
                .background(selected ? AetherTheme.elevated : AetherTheme.surface)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button { selectLayer(asset.id) } label: { Label(selected ? "Deselect Layer" : "Select Layer", systemImage: "cursorarrow") }
                Button {
                    isSelectionMode = true
                    selectedAssetIDs.insert(asset.id)
                    selectedAssetID = asset.id
                } label: { Label("Select Multiple", systemImage: "checkmark.circle.badge.plus") }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    ForEach(clips) { clip in
                        let startSeconds = TimelineTimebase.seconds(for: clip.startFrame, frameRate: frameRate)
                        let durationSeconds = Double(clip.durationFrames) / Double(TimelineTimebase.normalizedFrameRate(frameRate))
                        let clipWidth = max(CGFloat(durationSeconds) * pointsPerSecond, 18)
                        let clipOffset = offset + CGFloat(startSeconds) * pointsPerSecond + (draggingClipID == clip.id ? clipDragTranslation : 0)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(selected ? tint.opacity(0.25) : tint.opacity(0.13))
                            .frame(width: clipWidth, height: 24)
                            .overlay {
                                ZStack {
                                    if asset.kind == .audio, let waveform = waveforms[asset.id] {
                                        let startFraction = min(max(Double(clip.sourceStartFrame) / Double(TimelineTimebase.normalizedFrameRate(frameRate)) / max(waveform.durationSeconds, 0.001), 0), 1)
                                        let sourceDuration = Double(clip.durationFrames) * clip.playbackRate / Double(TimelineTimebase.normalizedFrameRate(frameRate))
                                        let endFraction = min(max(startFraction + sourceDuration / max(waveform.durationSeconds, 0.001), startFraction), 1)
                                        AudioWaveformShape(
                                            samples: waveform.samples,
                                            startFraction: startFraction,
                                            endFraction: endFraction,
                                            reversed: clip.reversesPlayback
                                        )
                                        .stroke(tint.opacity(selected ? 0.9 : 0.65), lineWidth: 0.8)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .offset(y: 4)
                                    }
                                    HStack(spacing: 6) {
                                        Capsule().fill(tint).frame(width: 3, height: 14)
                                        if asset.kind == .audio { Image(systemName: "waveform").font(.system(size: 9, weight: .bold)) }
                                        Text(asset.originalName).font(.system(size: 8, weight: .semibold)).lineLimit(1)
                                        Spacer(minLength: 4)
                                    }
                                    .foregroundStyle(selected ? tint : AetherTheme.primaryText)
                                    .padding(.horizontal, 5)
                                }
                            }
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected ? tint : tint.opacity(0.32), lineWidth: selected ? 1.4 : 0.8))
                            .overlay(alignment: .leading) { Capsule().fill(tint).frame(width: 4, height: 19).padding(.leading, 1) }
                            .overlay(alignment: .trailing) { Capsule().fill(tint).frame(width: 4, height: 19).padding(.trailing, 1) }
                            .offset(x: clipOffset)
                            .contentShape(Rectangle())
                            .onTapGesture { selectLayer(asset.id) }
                            .gesture(
                                DragGesture(minimumDistance: 5)
                                    .onChanged { value in
                                        guard !isSelectedLayerLocked else { return }
                                        if draggingClipID != clip.id {
                                            draggingClipID = clip.id
                                            clipDragStartFrame = clip.startFrame
                                        }
                                        guard draggingClipID == clip.id, let origin = clipDragStartFrame else { return }
                                        clipDragTranslation = value.translation.width
                                    }
                                    .onEnded { value in
                                        guard let origin = clipDragStartFrame else {
                                            draggingClipID = nil
                                            clipDragTranslation = 0
                                            return
                                        }
                                        let delta = Int((value.translation.width / pointsPerSecond * CGFloat(TimelineTimebase.normalizedFrameRate(frameRate))).rounded())
                                        let candidates = markers.map(\.frame) + self.clips.filter { $0.id != clip.id }.flatMap { [$0.startFrame, $0.endFrame] }
                                        let target = TimelineEngine.snappedFrame(max(origin + delta, 0), candidates: candidates, tolerance: max(frameRate / 8, 1))
                                        onMoveClip(clip.id, target, true)
                                        draggingClipID = nil
                                        clipDragStartFrame = nil
                                        clipDragTranslation = 0
                                    }
                            )
                    }
                }
                .frame(width: proxy.size.width, height: 38, alignment: .leading)
                .background {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedAssetID = nil
                            selectedAssetIDs.removeAll()
                            isSelectionMode = false
                        }
                }
                .clipped()
            }
            .frame(width: laneWidth, height: 38)
            .background(AetherTheme.background.opacity(0.8))
        }
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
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

    private func keyframeTrackRow(laneWidth: CGFloat, offset: CGFloat) -> some View {
        HStack(spacing: 0) {
            Text("KEYFRAMES")
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(AetherTheme.secondaryText)
                .frame(width: labelWidth, alignment: .leading)
                .padding(.leading, 12)
            GeometryReader { proxy in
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
                        .offset(x: offset + CGFloat(TimelineTimebase.seconds(for: keyframe.frame, frameRate: frameRate)) * pointsPerSecond)
                        .accessibilityLabel("\(keyframe.property) keyframe at frame \(keyframe.frame)")
                    }
                }
                .frame(width: proxy.size.width, height: 22)
                .clipped()
            }
            .frame(width: laneWidth, height: 22)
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

    private var rulerTickInterval: Double {
        if pointsPerSecond >= 12 { return 1 }
        if pointsPerSecond >= 6 { return 5 }
        if pointsPerSecond >= 3 { return 10 }
        if pointsPerSecond >= 1.5 { return 30 }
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
