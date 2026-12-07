import SwiftUI

private struct LayerPanelAction: Identifiable {
    let title: String
    let symbol: String
    let identifier: String
    var isActive = false
    var id: String { identifier }
}

struct LayerActionPanel: View {
    let asset: MediaAsset
    var isLocked: Bool = false
    var hasAudio: Bool = false
    @Binding var isExpanded: Bool
    let onAction: (String) -> Void

    private var supportsSpeed: Bool { asset.kind == .video || asset.kind == .audio }
    private var supportsClipEditing: Bool { asset.kind == .video || asset.kind == .image || asset.kind == .audio }
    private var supportsVolume: Bool { asset.kind == .audio || (asset.kind == .video && hasAudio) }

    private var actions: [LayerPanelAction] {
        var values: [LayerPanelAction] = []
        if asset.kind == .precomposition { values.append(.init(title: "Open", symbol: "arrow.up.forward.app", identifier: "Open Precomposition")) }
        if supportsSpeed { values.append(.init(title: "Speed", symbol: "speedometer", identifier: "Speed")) }
        if asset.kind == .text { values.append(.init(title: "Text", symbol: "textformat", identifier: "Edit Text")) }
        values += [
            .init(title: "Trim", symbol: "scissors", identifier: "Cut From Left"),
            .init(title: "Split", symbol: "arrow.triangle.branch", identifier: "Split From Center"),
            .init(title: "Volume", symbol: "speaker.wave.2", identifier: "Volume"),
            .init(title: "Keyframe", symbol: "diamond.fill", identifier: "Add Keyframe"),
            .init(title: "Transform", symbol: "move.3d", identifier: "Move and Transform"),
            .init(title: "Effects", symbol: "slider.horizontal.3", identifier: "Effects"),
            .init(title: "Blend", symbol: "circle.lefthalf.filled", identifier: "Blending and Opacity"),
            .init(title: "Shadow", symbol: "square.on.square", identifier: "Border and Shadow"),
            .init(title: "Presets", symbol: "square.grid.2x2", identifier: "Presets")
        ]
        return values.filter { action in
            if action.identifier == "Volume" { return supportsVolume }
            if action.identifier == "Cut From Left" || action.identifier == "Split From Center" {
                return supportsClipEditing
            }
            return true
        }
    }

    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 0), count: 5)
    }

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(AetherTheme.secondaryText.opacity(0.5))
                .frame(width: 32, height: 3)
                .padding(.top, 7)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { isExpanded.toggle() }
                }

            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { isExpanded.toggle() }
                } label: {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AetherTheme.secondaryText)
                        .frame(width: 28, height: 28)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("SELECTED LAYER")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .tracking(1)
                        .foregroundStyle(AetherTheme.secondaryText)
                    Text(asset.originalName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AetherTheme.primaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(isExpanded ? "TOOLS" : "LAYER")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(AetherTheme.accent)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 6)

            LazyVGrid(columns: gridColumns, spacing: 0) {
                ForEach(isExpanded ? actions : Array(actions.prefix(5))) { action in
                    Button { onAction(action.identifier) } label: {
                        VStack(spacing: 5) {
                            Image(systemName: action.symbol)
                                .font(.system(size: 15, weight: .semibold))
                            Text(action.title)
                                .font(.system(size: 8, weight: .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(isLocked ? AetherTheme.subtleText : (action.isActive ? AetherTheme.accent : AetherTheme.primaryText))
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(action.isActive ? AetherTheme.accent.opacity(0.09) : AetherTheme.surface)
                        .overlay(Rectangle().stroke(AetherTheme.separator.opacity(0.85), lineWidth: 0.5))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isLocked)
                }
            }
            .padding(.horizontal, 0)
            .padding(.bottom, 8)
        }
        .background(AetherTheme.surface)
        .overlay(alignment: .top) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 12)
                .onEnded { value in
                    if value.translation.height < -24 {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { isExpanded = true }
                    } else if value.translation.height > 24 {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { isExpanded = false }
                    }
                }
        )
    }

}
