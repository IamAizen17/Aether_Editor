import SwiftUI

struct TimelinePanel: View {
    let media: [MediaAsset]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("TIMELINE").font(.caption.weight(.bold)).tracking(1.4)
                Spacer()
                Text("00:00:00:00").font(.system(.caption, design: .monospaced)).foregroundStyle(AetherTheme.secondaryText)
            }
            Rectangle().fill(AetherTheme.elevated).frame(height: 1)
            if media.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "rectangle.stack").font(.title2).foregroundStyle(AetherTheme.secondaryText)
                    Text("Import media to begin").font(.caption).foregroundStyle(AetherTheme.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 7) {
                        ForEach(media) { asset in
                            HStack(spacing: 9) {
                                Image(systemName: icon(for: asset.kind))
                                    .frame(width: 28, height: 28)
                                    .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 6))
                                Text(asset.originalName).font(.caption).lineLimit(1)
                                Spacer()
                                Text(asset.kind.rawValue.uppercased()).font(.system(size: 9, weight: .bold)).foregroundStyle(AetherTheme.secondaryText)
                            }
                            .padding(7)
                            .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 9))
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(AetherTheme.surface)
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
