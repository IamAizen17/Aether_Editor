import SwiftUI

struct TimelinePanel: View {
    let media: [MediaAsset]
    @Binding var selectedAssetID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("TRACKS")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                Text("00:00:00:00")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.78))
                Button { } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AetherTheme.accent)
                        .frame(width: 28, height: 28)
                }
                .accessibilityLabel("Add track unavailable")
                .disabled(true)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)

            ruler
            if media.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "rectangle.stack")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(AetherTheme.secondaryText)
                    Text("Import media to build your timeline")
                        .font(.system(size: 11))
                        .foregroundStyle(AetherTheme.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(media.indices, id: \.self) { index in
                            trackRow(media[index], index: index)
                        }
                    }
                    .padding(10)
                }
            }
        }
        .background(AetherTheme.surface)
        .onAppear {
            if selectedAssetID == nil {
                selectedAssetID = media.first?.id
            }
        }
    }

    private var ruler: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { tick in
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(format: "00:%02d", tick * 5))
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .foregroundStyle(AetherTheme.subtleText)
                    Rectangle().fill(AetherTheme.separator).frame(width: 1, height: 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 13)
        .padding(.top, 7)
        .padding(.bottom, 5)
        .background(AetherTheme.background.opacity(0.45))
    }

    private func trackRow(_ asset: MediaAsset, index: Int) -> some View {
        Button { selectedAssetID = asset.id } label: {
            HStack(spacing: 8) {
                Image(systemName: icon(for: asset.kind))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AetherTheme.accent)
                    .frame(width: 25, height: 25)
                    .background(AetherTheme.background, in: RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 2) {
                    Text("L\(index + 1)")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(AetherTheme.secondaryText)
                    Text(asset.originalName)
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(1)
                        .foregroundStyle(.white)
                }
                Rectangle()
                    .fill(selectedAssetID == asset.id ? AetherTheme.accent.opacity(0.3) : AetherTheme.accent.opacity(0.14))
                    .frame(height: 25)
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(selectedAssetID == asset.id ? AetherTheme.accent : AetherTheme.accent.opacity(0.65))
                            .frame(width: max(28, CGFloat((asset.originalName.count * 7) % 115) + 45), height: 25)
                            .overlay(alignment: .leading) {
                                Text(asset.originalName)
                                    .font(.system(size: 8, weight: .medium))
                                    .foregroundStyle(.black.opacity(0.8))
                                    .lineLimit(1)
                                    .padding(.horizontal, 6)
                            }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .padding(5)
            .background(selectedAssetID == asset.id ? AetherTheme.elevated : Color.clear, in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Select track \(index + 1), \(asset.originalName)")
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
