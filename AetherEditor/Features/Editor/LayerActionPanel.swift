import SwiftUI

struct LayerActionPanel: View {
    let asset: MediaAsset
    var isLocked: Bool = false
    var hasAudio: Bool = false
    let onAction: (String) -> Void

    private var supportsSpeed: Bool { asset.kind == .video || asset.kind == .audio }
    private var supportsVolume: Bool { asset.kind == .audio || (asset.kind == .video && hasAudio) }

    private var actions: [(String, String, String)] {
        var values: [(String, String, String)] = []
        if supportsSpeed { values.append(("Speed", "speedometer", "Speed")) }
        values += [
            ("Trim", "scissors", "Cut From Left"),
            ("Split", "arrow.triangle.branch", "Split From Center"),
            ("Volume", "speaker.wave.2", "Volume"),
            ("Transform", "move.3d", "Move and Transform"),
            ("Effects", "slider.horizontal.3", "Effects"),
            ("Blend", "circle.lefthalf.filled", "Blending and Opacity"),
            ("Shadow", "square.on.square", "Border and Shadow"),
            ("Presets", "square.grid.2x2", "Presets")
        ]
        return values.filter { $0.0 != "Volume" || supportsVolume }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Capsule().fill(AetherTheme.secondaryText.opacity(0.42)).frame(width: 22, height: 3)
                Text("LAYER CONTROLS")
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                Text(asset.originalName)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(AetherTheme.primaryText)
                    .lineLimit(1)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(actions, id: \.2) { action in
                        Button { onAction(action.2) } label: {
                            VStack(spacing: 5) {
                                Image(systemName: action.1).font(.system(size: 14, weight: .semibold))
                                Text(action.0).font(.system(size: 8, weight: .semibold))
                            }
                            .foregroundStyle(isLocked ? AetherTheme.secondaryText : AetherTheme.primaryText)
                            .frame(width: 56, height: 48)
                            .background(AetherTheme.elevated.opacity(0.9), in: RoundedRectangle(cornerRadius: 11))
                            .overlay(RoundedRectangle(cornerRadius: 11).stroke(AetherTheme.separator, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(isLocked)
                        .accessibilityLabel(action.0)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AetherTheme.separator.opacity(0.9), lineWidth: 1))
        .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
    }
}
