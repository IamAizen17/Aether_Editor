import SwiftUI

struct LayerTransformPanel: View {
    let initialTransform: TimelineTransform
    let compositionSize: CGSize
    let onApply: (TimelineTransform) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var transform: TimelineTransform

    init(transform: TimelineTransform, compositionSize: CGSize, onApply: @escaping (TimelineTransform) -> Void) {
        self.initialTransform = transform
        self.compositionSize = compositionSize
        self.onApply = onApply
        _transform = State(initialValue: transform)
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    group("POSITION") {
                        AetherRulerSlider(title: "X Position", value: $transform.positionX, range: -Double(compositionSize.width)...Double(compositionSize.width), step: 1, suffix: " px")
                        AetherRulerSlider(title: "Y Position", value: $transform.positionY, range: -Double(compositionSize.height)...Double(compositionSize.height), step: 1, suffix: " px")
                    }
                    group("SCALE") {
                        AetherRulerSlider(title: "Horizontal Scale", value: $transform.scaleX, range: 0...400, step: 1, suffix: "%")
                        AetherRulerSlider(title: "Vertical Scale", value: $transform.scaleY, range: 0...400, step: 1, suffix: "%")
                    }
                    group("ROTATION AND OPACITY") {
                        AetherRulerSlider(title: "Rotation", value: $transform.rotation, range: -360...360, step: 1, suffix: "°")
                        AetherRulerSlider(title: "Opacity", value: $transform.opacity, range: 0...100, step: 1, suffix: "%")
                    }
                    group("ANCHOR POINT") {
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
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        onApply(transform)
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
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
