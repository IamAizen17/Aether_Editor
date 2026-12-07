import SwiftUI

struct ShapeSettingsPanel: View {
    let initialShape: TimelineShape
    let onPreviewChange: (TimelineShape) -> Void
    let onCancel: () -> Void
    let onClose: (() -> Void)?
    let onApply: (TimelineShape) -> Void
    let currentFrame: Int
    let frameRate: Int
    let onSeekFrame: (Int) -> Void

    @State private var shape: TimelineShape
    @State private var strokeEnabled: Bool
    @State private var strokeColor: String
    @State private var trimEnabled: Bool
    @State private var trimStart: Double
    @State private var trimEnd: Double
    @State private var trimOffset: Double
    @State private var showingTrimGraph = false
    @State private var trimKeyframes: [TimelineKeyframe]
    @State private var selectedTab = "geometry"
    @Environment(\.dismiss) private var dismiss

    init(
        shape: TimelineShape,
        currentFrame: Int = 0,
        frameRate: Int = 30,
        onSeekFrame: @escaping (Int) -> Void = { _ in },
        onPreviewChange: @escaping (TimelineShape) -> Void = { _ in },
        onCancel: @escaping () -> Void = {},
        onClose: (() -> Void)? = nil,
        onApply: @escaping (TimelineShape) -> Void
    ) {
        self.initialShape = shape
        self.currentFrame = max(currentFrame, 0)
        self.frameRate = TimelineTimebase.normalizedFrameRate(frameRate)
        self.onSeekFrame = onSeekFrame
        self.onPreviewChange = onPreviewChange
        self.onCancel = onCancel
        self.onClose = onClose
        self.onApply = onApply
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

    private var tabs: [AetherPropertyPanelTab] {
        [
            AetherPropertyPanelTab(id: "geometry", title: "Size", symbol: "aspectratio"),
            AetherPropertyPanelTab(id: "fill", title: "Fill", symbol: "paintpalette"),
            AetherPropertyPanelTab(id: "stroke", title: "Stroke", symbol: "pencil.tip.crop.circle"),
            AetherPropertyPanelTab(id: "trim", title: "Trim", symbol: "scissors")
        ]
    }

    private var actions: [AetherPropertyPanelAction] {
        [
            AetherPropertyPanelAction(id: "stroke", title: strokeEnabled ? "Stroke On" : "Stroke Off",
                symbol: "pencil.tip.crop.circle", isActive: strokeEnabled, action: { strokeEnabled.toggle() }),
            AetherPropertyPanelAction(id: "trim", title: trimEnabled ? "Trim On" : "Trim Off",
                symbol: "scissors", isActive: trimEnabled, action: { trimEnabled.toggle() }),
            AetherPropertyPanelAction(id: "reset", title: "Reset", symbol: "arrow.counterclockwise",
                action: { shape = initialShape })
        ]
    }

    private var readouts: [AetherPropertyPanelReadout] {
        [
            AetherPropertyPanelReadout(id: "width", title: "Width", value: "\(shape.width.formatted()) px"),
            AetherPropertyPanelReadout(id: "height", title: "Height", value: "\(shape.height.formatted()) px")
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
                Text("Edit Shape")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AetherTheme.primaryText)
                Spacer()
                Button("Apply") {
                    let result = makeEditedShape()
                    onPreviewChange(result)
                    onApply(result)
                    dismiss()
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AetherTheme.accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Rectangle().fill(AetherTheme.separator).frame(height: 1)

            AetherPropertyPanel(
                title: shape.kind.title,
                readouts: readouts,
                tabs: tabs,
                selectedTab: $selectedTab,
                actions: actions
            ) {
                panelContent
            }
        }
        .background(AetherTheme.background.ignoresSafeArea())
        .onChange(of: shape) { _ in emitPreview() }
        .onChange(of: strokeEnabled) { _ in emitPreview() }
        .onChange(of: strokeColor) { _ in emitPreview() }
        .onChange(of: trimEnabled) { _ in emitPreview() }
        .onChange(of: trimStart) { _ in emitPreview() }
        .onChange(of: trimEnd) { _ in emitPreview() }
        .onChange(of: trimOffset) { _ in emitPreview() }
        .onChange(of: trimKeyframes) { _ in emitPreview() }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingTrimGraph) {
            TimelineGraphEditorPanel(
                keyframes: trimKeyframes,
                currentFrame: currentFrame,
                frameRate: frameRate,
                initialProperty: "trimStart",
                onSeekFrame: onSeekFrame,
                onPreviewChange: { updated in trimKeyframes = updated },
                onApply: { updated in trimKeyframes = updated }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    @ViewBuilder
    private var panelContent: some View {
        switch selectedTab {
        case "geometry":
            ScrollView {
                VStack(spacing: 14) {
                    AetherRulerSlider(title: "Width", value: $shape.width, range: 20...2_000, step: 1, suffix: " px")
                    AetherRulerSlider(title: "Height", value: $shape.height, range: 20...2_000, step: 1, suffix: " px")
                    if shape.kind == .roundedRectangle {
                        AetherRulerSlider(title: "Corner Radius", value: $shape.cornerRadius, range: 0...500, step: 1, suffix: " px")
                    }
                }
            }
        case "fill":
            AetherColorPicker(title: "Fill", hex: $shape.fillHex)
        case "stroke":
            if strokeEnabled {
                ScrollView {
                    VStack(spacing: 14) {
                        AetherColorPicker(title: "Stroke Colour", hex: $strokeColor)
                        AetherRulerSlider(title: "Stroke Width", value: $shape.strokeWidth, range: 0...80, step: 0.5, suffix: " px")
                    }
                }
            } else {
                emptyState("Stroke is disabled")
            }
        default:
            if trimEnabled {
                ScrollView {
                    VStack(spacing: 12) {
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
            } else {
                emptyState("Trim Paths is disabled")
            }
        }
    }

    private func closePanel() {
        if let onClose { onClose() } else { dismiss() }
    }

    private func makeEditedShape() -> TimelineShape {
        var updated = shape
        updated.strokeHex = strokeEnabled ? strokeColor : nil
        if !strokeEnabled { updated.strokeWidth = 0 }
        var operators = updated.operators ?? []
        if trimEnabled {
            var trim = operators.first(where: { $0.kind == .trimPaths }) ?? TimelineShapeOperator(kind: .trimPaths)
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
        updated.operators = operators.isEmpty ? nil : operators
        return updated
    }

    private func emitPreview() {
        onPreviewChange(makeEditedShape())
    }

    private func emptyState(_ message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "circle.slash")
                .font(.system(size: 22))
                .foregroundStyle(AetherTheme.secondaryText)
            Text(message)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(AetherTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
