import SwiftUI

struct LayerTransformPanel: View {
    let initialTransform: TimelineTransform
    let compositionSize: CGSize
    let currentFrame: Int
    let onPreviewChange: (TimelineTransform) -> Void
    let onCancel: () -> Void
    let onClose: (() -> Void)?
    let onApply: (TimelineTransform, [TimelineKeyframe]) -> Void

    @AppStorage("aether.animation.autoKeyframe") private var autoKeyframeEnabled = false
    @State private var keyframes: [TimelineKeyframe]
    @State private var transform: TimelineTransform
    @State private var selectedTab = "move"
    @State private var scaleLinked = true
    @State private var anchorLinked = false
    @Environment(\.dismiss) private var dismiss

    init(
        transform: TimelineTransform,
        keyframes: [TimelineKeyframe],
        currentFrame: Int,
        compositionSize: CGSize,
        onPreviewChange: @escaping (TimelineTransform) -> Void = { _ in },
        onCancel: @escaping () -> Void = {},
        onClose: (() -> Void)? = nil,
        onApply: @escaping (TimelineTransform, [TimelineKeyframe]) -> Void
    ) {
        self.initialTransform = transform
        self.compositionSize = compositionSize
        self.currentFrame = max(currentFrame, 0)
        self.onPreviewChange = onPreviewChange
        self.onCancel = onCancel
        self.onClose = onClose
        self.onApply = onApply
        _transform = State(initialValue: transform)
        _keyframes = State(initialValue: keyframes)
    }

    private let tabs = [
        AetherPropertyPanelTab(id: "move", title: "Move", symbol: "move.3d"),
        AetherPropertyPanelTab(id: "rotate", title: "Rotate", symbol: "rotate.3d"),
        AetherPropertyPanelTab(id: "scale", title: "Scale", symbol: "arrow.up.left.and.arrow.down.right"),
        AetherPropertyPanelTab(id: "skew", title: "Skew", symbol: "skew")
    ]

    private var activeProperty: String? {
        switch selectedTab {
        case "move": return "position"
        case "rotate": return "rotation"
        case "scale": return "scale"
        case "anchor": return "anchor"
        default: return nil
        }
    }

    private var activeValues: [Double] {
        switch selectedTab {
        case "move": return [transform.positionX, transform.positionY]
        case "rotate": return [transform.rotation]
        case "scale": return [transform.scaleX, transform.scaleY]
        case "anchor": return [transform.anchorX, transform.anchorY]
        default: return []
        }
    }

    private var readouts: [AetherPropertyPanelReadout] {
        switch selectedTab {
        case "move":
            return [readout("X", transform.positionX, " px"), readout("Y", transform.positionY, " px")]
        case "rotate":
            return [readout("Rotation", transform.rotation, "°")]
        case "scale":
            return [readout("Scale X", transform.scaleX, "%"), readout("Scale Y", transform.scaleY, "%")]
        case "anchor":
            return [readout("Anchor X", transform.anchorX, ""), readout("Anchor Y", transform.anchorY, "")]
        default:
            return [AetherPropertyPanelReadout(id: "skew", title: "Skew", value: "Not available")]
        }
    }

