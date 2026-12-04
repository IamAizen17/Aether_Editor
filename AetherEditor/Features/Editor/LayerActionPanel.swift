import SwiftUI

struct LayerActionPanel: View {
    let asset: MediaAsset
    var isLocked: Bool = false
    var hasAudio: Bool = false
    let onAction: (String) -> Void

    private var supportsSpeed: Bool { asset.kind == .video || asset.kind == .audio }
    private var supportsVolume: Bool { asset.kind == .audio || (asset.kind == .video && hasAudio) }

    var body: some View {
        VStack(spacing: 6) {
            actionRow {
                if supportsSpeed { action("Speed", "speedometer", "Speed") }
                action("Cut Left", "scissors", "Cut From Left")
                action("Split", "arrow.up.and.down", "Split From Center")
                action("Cut Right", "scissors", "Cut From Right")
                if supportsVolume { action("Volume", "speaker.wave.2", "Volume") }
            }
            actionRow {
                action("Border & Shadow", "square.on.square", "Border and Shadow")
                action("Blend & Opacity", "circle.lefthalf.filled", "Blending and Opacity")
                action("Edit Shape", "pentagon", "Edit Shape")
            }
            actionRow {
                action("Transform", "move.3d", "Move and Transform")
                action("Presets", "square.grid.2x2", "Presets")
                action("Effects", "slider.horizontal.3", "Effects")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(AetherTheme.surface)
        .overlay(alignment: .top) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private func actionRow(@ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 6, content: content)
            .frame(maxWidth: .infinity)
    }

    private func action(_ title: String, _ symbol: String, _ identifier: String) -> some View {
        Button { onAction(identifier) } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                Text(title).font(.system(size: 8, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .foregroundStyle(AetherTheme.primaryText)
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(AetherTheme.separator, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
        .accessibilityLabel(title)
    }
}
