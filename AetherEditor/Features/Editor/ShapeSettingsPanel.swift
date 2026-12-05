import SwiftUI

struct ShapeSettingsPanel: View {
    let initialShape: TimelineShape
    let onApply: (TimelineShape) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var shape: TimelineShape
    @State private var strokeEnabled: Bool
    @State private var strokeColor: String

    init(shape: TimelineShape, onApply: @escaping (TimelineShape) -> Void) {
        self.initialShape = shape
        self.onApply = onApply
        _shape = State(initialValue: shape)
        _strokeEnabled = State(initialValue: shape.strokeHex != nil && shape.strokeWidth > 0)
        _strokeColor = State(initialValue: shape.strokeHex ?? "#FFFFFF")
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Image(systemName: shape.kind.symbol)
                            .font(.system(size: 28, weight: .medium))
                            .foregroundStyle(AetherTheme.accent)
                            .frame(width: 58, height: 58)
                            .background(AetherTheme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(shape.kind.title)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(AetherTheme.primaryText)
                            Text("VECTOR SHAPE")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(AetherTheme.secondaryText)
                        }
                        Spacer()
                    }
                    .padding(13)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 13))

                    AetherRulerSlider(title: "Width", value: $shape.width, range: 20...2_000, step: 1, suffix: " px")
                    AetherRulerSlider(title: "Height", value: $shape.height, range: 20...2_000, step: 1, suffix: " px")
                    AetherColorPicker(title: "Fill", hex: $shape.fillHex)

                    Toggle("Enable Stroke", isOn: $strokeEnabled)
                        .tint(AetherTheme.accent)
                        .font(.system(size: 12, weight: .semibold))
                    if strokeEnabled {
                        AetherColorPicker(title: "Stroke Colour", hex: $strokeColor)
                        AetherRulerSlider(title: "Stroke Width", value: $shape.strokeWidth, range: 0...80, step: 0.5, suffix: " px")
                    }
                    if shape.kind == .roundedRectangle {
                        AetherRulerSlider(title: "Corner Radius", value: $shape.cornerRadius, range: 0...500, step: 1, suffix: " px")
                    }
                }
                .padding(16)
            }
            .background(AetherTheme.background)
            .navigationTitle("Edit Shape")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        shape.strokeHex = strokeEnabled ? strokeColor : nil
                        if !strokeEnabled { shape.strokeWidth = 0 }
                        onApply(shape)
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
