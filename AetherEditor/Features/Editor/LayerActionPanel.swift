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

    var body: some View {
        VStack(spacing: 9) {
            Capsule()
                .fill(AetherTheme.secondaryText.opacity(0.5))
                .frame(width: 34, height: 4)
                .padding(.top, 8)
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
            .padding(.horizontal, 12)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(actions) { action in
                        Button { onAction(action.identifier) } label: {
                            VStack(spacing: 6) {
                                Image(systemName: action.symbol).font(.system(size: 17, weight: .medium))
                                Text(action.title).font(.system(size: 9, weight: .medium))
                            }
                            .foregroundStyle(isLocked ? AetherTheme.subtleText : AetherTheme.primaryText)
                            .frame(width: 64, height: 58)
                            .background(AetherTheme.elevated.opacity(0.82), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherTheme.separator, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(isLocked)
                    }
                }
                .padding(.horizontal, 12)
            }
            if isExpanded {
                HStack(spacing: 8) {
                    quickAction("Transform", symbol: "move.3d", action: "Move and Transform")
                    quickAction("Effects", symbol: "camera.filters", action: "Effects")
                    quickAction("Keyframes", symbol: "diamond", action: "Add Keyframe")
                    quickAction("Trim", symbol: "scissors", action: "Cut From Left")
                }
                .padding(.horizontal, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AetherTheme.separator.opacity(0.9), lineWidth: 1))
        .shadow(color: .black.opacity(0.32), radius: 18, y: 8)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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

    private func quickAction(_ title: String, symbol: String, action: String) -> some View {
        Button { onAction(action) } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(AetherTheme.primaryText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
    }
}
