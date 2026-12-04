import SwiftUI

struct TimelinePanel: View {
    let media: [MediaAsset]
    @Binding var selectedAssetID: UUID?
    var isSelectedLayerLocked: Bool = false
    var showKeyframeTracks: Bool = false
    var markers: [Double] = []
    @State private var scale: CGFloat = 1

    var body: some View {
        VStack(spacing: 0) {
            timelineRuler
            if media.isEmpty {
                emptyState
            } else {
                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        ForEach(media.indices, id: \.self) { index in
                            trackRow(media[index], index: index)
                            if showKeyframeTracks && selectedAssetID == media[index].id {
                                keyframeTrackRow
                            }
                        }
                    }
                    .padding(.bottom, 18)
                }
            }
        }
        .background(AetherTheme.background)
    }

    private var timelineRuler: some View {
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "square.stack.3d.up").font(.system(size: 10, weight: .semibold))
                Text("LAYERS").font(.system(size: 8, weight: .bold)).tracking(1)
            }
            .foregroundStyle(AetherTheme.secondaryText)
            .frame(width: 112, alignment: .leading)
            .padding(.leading, 12)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(0..<13, id: \.self) { tick in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(tick == 0 ? "00:00" : String(format: "%02d:%02d", tick / 2, tick.isMultiple(of: 2) ? 0 : 30))
                                .font(.system(size: 8, weight: .medium, design: .monospaced))
                                .foregroundStyle(AetherTheme.secondaryText)
                            Rectangle().fill(AetherTheme.separator).frame(width: 1, height: 8)
                        }
                        .frame(width: 68, alignment: .leading)
                    }
                }
                .padding(.leading, 9)
            }
            .overlay(alignment: .topLeading) {
                ForEach(markers.indices, id: \.self) { index in
                    VStack(spacing: 0) {
                        Image(systemName: "diamond.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Color.orange)
                        Rectangle()
                            .fill(Color.orange.opacity(0.8))
                            .frame(width: 1, height: 17)
                    }
                    .offset(x: CGFloat(max(markers[index], 0) / 30 * 68) + 9, y: 0)
                }
                .allowsHitTesting(false)
            }
        }
        .frame(height: 35)
        .background(AetherTheme.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private func trackRow(_ asset: MediaAsset, index: Int) -> some View {
        let selected = selectedAssetID == asset.id
        let tint = color(for: asset.labelColor)
        return HStack(spacing: 0) {
            Button { selectedAssetID = selected ? nil : asset.id } label: {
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
                .frame(width: 112, height: 46)
                .background(selected ? AetherTheme.elevated : AetherTheme.surface)
            }
            .buttonStyle(.plain)
            .disabled(selected && isSelectedLayerLocked)
            .contextMenu {
                Button { selectedAssetID = asset.id } label: { Label("Select Layer", systemImage: "cursorarrow") }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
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
                        .onTapGesture {
                            if !(selected && isSelectedLayerLocked) {
                                selectedAssetID = asset.id
                            }
                        }
                    Spacer(minLength: 260)
                }
                .padding(.leading, 9)
                .frame(minHeight: 46)
            }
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
                .frame(width: 112, alignment: .leading)
                .padding(.leading, 12)
            Rectangle()
                .fill(AetherTheme.accent.opacity(0.25))
                .frame(height: 1)
                .overlay(alignment: .leading) {
                    Image(systemName: "diamond.fill")
                        .font(.system(size: 7))
                        .foregroundStyle(AetherTheme.accent)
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

    private func clipWidth(for asset: MediaAsset) -> CGFloat {
        CGFloat(min(max(asset.originalName.count * 7, 112), 260)) * scale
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
