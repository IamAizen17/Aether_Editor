import SwiftUI

struct TimelinePanel: View {
    let media: [MediaAsset]
    @Binding var selectedAssetID: UUID?
    @State private var scale: CGFloat = 1

    var body: some View {
        VStack(spacing: 0) {
            ruler
            if media.isEmpty {
                emptyState
            } else {
                ScrollView(.vertical) {
                    VStack(spacing: 1) {
                        ForEach(media.indices, id: \.self) { index in
                            trackRow(media[index], index: index)
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
        .background(AetherTheme.background)
    }

    private var ruler: some View {
        HStack(spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "line.3.horizontal.decrease")
                Text("LAYERS")
            }
            .font(.system(size: 8, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(AetherTheme.secondaryText)
            .frame(width: 91, alignment: .leading)
            .padding(.leading, 11)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(0..<9, id: \.self) { tick in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(tick == 0 ? "00:00" : String(format: "%02d:%02d", tick / 2, tick % 2 == 0 ? 0 : 30))
                                .font(.system(size: 8, weight: .medium, design: .monospaced))
                                .foregroundStyle(AetherTheme.subtleText)
                            Rectangle().fill(AetherTheme.separator).frame(width: 1, height: 7)
                        }
                        .frame(width: 66, alignment: .leading)
                    }
                }
                .padding(.leading, 8)
            }
        }
        .frame(height: 31)
        .background(AetherTheme.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private func trackRow(_ asset: MediaAsset, index: Int) -> some View {
        let selected = selectedAssetID == asset.id
        return HStack(spacing: 0) {
            Button { selectedAssetID = selectedAssetID == asset.id ? nil : asset.id } label: {
                HStack(spacing: 7) {
                    Image(systemName: icon(for: asset.kind))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(selected ? AetherTheme.accent : AetherTheme.secondaryText)
                        .frame(width: 22, height: 22)
                        .background(AetherTheme.background, in: RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("L\(index + 1)")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(AetherTheme.subtleText)
                        Text(asset.originalName)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 9)
                .frame(width: 91, height: 47, alignment: .leading)
                .background(selected ? AetherTheme.elevated : AetherTheme.surface)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button { selectedAssetID = selectedAssetID == asset.id ? nil : asset.id } label: { Label("Select Layer", systemImage: "cursorarrow") }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(selected ? AetherTheme.accent.opacity(0.28) : AetherTheme.accent.opacity(0.16))
                        .frame(width: clipWidth(for: asset), height: 31)
                        .overlay {
                            HStack(spacing: 6) {
                                if asset.kind == .audio {
                                    Image(systemName: "waveform").font(.system(size: 9, weight: .bold))
                                }
                                Text(asset.originalName)
                                    .font(.system(size: 9, weight: .semibold))
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                            }
                            .foregroundStyle(selected ? AetherTheme.accent : Color.white.opacity(0.8))
                            .padding(.horizontal, 8)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(selected ? AetherTheme.accent : AetherTheme.accent.opacity(0.4), lineWidth: selected ? 1.2 : 0.7))
                        .onTapGesture { selectedAssetID = asset.id }
                    Spacer(minLength: 300)
                }
                .padding(.leading, 8)
                .frame(minHeight: 47)
            }
            .background(AetherTheme.background.opacity(0.65))
        }
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "rectangle.stack").font(.system(size: 22, weight: .light))
                .foregroundStyle(AetherTheme.secondaryText)
            Text("Your timeline is empty").font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
            Text("Import media to create your first layer").font(.system(size: 10))
                .foregroundStyle(AetherTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func clipWidth(for asset: MediaAsset) -> CGFloat {
        let base = CGFloat(min(max(asset.originalName.count * 7, 105), 250))
        return base * scale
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
