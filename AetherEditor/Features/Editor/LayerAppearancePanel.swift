import SwiftUI

struct LayerAppearancePanel: View {
    let onApply: (TimelineLayerBorder?, TimelineLayerShadow?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var borderEnabled: Bool
    @State private var border: TimelineLayerBorder
    @State private var shadowEnabled: Bool
    @State private var shadow: TimelineLayerShadow

    init(border: TimelineLayerBorder?, shadow: TimelineLayerShadow?, onApply: @escaping (TimelineLayerBorder?, TimelineLayerShadow?) -> Void) {
        self.onApply = onApply
        _borderEnabled = State(initialValue: (border?.width ?? 0) > 0)
        _border = State(initialValue: border ?? TimelineLayerBorder())
        _shadowEnabled = State(initialValue: shadow?.isEnabled ?? false)
        _shadow = State(initialValue: shadow ?? TimelineLayerShadow())
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Border", isOn: $borderEnabled).tint(AetherTheme.accent)
                        if borderEnabled {
                            AetherColorPicker(title: "Border Colour", hex: $border.colorHex)
                            AetherRulerSlider(title: "Border Width", value: $border.width, range: 0...80, step: 0.5, suffix: " px")
                            AetherRulerSlider(title: "Corner Radius", value: $border.cornerRadius, range: 0...300, step: 1, suffix: " px")
                        }
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .padding(14)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 13))

                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Drop Shadow", isOn: $shadowEnabled).tint(AetherTheme.accent)
                        if shadowEnabled {
                            AetherColorPicker(title: "Shadow Colour", hex: $shadow.colorHex)
                            AetherRulerSlider(title: "Opacity", value: $shadow.opacity, range: 0...1, step: 0.01)
                            AetherRulerSlider(title: "Blur", value: $shadow.blurRadius, range: 0...100, step: 1, suffix: " px")
                            AetherRulerSlider(title: "Offset X", value: $shadow.offsetX, range: -200...200, step: 1, suffix: " px")
                            AetherRulerSlider(title: "Offset Y", value: $shadow.offsetY, range: -200...200, step: 1, suffix: " px")
                        }
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .padding(14)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 13))
                }
                .padding(16)
            }
            .background(AetherTheme.background)
            .navigationTitle("Border & Shadow")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        border.width = borderEnabled ? border.width : 0
                        shadow.isEnabled = shadowEnabled
                        onApply(borderEnabled ? border : nil, shadowEnabled ? shadow : nil)
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
