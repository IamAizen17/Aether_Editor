import SwiftUI

struct TimelinePanel: View {
    let media: [MediaAsset]
    @Binding var selectedAssetID: UUID?
    @State private var zoom: CGFloat = 1

    var body: some View {
        VStack(spacing: 0) {
            ruler
            if media.isEmpty {
                emptyState
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 1) {
                        ForEach(Array(media.enumerated()), id: \.element.id) { index, asset in
                            trackRow(asset, index: index)
                        }
                    }
                    .padding(.bottom, 14)
                }
            }
        }
        .background(AetherTheme.background)
        .gesture(MagnificationGesture().onEnded { zoom = min(max(zoom * $0, 0.55), 2.5) })
    }

    private var ruler: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal")
                Text("LAYERS")
            }
            .font(.system(size: 9, weight: .bold))
            .tracking(1)
            .foregroundStyle(AetherTheme.secondaryText)
            .frame(width: 104, alignment: .leading)
            .padding(.leading, 12)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(0..<9, id: \.self) { tick in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(tick == 0 ? "00:00" : String(format: "%02d:%02d", tick / 2, tick % 2 == 0 ? 0 : 30))
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(AetherTheme.secondaryText)
                            Rectangle().fill(AetherTheme.separator).frame(width: 1, height: 8)
                        }
                        .frame(width: 72 * zoom, alignment: .leading)
                    }
                }
                .padding(.leading, 9)
            }
        }
        .frame(height: 36)
        .background(AetherTheme.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private func trackRow(_ asset: MediaAsset, index: Int) -> some View {
        let selected = selectedAssetID == asset.id
        return HStack(spacing: 0) {
            Button {
                selectedAssetID = selected ? nil : asset.id
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: icon(for: asset.kind))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(selected ? AetherTheme.background : AetherTheme.accent)
                        .frame(width: 25, height: 25)
                        .background(selected ? AetherTheme.accent : AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 7))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("LAYER \(String(format: "%02d", index + 1))")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(AetherTheme.subtleText)
                        Text(asset.originalName)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 9)
                .frame(width: 104, height: 52, alignment: .leading)
                .background(selected ? AetherTheme.accent.opacity(0.10) : AetherTheme.surface)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button { selectedAssetID = asset.id } label: { Label("Select Layer", systemImage: "cursorarrow") }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .leading) {
                    HStack(spacing: 0) {
                        ForEach(0..<8, id: \.self) { _ in
                            Rectangle().fill(AetherTheme.separator)
                                .frame(width: 1)
                                .frame(maxHeight: .infinity)
                                .frame(width: 72 * zoom, alignment: .leading)
                        }
                    }
                    RoundedRectangle(cornerRadius: 6)
                        .fill(LinearGradient(colors: [AetherTheme.accent.opacity(selected ? 0.32 : 0.20), AetherTheme.accent.opacity(0.10)], startPoint: .top, endPoint: .bottom))
                        .frame(width: clipWidth(for: asset), height: 34)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected ? AetherTheme.accent : AetherTheme.accent.opacity(0.38), lineWidth: selected ? 1.4 : 0.8))
                        .overlay {
                            HStack(spacing: 6) {
                                Capsule().fill(AetherTheme.accent).frame(width: 3, height: 22)
                                if asset.kind == .audio { Image(systemName: "waveform").font(.system(size: 9, weight: .bold)) }
                                Text(asset.originalName).font(.system(size: 9, weight: .semibold)).lineLimit(1)
                                Spacer(minLength: 2)
                                Capsule().fill(AetherTheme.accent).frame(width: 3, height: 22)
                            }
                            .foregroundStyle(AetherTheme.primaryText.opacity(0.9))
                            .padding(.horizontal, 5)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { selectedAssetID = asset.id }
                }
                .padding(.leading, 9)
                .frame(minHeight: 52)
            }
            .background(AetherTheme.background.opacity(0.65))
        }
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private var emptyState: some View {
        VStack(spacing: 9) {
            Image(systemName: "rectangle.stack").font(.system(size: 24, weight: .light))
                .foregroundStyle(AetherTheme.secondaryText)
            Text("Your timeline is empty").font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AetherTheme.primaryText.opacity(0.82))
            Text("Import media to create your first layer").font(.system(size: 10))
                .foregroundStyle(AetherTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func clipWidth(for asset: MediaAsset) -> CGFloat {
        CGFloat(min(max(asset.originalName.count * 7, 105), 250)) * zoom
    }

    private func icon(for kind: MediaKind) -> String {
        switch kind {
        case .video: return "video"
        case .image: return "photo"
        case .audio: return "waveform"
        case .unknown: return "doc"
        }
    }
}
