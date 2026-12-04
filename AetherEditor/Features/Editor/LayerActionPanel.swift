import SwiftUI

private struct LayerPanelAction: Identifiable {
    let title: String
    let symbol: String
    let identifier: String
    var id: String { identifier }
}

struct LayerActionPanel: View {
    let asset: MediaAsset
    var isLocked: Bool = false
    var hasAudio: Bool = false
    let onAction: (String) -> Void

    private var supportsSpeed: Bool { asset.kind == .video || asset.kind == .audio }
    private var supportsVolume: Bool { asset.kind == .audio || (asset.kind == .video && hasAudio) }

    private var actions: [LayerPanelAction] {
        var values: [LayerPanelAction] = []
        if asset.kind == .precomposition { values.append(LayerPanelAction(title: "Open", symbol: "arrow.up.forward.app", identifier: "Open Precomposition")) }
        if supportsSpeed { values.append(LayerPanelAction(title: "Speed", symbol: "speedometer", identifier: "Speed")) }
        values += [
            LayerPanelAction(title: "Trim", symbol: "scissors", identifier: "Cut From Left"),
            LayerPanelAction(title: "Split", symbol: "arrow.triangle.branch", identifier: "Split From Center"),
            LayerPanelAction(title: "Volume", symbol: "speaker.wave.2", identifier: "Volume"),
            LayerPanelAction(title: "Keyframe", symbol: "diamond.fill", identifier: "Add Keyframe"),
            LayerPanelAction(title: "Transform", symbol: "move.3d", identifier: "Move and Transform"),
            LayerPanelAction(title: "Effects", symbol: "slider.horizontal.3", identifier: "Effects"),
            LayerPanelAction(title: "Blend", symbol: "circle.lefthalf.filled", identifier: "Blending and Opacity"),
            LayerPanelAction(title: "Shadow", symbol: "square.on.square", identifier: "Border and Shadow"),
            LayerPanelAction(title: "Presets", symbol: "square.grid.2x2", identifier: "Presets")
        ]
        return values.filter { $0.identifier != "Volume" || supportsVolume }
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
                    ForEach(actions) { action in
                        Button { onAction(action.identifier) } label: {
                            VStack(spacing: 5) {
                                Image(systemName: action.symbol).font(.system(size: 14, weight: .semibold))
                                Text(action.title).font(.system(size: 8, weight: .semibold))
                            }
                            .foregroundStyle(isLocked ? AetherTheme.secondaryText : AetherTheme.primaryText)
                            .frame(width: 56, height: 48)
                            .background(AetherTheme.elevated.opacity(0.9), in: RoundedRectangle(cornerRadius: 11))
                            .overlay(RoundedRectangle(cornerRadius: 11).stroke(AetherTheme.separator, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(isLocked)
                        .accessibilityLabel(action.title)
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
