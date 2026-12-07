import SwiftUI

struct LayerTransformPanel: View {
    let initialTransform: TimelineTransform
    let compositionSize: CGSize
    let currentFrame: Int
    let onPreviewChange: (TimelineTransform) -> Void
    let onCancel: () -> Void
    let onApply: (TimelineTransform, [TimelineKeyframe]) -> Void
    @AppStorage("aether.animation.autoKeyframe") private var autoKeyframeEnabled = false
    @State private var keyframes: [TimelineKeyframe]
    @Environment(\.dismiss) private var dismiss
    @State private var transform: TimelineTransform

    init(
        transform: TimelineTransform,
        keyframes: [TimelineKeyframe],
        currentFrame: Int,
        compositionSize: CGSize,
        onPreviewChange: @escaping (TimelineTransform) -> Void = { _ in },
        onCancel: @escaping () -> Void = {},
        onApply: @escaping (TimelineTransform, [TimelineKeyframe]) -> Void
    ) {
        self.initialTransform = transform
        self.compositionSize = compositionSize
        self.currentFrame = max(currentFrame, 0)
        self.onPreviewChange = onPreviewChange
        self.onCancel = onCancel
        self.onApply = onApply
        _transform = State(initialValue: transform)
        _keyframes = State(initialValue: keyframes)
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    Toggle("Auto Keyframe", isOn: $autoKeyframeEnabled)
                        .tint(AetherTheme.accent)
                        .font(.system(size: 12, weight: .semibold))
                    group("POSITION") {
                        keyframeTrackButton("Position", property: "position", values: [transform.positionX, transform.positionY])
                        AetherRulerSlider(title: "X Position", value: $transform.positionX, range: -Double(compositionSize.width)...Double(compositionSize.width), step: 1, suffix: " px")
                        AetherRulerSlider(title: "Y Position", value: $transform.positionY, range: -Double(compositionSize.height)...Double(compositionSize.height), step: 1, suffix: " px")
                    }
                    group("SCALE") {
                        keyframeTrackButton("Scale", property: "scale", values: [transform.scaleX, transform.scaleY])
                        AetherRulerSlider(title: "Horizontal Scale", value: $transform.scaleX, range: 0...400, step: 1, suffix: "%")
                        AetherRulerSlider(title: "Vertical Scale", value: $transform.scaleY, range: 0...400, step: 1, suffix: "%")
                    }
                    group("ROTATION AND OPACITY") {
                        keyframeTrackButton("Rotation", property: "rotation", values: [transform.rotation])
                        AetherRulerSlider(title: "Rotation", value: $transform.rotation, range: -360...360, step: 1, suffix: "°")
                        keyframeTrackButton("Opacity", property: "opacity", values: [transform.opacity])
                        AetherRulerSlider(title: "Opacity", value: $transform.opacity, range: 0...100, step: 1, suffix: "%")
                    }
                    group("ANCHOR POINT") {
                        keyframeTrackButton("Anchor Point", property: "anchor", values: [transform.anchorX, transform.anchorY])
                        AetherRulerSlider(title: "Anchor X", value: $transform.anchorX, range: 0...1, step: 0.01)
                        AetherRulerSlider(title: "Anchor Y", value: $transform.anchorY, range: 0...1, step: 0.01)
                    }
                    Button {
                        transform = .identity
                    } label: {
                        Label("Reset Transform", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AetherTheme.accent)
                            .frame(maxWidth: .infinity)
                            .padding(12)
                            .background(AetherTheme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 11))
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
            }
            .background(AetherTheme.background)
            .navigationTitle("Move & Transform")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onCancel()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        onApply(transform, keyframes)
                        dismiss()
                    }
                }
            }
        }
        .onChange(of: transform, perform: onPreviewChange)
        .preferredColorScheme(.dark)
    }

    private func keyframeTrackButton(_ title: String, property: String, values: [Double]) -> some View {
        let isAnimated = keyframes.contains { $0.property == property }
        return Button {
            if isAnimated {
                keyframes.removeAll { $0.property == property }
            } else {
                keyframes = TimelineGraphEngine.addKeyframe(
                    keyframes,
                    property: property,
                    frame: currentFrame,
                    values: values,
                    interpolation: .easeInOut
                )
            }
        } label: {
            Label(
                isAnimated ? "Disable \(title) Animation" : "Animate \(title)",
                systemImage: isAnimated ? "keyframe" : "plus.circle"
            )
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(isAnimated ? AetherTheme.accent : AetherTheme.secondaryText)
        }
        .buttonStyle(.plain)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundStyle(AetherTheme.secondaryText)
            content()
        }
        .padding(13)
        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 13))
    }
}
