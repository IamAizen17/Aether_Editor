import SwiftUI

struct ShapeSettingsPanel: View {
    let initialShape: TimelineShape
    let onApply: (TimelineShape) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var shape: TimelineShape
    @State private var strokeEnabled: Bool
    @State private var strokeColor: String
    let currentFrame: Int
    @State private var trimEnabled: Bool
    @State private var trimStart: Double
    @State private var trimEnd: Double
    @State private var trimOffset: Double
    @State private var showingTrimGraph = false
    @State private var trimKeyframes: [TimelineKeyframe]

    init(shape: TimelineShape, currentFrame: Int = 0, onApply: @escaping (TimelineShape) -> Void) {
        self.initialShape = shape
        self.onApply = onApply
        self.currentFrame = max(currentFrame, 0)
        let trim = shape.operators?.first(where: { $0.kind == .trimPaths })
        _shape = State(initialValue: shape)
        _strokeEnabled = State(initialValue: shape.strokeHex != nil && shape.strokeWidth > 0)
        _strokeColor = State(initialValue: shape.strokeHex ?? "#FFFFFF")
        _trimEnabled = State(initialValue: trim?.isEnabled ?? false)
        _trimStart = State(initialValue: trim?.startPercent ?? 0)
        _trimEnd = State(initialValue: trim?.endPercent ?? 100)
        _trimOffset = State(initialValue: trim?.offsetPercent ?? 0)
        _trimKeyframes = State(initialValue: trim?.keyframes ?? [])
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

                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Trim Paths", isOn: $trimEnabled)
                            .tint(AetherTheme.accent)
                            .font(.system(size: 12, weight: .semibold))
                        if trimEnabled {
                            AetherRulerSlider(title: "Start", value: $trimStart, range: 0...100, step: 0.1, suffix: "%")
                            AetherRulerSlider(title: "End", value: $trimEnd, range: 0...100, step: 0.1, suffix: "%")
                            AetherRulerSlider(title: "Offset", value: $trimOffset, range: -100...100, step: 0.1, suffix: "%")
                            HStack(spacing: 10) {
                                Button {
                                    if trimKeyframes.isEmpty, currentFrame > 0 {
                                        trimKeyframes = TimelineGraphEngine.addKeyframe(trimKeyframes, property: "trimStart", frame: 0, values: [trimStart])
                                        trimKeyframes = TimelineGraphEngine.addKeyframe(trimKeyframes, property: "trimEnd", frame: 0, values: [trimEnd])
                                        trimKeyframes = TimelineGraphEngine.addKeyframe(trimKeyframes, property: "trimOffset", frame: 0, values: [trimOffset])
                                    }
                                    trimKeyframes = TimelineGraphEngine.addKeyframe(trimKeyframes, property: "trimStart", frame: currentFrame, values: [trimStart])
                                    trimKeyframes = TimelineGraphEngine.addKeyframe(trimKeyframes, property: "trimEnd", frame: currentFrame, values: [trimEnd])
                                    trimKeyframes = TimelineGraphEngine.addKeyframe(trimKeyframes, property: "trimOffset", frame: currentFrame, values: [trimOffset])
                                    showingTrimGraph = true
                                } label: {
                                    Label("Add Operator Keyframe", systemImage: "plus.diamond")
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(AetherTheme.accent)
                                if !trimKeyframes.isEmpty {
                                    Button("Graph") { showingTrimGraph = true }
                                        .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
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
                        var operators = shape.operators ?? []
                        if trimEnabled {
                            var trim = operators.first(where: { $0.kind == .trimPaths })
                                ?? TimelineShapeOperator(kind: .trimPaths)
                            trim.isEnabled = true
                            trim.startPercent = min(max(trimStart, 0), 100)
                            trim.endPercent = min(max(trimEnd, 0), 100)
                            trim.offsetPercent = trimOffset.isFinite ? trimOffset : 0
                            trim.keyframes = trimKeyframes.isEmpty ? nil : trimKeyframes
                            if let index = operators.firstIndex(where: { $0.kind == .trimPaths }) {
                                operators[index] = trim
                            } else {
                                operators.append(trim)
                            }
                        } else {
                            operators.removeAll { $0.kind == .trimPaths }
                        }
                        shape.operators = operators.isEmpty ? nil : operators
                        onApply(shape)
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingTrimGraph) {
            TimelineGraphEditorPanel(keyframes: trimKeyframes, currentFrame: currentFrame) { updated in
                trimKeyframes = updated
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
}
