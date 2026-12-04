import SwiftUI

struct TimelinePanel: View {
    let media: [MediaAsset]
    @Binding var selectedAssetID: UUID?
    var isSelectedLayerLocked: Bool = false
    var showKeyframeTracks: Bool = false
    var markers: [Double] = []
    @Binding var currentTime: Double
    var duration: Double
    var frameRate: Int
    var onSeek: (Double) -> Void

    @State private var scrubStartTime: Double?

    private let labelWidth: CGFloat = 112
    private let pointsPerSecond: CGFloat = 68.0 / 30.0

    var body: some View {
        GeometryReader { geometry in
            let laneWidth = max(geometry.size.width - labelWidth, 1)
            let safeDuration = max(duration.isFinite ? duration : 60, 60)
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
                                trackRow(asset, index: index, laneWidth: laneWidth, contentWidth: contentWidth, offset: offset)
                                if showKeyframeTracks && selectedAssetID == asset.id {
                                    keyframeTrackRow
                                }
                            }
                        }
                        .padding(.bottom, 18)
                    }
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

                    ForEach(markers.indices, id: \.self) { index in
                        VStack(spacing: 0) {
                            Image(systemName: "diamond.fill")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.orange)
                            Rectangle().fill(Color.orange.opacity(0.8)).frame(width: 1, height: 17)
                        }
                        .offset(x: offset + CGFloat(markers[index]) * pointsPerSecond + 9, y: 0)
                    }
                }
                .frame(width: proxy.size.width, height: 35, alignment: .topLeading)
                .clipped()
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if scrubStartTime == nil { scrubStartTime = currentTime }
                            let delta = (value.location.x - laneWidth / 2) / pointsPerSecond
                            let raw = max((scrubStartTime ?? currentTime) + delta, 0)
                            onSeek(snappedTime(raw))
                        }
                        .onEnded { _ in scrubStartTime = nil }
                )
            }
            .frame(width: laneWidth, height: 35)
            .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
        }
        .frame(height: 35)
        .background(AetherTheme.surface)
    }

    private func trackRow(_ asset: MediaAsset, index: Int, laneWidth: CGFloat, contentWidth: CGFloat, offset: CGFloat) -> some View {
        let selected = selectedAssetID == asset.id
        let tint = color(for: asset.labelColor)
        return HStack(spacing: 0) {
            Button {
                selectedAssetID = selected ? nil : asset.id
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
                Button { selectedAssetID = selected ? nil : asset.id } label: { Label(selected ? "Deselect Layer" : "Select Layer", systemImage: "cursorarrow") }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(selected ? tint.opacity(0.25) : tint.opacity(0.13))
                        .frame(width: clipWidth(for: asset), height: 30)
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
                        .offset(x: offset + 9)
                        .contentShape(Rectangle())
                        .onTapGesture { selectedAssetID = selected ? nil : asset.id }
                }
                .frame(width: proxy.size.width, height: 46, alignment: .leading)
                .clipped()
            }
            .frame(width: laneWidth, height: 46)
            .background(AetherTheme.background.opacity(0.8))
        }
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private var keyframeTrackRow: some View {
        HStack(spacing: 0) {
            Text("KEYFRAMES")
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(AetherTheme.secondaryText)
                .frame(width: labelWidth, alignment: .leading)
                .padding(.leading, 12)
            Rectangle()
                .fill(AetherTheme.accent.opacity(0.25))
                .frame(height: 1)
                .overlay(alignment: .leading) {
                    Image(systemName: "diamond.fill").font(.system(size: 7)).foregroundStyle(AetherTheme.accent)
                }
            Spacer(minLength: 0)
        }
        .frame(height: 22)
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
        let fps = Double(max(frameRate, 1))
        let frameSnapped = (seconds * fps).rounded() / fps
        if let marker = markers.min(by: { abs($0 - frameSnapped) < abs($1 - frameSnapped) }),
           abs(marker - frameSnapped) <= 0.5 {
            return marker
        }
        return frameSnapped
    }

    private func clipWidth(for asset: MediaAsset) -> CGFloat {
        CGFloat(min(max(asset.originalName.count * 7, 112), 260))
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
        }
    }
}
