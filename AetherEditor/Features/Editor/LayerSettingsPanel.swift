import SwiftUI

struct LayerSettingsPanel: View {
    let asset: MediaAsset
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Capsule().fill(Color.white.opacity(0.2)).frame(width: 38, height: 4).frame(maxWidth: .infinity).padding(.top, 10)
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Layer Settings").font(.system(size: 18, weight: .bold))
                    Text(asset.originalName).font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText).lineLimit(1)
                }
                Spacer()
                Button("Done") { dismiss() }.font(.system(size: 12, weight: .semibold)).foregroundStyle(AetherTheme.accent)
            }
            HStack(spacing: 12) {
                Image(systemName: icon(for: asset.kind)).font(.system(size: 20)).foregroundStyle(AetherTheme.accent)
                    .frame(width: 48, height: 48).background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 4) {
                    Text(asset.kind.rawValue.capitalized).font(.system(size: 13, weight: .semibold))
                    Text(asset.originalName).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText).lineLimit(1)
                }
            }
            Rectangle().fill(AetherTheme.separator).frame(height: 1)
            Text("LAYER CONTROLS").font(.system(size: 9, weight: .bold)).tracking(1.2).foregroundStyle(AetherTheme.secondaryText)
            Text("Transform, timing, blending, opacity, effects and animation controls will live here. Deselect the layer to return to project settings.")
                .font(.system(size: 12)).foregroundStyle(AetherTheme.secondaryText).fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(.horizontal, 18)
        .background(AetherTheme.surface)
        .preferredColorScheme(.dark)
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
