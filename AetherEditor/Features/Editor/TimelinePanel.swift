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
    @Binding var currentTime: Double
    var duration: Double
    var frameRate: Int
    var onSeek: (Double) -> Void
    var onMoveClip: (UUID, Int, Bool) -> Void

    @State private var panStartTime: Double?
    @State private var rulerStartTime: Double?
    @State private var draggingClipID: UUID?
    @State private var clipDragStartFrame: Int?

    private let labelWidth: CGFloat = 112
    private let pointsPerSecond: CGFloat = 68.0 / 30.0

    var body: some View {
        GeometryReader { geometry in
            let laneWidth = max(geometry.size.width - labelWidth, 1)
            let safeDuration = max(duration.isFinite ? duration : 60, 1)
            let contentWidth = max(laneWidth * 2, CGFloat(safeDuration) * pointsPerSecond + laneWidth)
            let offset = laneWidth / 2 - CGFloat(max(currentTime, 0)) * pointsPerSecond

            VStack(spacing: 0) {
                ruler(laneWidth: laneWidth, contentWidth: contentWidth, offset: offset)
                if media.isEmpty {
                    emptyState
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 0) {
                            ForEach(media.indices, id: \.self) { index in
                                let asset = media[index]
                                let assetClips = clips.filter { $0.mediaID == asset.id }.sorted { $0.startFrame < $1.startFrame }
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
                                onSeek(snappedTime(max((panStartTime ?? currentTime) - delta, 0)))
                            }
                            .onEnded { _ in panStartTime = nil }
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
        .background(AetherTheme.background)
    }

    private func ruler(laneWidth: CGFloat, contentWidth: CGFloat, offset: CGFloat) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "square.stack.3d.up").font(.system(size: 10, weight: .semibold))
                Text("LAYERS").font(.system(size: 8, weight: .bold)).tracking(1)
            }
            .foregroundStyle(AetherTheme.secondaryText)
            .frame(width: labelWidth, alignment: .leading)
            .padding(.leading, 12)

            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ForEach(0..<max(Int(ceil(contentWidth / 68)) + 1, 2), id: \.self) { tick in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(tick == 0 ? "00:00" : String(format: "%02d:%02d", tick / 2, tick.isMultiple(of: 2) ? 0 : 30))
                                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                                    .foregroundStyle(AetherTheme.secondaryText)
                                Rectangle().fill(AetherTheme.separator).frame(width: 1, height: 8)
                            }
                            .frame(width: 68, alignment: .leading)
                        }
                    }
                    .offset(x: offset + 9)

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
                        .offset(x: offset + CGFloat(TimelineTimebase.seconds(for: marker.frame, frameRate: frameRate)) * pointsPerSecond + 1)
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
                            onSeek(snappedTime(max((rulerStartTime ?? currentTime) - delta, 0)))
                        }
                        .onEnded { _ in rulerStartTime = nil }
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
                HStack(spacing: 7) {
                    Text(String(format: "%02d", index + 1))
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(selected ? AetherTheme.background : AetherTheme.secondaryText)
                        .frame(width: 19, height: 19)
                        .background(selected ? tint : AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(asset.originalName)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            Image(systemName: icon(for: asset.kind))
                            Text(asset.kind.rawValue.uppercased())
                        }
                        .font(.system(size: 7, weight: .medium, design: .monospaced))
                        .foregroundStyle(AetherTheme.secondaryText)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .frame(width: labelWidth, height: 46)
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
                        let clipOffset = offset + CGFloat(startSeconds) * pointsPerSecond + 9
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(selected ? tint.opacity(0.25) : tint.opacity(0.13))
                            .frame(width: clipWidth, height: 30)
                            .overlay {
                                HStack(spacing: 6) {
                                    Capsule().fill(tint).frame(width: 3, height: 18)
                                    if asset.kind == .audio { Image(systemName: "waveform").font(.system(size: 9, weight: .bold)) }
                                    Text(asset.originalName).font(.system(size: 9, weight: .semibold)).lineLimit(1)
                                    Spacer(minLength: 4)
                                }
                                .foregroundStyle(selected ? tint : AetherTheme.primaryText)
                                .padding(.horizontal, 8)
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
                                        let delta = Int((value.translation.width / pointsPerSecond * CGFloat(TimelineTimebase.normalizedFrameRate(frameRate))).rounded())
                                        let candidates = markers.map(\.frame) + self.clips.filter { $0.id != clip.id }.flatMap { [$0.startFrame, $0.endFrame] }
                                        let target = TimelineEngine.snappedFrame(max(origin + delta, 0), candidates: candidates, tolerance: max(frameRate / 8, 1))
                                        onMoveClip(clip.id, target, false)
                                    }
                                    .onEnded { value in
                                        guard let origin = clipDragStartFrame else { return }
                                        let delta = Int((value.translation.width / pointsPerSecond * CGFloat(TimelineTimebase.normalizedFrameRate(frameRate))).rounded())
                                        let candidates = markers.map(\.frame) + self.clips.filter { $0.id != clip.id }.flatMap { [$0.startFrame, $0.endFrame] }
                                        let target = TimelineEngine.snappedFrame(max(origin + delta, 0), candidates: candidates, tolerance: max(frameRate / 8, 1))
                                        onMoveClip(clip.id, target, true)
                                        draggingClipID = nil
                                        clipDragStartFrame = nil
                                    }
                            )
                    }
                }
                .frame(width: proxy.size.width, height: 46, alignment: .leading)
                .clipped()
            }
            .frame(width: laneWidth, height: 46)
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

    private func snappedTime(_ seconds: Double) -> Double {
        let frame = TimelineTimebase.frame(for: seconds, frameRate: frameRate)
        let candidates = markers.map(\.frame) + clips.flatMap { [$0.startFrame, $0.endFrame] }
        let snapped = TimelineEngine.snappedFrame(frame, candidates: candidates, tolerance: max(Int(Double(frameRate) * 0.08), 1))
        return TimelineTimebase.seconds(for: snapped, frameRate: frameRate)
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
        case .null: return "point.3.connected.trianglepath.dotted"
        case .adjustment: return "slider.horizontal.3"
        case .group: return "folder"
        case .camera: return "camera"
        }
    }
}
