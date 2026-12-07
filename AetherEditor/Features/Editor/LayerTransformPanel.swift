import SwiftUI

struct LayerTransformPanel: View {
    let initialTransform: TimelineTransform
    let compositionSize: CGSize
    let currentFrame: Int
    let frameRate: Int
    let onSeekFrame: (Int) -> Void
    let onPreviewChange: (TimelineTransform) -> Void
    let onCancel: () -> Void
    let onClose: (() -> Void)?
    let onApply: (TimelineTransform, [TimelineKeyframe]) -> Void

    @AppStorage("aether.animation.autoKeyframe") private var autoKeyframeEnabled = false
    @State private var keyframes: [TimelineKeyframe]
    @State private var transform: TimelineTransform
    @State private var selectedTab = "move"
    @State private var scaleLinked = true
    @State private var skewLinked = false
    @State private var anchorLinked = false
    @State private var showingGraphEditor = false
    @State private var showingMoreOptions = false
    @Environment(\.dismiss) private var dismiss

    init(
        transform: TimelineTransform,
        keyframes: [TimelineKeyframe],
        currentFrame: Int,
        frameRate: Int = 30,
        onSeekFrame: @escaping (Int) -> Void = { _ in },
        compositionSize: CGSize,
        onPreviewChange: @escaping (TimelineTransform) -> Void = { _ in },
        onCancel: @escaping () -> Void = {},
        onClose: (() -> Void)? = nil,
        onApply: @escaping (TimelineTransform, [TimelineKeyframe]) -> Void
    ) {
        self.initialTransform = transform
        self.compositionSize = compositionSize
        self.currentFrame = max(currentFrame, 0)
        self.frameRate = min(max(frameRate, 1), 240)
        self.onSeekFrame = onSeekFrame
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
        case "skew": return "skew"
        case "anchor": return "anchor"
        default: return nil
        }
    }

    private var activeValues: [Double] {
        switch selectedTab {
        case "move": return [transform.positionX, transform.positionY]
        case "rotate": return [transform.rotation]
        case "scale": return [transform.scaleX, transform.scaleY]
        case "skew": return [transform.skewX, transform.skewY]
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
        case "skew":
            return [readout("Skew X", transform.skewX, "°"), readout("Skew Y", transform.skewY, "°")]
        case "anchor":
            return [readout("Anchor X", transform.anchorX, ""), readout("Anchor Y", transform.anchorY, "")]
        default:
            return [AetherPropertyPanelReadout(id: "skew", title: "Skew", value: "Not available")]
        }
    }

    private var actions: [AetherPropertyPanelAction] {
        let keyedAtCurrentFrame = activeProperty.map { property in
            keyframes.contains { $0.property == property && $0.frame == currentFrame }
        } ?? false
        return [
            AetherPropertyPanelAction(
                id: "keyframe",
                title: keyedAtCurrentFrame ? "Keyed" : "Keyframe",
                symbol: keyedAtCurrentFrame ? "diamond.fill" : "diamond",
                isActive: keyedAtCurrentFrame,
                isEnabled: activeProperty != nil,
                action: toggleCurrentAnimation
            ),
            AetherPropertyPanelAction(
                id: "graph",
                title: "Graph",
                symbol: "chart.xyaxis.line",
                isEnabled: activeProperty != nil,
                action: openGraphEditor
            ),
            AetherPropertyPanelAction(
                id: "more",
                title: "More",
                symbol: "ellipsis",
                action: { showingMoreOptions = true }
            )
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    onCancel()
                    closePanel()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AetherTheme.secondaryText)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Back")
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
        .sheet(isPresented: $showingGraphEditor) {
            TimelineGraphEditorPanel(
                keyframes: keyframes,
                currentFrame: currentFrame,
                frameRate: frameRate,
                initialProperty: activeProperty,
                onSeekFrame: onSeekFrame,
                onPreviewChange: { updated in
                    keyframes = updated
                    refreshTransformFromKeyframes()
                },
                onClose: { showingGraphEditor = false },
                onApply: { updated in
                    keyframes = updated
                    refreshTransformFromKeyframes()
                }
            )
        }
        .confirmationDialog("More Transform Options", isPresented: $showingMoreOptions, titleVisibility: .visible) {
            Button("Anchor Point") { selectedTab = "anchor" }
            Button("Reset Current Property", role: .destructive) { resetCurrentProperty() }
            Button("Reset All Transform", role: .destructive) { transform = .identity }
            Button("Cancel", role: .cancel) {}
        }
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
        case "skew":
            AetherPairedRulerSlider(
                title: "Skew",
                firstTitle: "Horizontal",
                secondTitle: "Vertical",
                firstValue: $transform.skewX,
                secondValue: $transform.skewY,
                range: -80...80,
                step: 0.1,
                suffix: "°",
                isLinked: $skewLinked,
                onEditingChanged: { editing in
                    if !editing { commitKeyframe(property: "skew", values: [transform.skewX, transform.skewY]) }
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
            EmptyView()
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
        if let existing = keyframes.first(where: { $0.property == property && $0.frame == currentFrame }) {
            keyframes.removeAll { $0.id == existing.id }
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

    private func initialValues(for property: String) -> [Double] {
        switch property {
        case "position": return [initialTransform.positionX, initialTransform.positionY]
        case "rotation": return [initialTransform.rotation]
        case "scale": return [initialTransform.scaleX, initialTransform.scaleY]
        case "anchor": return [initialTransform.anchorX, initialTransform.anchorY]
        case "skew": return [initialTransform.skewX, initialTransform.skewY]
        default: return activeValues
        }
    }

    private func openGraphEditor() {
        guard let property = activeProperty else { return }
        if !keyframes.contains(where: { $0.property == property }) {
            let baseline = initialValues(for: property)
            if currentFrame > 0 {
                keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: property, frame: 0, values: baseline, interpolation: .easeInOut)
                keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: property, frame: currentFrame, values: activeValues, interpolation: .easeInOut)
            } else {
                keyframes = TimelineGraphEngine.addKeyframe(keyframes, property: property, frame: currentFrame, values: activeValues, interpolation: .easeInOut)
            }
        }
        showingGraphEditor = true
    }

    private func refreshTransformFromKeyframes() {
        let position = TimelineGraphEngine.evaluate(keyframes: keyframes, property: "position", at: currentFrame, fallback: [transform.positionX, transform.positionY])
        let rotation = TimelineGraphEngine.evaluate(keyframes: keyframes, property: "rotation", at: currentFrame, fallback: [transform.rotation])
        let scale = TimelineGraphEngine.evaluate(keyframes: keyframes, property: "scale", at: currentFrame, fallback: [transform.scaleX, transform.scaleY])
        let anchor = TimelineGraphEngine.evaluate(keyframes: keyframes, property: "anchor", at: currentFrame, fallback: [transform.anchorX, transform.anchorY])
        let skew = TimelineGraphEngine.evaluate(keyframes: keyframes, property: "skew", at: currentFrame, fallback: [transform.skewX, transform.skewY])
        let opacity = TimelineGraphEngine.evaluate(keyframes: keyframes, property: "opacity", at: currentFrame, fallback: [transform.opacity])
        if position.count > 1 { transform.positionX = position[0]; transform.positionY = position[1] }
        if let value = rotation.first { transform.rotation = value }
        if scale.count > 1 { transform.scaleX = scale[0]; transform.scaleY = scale[1] }
        if anchor.count > 1 { transform.anchorX = anchor[0]; transform.anchorY = anchor[1] }
        if skew.count > 1 { transform.skewX = skew[0]; transform.skewY = skew[1] }
        if let value = opacity.first { transform.opacity = value }
    }

    private func resetCurrentProperty() {
        guard let property = activeProperty else { return }
        let values = initialValues(for: property)
        switch property {
        case "position": transform.positionX = values[0]; transform.positionY = values[1]
        case "rotation": transform.rotation = values[0]
        case "scale": transform.scaleX = values[0]; transform.scaleY = values[1]
        case "anchor": transform.anchorX = values[0]; transform.anchorY = values[1]
        case "skew": transform.skewX = values[0]; transform.skewY = values[1]
        default: break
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