    private var actions: [AetherPropertyPanelAction] {
        let animated = activeProperty.map { property in keyframes.contains { $0.property == property } } ?? false
        return [
            AetherPropertyPanelAction(
                id: "keyframe",
                title: animated ? "Keyed" : "Keyframe",
                symbol: animated ? "diamond.fill" : "diamond",
                isActive: animated,
                isEnabled: activeProperty != nil,
                action: toggleCurrentAnimation
            ),
            AetherPropertyPanelAction(
                id: "anchor",
                title: "Anchor",
                symbol: "scope",
                isActive: selectedTab == "anchor",
                action: { selectedTab = "anchor" }
            ),
            AetherPropertyPanelAction(
                id: "reset",
                title: "Reset",
                symbol: "arrow.counterclockwise",
                action: { transform = .identity }
            )
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") {
                    onCancel()
                    closePanel()
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                Text("Move & Transform")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AetherTheme.primaryText)
                Spacer()
                Button("Apply") {
                    onApply(transform, keyframes)
                    closePanel()
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AetherTheme.accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Rectangle().fill(AetherTheme.separator).frame(height: 1)

            AetherPropertyPanel(
                title: "Transform",
                readouts: readouts,
                tabs: tabs,
                selectedTab: $selectedTab,
                actions: actions
            ) {
                panelContent
            }
        }
        .background(AetherTheme.background.ignoresSafeArea())
        .onChange(of: transform, perform: onPreviewChange)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var panelContent: some View {
        switch selectedTab {
        case "move":
            AetherTrackpad(
                x: $transform.positionX,
                y: $transform.positionY,
                xRange: -Double(compositionSize.width)...Double(compositionSize.width),
                yRange: -Double(compositionSize.height)...Double(compositionSize.height),
                onEditingChanged: { editing in
                    if !editing { commitKeyframe(property: "position", values: [transform.positionX, transform.positionY]) }
                }
            )
        case "rotate":
            AetherRulerSlider(
                title: "Rotation",
                value: $transform.rotation,
                range: -360...360,
                step: 0.1,
                suffix: "°",
                onEditingChanged: { editing in
                    if !editing { commitKeyframe(property: "rotation", values: [transform.rotation]) }
                }
            )
        case "scale":
            AetherPairedRulerSlider(
                title: "Scale",
                firstTitle: "X Scale",
                secondTitle: "Y Scale",
                firstValue: $transform.scaleX,
                secondValue: $transform.scaleY,
                range: 0...400,
                step: 0.1,
                suffix: "%",
                isLinked: $scaleLinked,
                onEditingChanged: { editing in
                    if !editing { commitKeyframe(property: "scale", values: [transform.scaleX, transform.scaleY]) }
                }
            )
        case "anchor":
            AetherPairedRulerSlider(
                title: "Anchor Point",
                firstTitle: "Anchor X",
                secondTitle: "Anchor Y",
                firstValue: $transform.anchorX,
                secondValue: $transform.anchorY,
                range: 0...1,
                step: 0.001,
                isLinked: $anchorLinked,
                onEditingChanged: { editing in
                    if !editing { commitKeyframe(property: "anchor", values: [transform.anchorX, transform.anchorY]) }
                }
            )
        default:
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 24))
                    .foregroundStyle(AetherTheme.secondaryText)
                Text("Skew transform is not implemented")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AetherTheme.primaryText)
                Text("The current TimelineTransform model has no skew properties. This mode is shown as unavailable rather than storing a visual-only value.")
                    .font(.system(size: 9))
                    .foregroundStyle(AetherTheme.secondaryText)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func closePanel() {
        if let onClose { onClose() } else { dismiss() }
    }

    private func readout(_ title: String, _ value: Double, _ suffix: String) -> AetherPropertyPanelReadout {
        AetherPropertyPanelReadout(id: title, title: title, value: "\(value.formatted(.number.precision(.fractionLength(0...2))))\(suffix)")
    }

    private func toggleCurrentAnimation() {
        guard let property = activeProperty else { return }
        if keyframes.contains(where: { $0.property == property }) {
            keyframes.removeAll { $0.property == property }
        } else {
            keyframes = TimelineGraphEngine.addKeyframe(
                keyframes,
                property: property,
                frame: currentFrame,
                values: activeValues,
                interpolation: .easeInOut
            )
        }
    }

    private func commitKeyframe(property: String, values: [Double]) {
        guard autoKeyframeEnabled || keyframes.contains(where: { $0.property == property }) else { return }
        keyframes = TimelineGraphEngine.addKeyframe(
            keyframes,
            property: property,
            frame: currentFrame,
            values: values,
            interpolation: .easeInOut
        )
    }
}
