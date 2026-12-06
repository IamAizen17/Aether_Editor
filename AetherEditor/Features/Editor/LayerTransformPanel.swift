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
    @State private var transform: TimelineTransform
    @State private var lockAxis = false
    @State private var dragStartLocation: CGPoint?
    @State private var dragStartPosition = CGPoint.zero
    @Environment(\.dismiss) private var dismiss

    init(
        transform: TimelineTransform,
        keyframes: [TimelineKeyframe],
        currentFrame: Int,
        compositionSize: CGSize,
        onPreviewChange: @escaping (TimelineTransform) -> Void,
        onCancel: @escaping () -> Void,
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
                        HStack {
                            keyframeTrackButton("Position", property: "position", values: [transform.positionX, transform.positionY])
                            Spacer()
                            positionReadout
                        }
                        positionTrackpad
                        HStack {
                            AetherRulerSlider(title: "X Position", value: $transform.positionX, range: -positionRangeX...positionRangeX, step: 1, suffix: " px")
                            AetherRulerSlider(title: "Y Position", value: $transform.positionY, range: -positionRangeY...positionRangeY, step: 1, suffix: " px")
                        }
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
                    .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled()
        .onChange(of: transform) { value in
            onPreviewChange(value)
        }
    }

    private var positionRangeX: Double {
        max(Double(compositionSize.width), 1)
    }

    private var positionRangeY: Double {
        max(Double(compositionSize.height), 1)
    }

    private var positionReadout: some View {
        HStack(spacing: 7) {
            valuePill("X", value: transform.positionX)
            valuePill("Y", value: transform.positionY)
        }
    }

    private func valuePill(_ axis: String, value: Double) -> some View {
        HStack(spacing: 4) {
            Text(axis)
                .foregroundStyle(AetherTheme.secondaryText)
            Text(value.formatted(.number.precision(.fractionLength(0))))
                .foregroundStyle(AetherTheme.primaryText)
                .monospacedDigit()
        }
        .font(.system(size: 10, weight: .semibold, design: .rounded))
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(AetherTheme.raised, in: Capsule())
    }

    private var positionTrackpad: some View {
        VStack(spacing: 9) {
            GeometryReader { proxy in
                let size = proxy.size
                let point = trackpadPoint(in: size)

                ZStack {
                    RoundedRectangle(cornerRadius: 13)
                        .fill(AetherTheme.background.opacity(0.72))

                    Canvas { context, canvasSize in
                        var grid = Path()
                        for step in 0...4 {
                            let x = canvasSize.width * CGFloat(step) / 4
                            let y = canvasSize.height * CGFloat(step) / 4
                            grid.move(to: CGPoint(x: x, y: 0))
                            grid.addLine(to: CGPoint(x: x, y: canvasSize.height))
                            grid.move(to: CGPoint(x: 0, y: y))
                            grid.addLine(to: CGPoint(x: canvasSize.width, y: y))
                        }
                        context.stroke(grid, with: .color(AetherTheme.secondaryText.opacity(0.16)), lineWidth: 1)

                        var axes = Path()
                        axes.move(to: CGPoint(x: canvasSize.width / 2, y: 0))
                        axes.addLine(to: CGPoint(x: canvasSize.width / 2, y: canvasSize.height))
                        axes.move(to: CGPoint(x: 0, y: canvasSize.height / 2))
                        axes.addLine(to: CGPoint(x: canvasSize.width, y: canvasSize.height / 2))
                        context.stroke(axes, with: .color(AetherTheme.accent.opacity(0.4)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }

                    Circle()
                        .fill(AetherTheme.accent.opacity(0.12))
                        .frame(width: 38, height: 38)
                        .overlay(Circle().stroke(AetherTheme.accent.opacity(0.4), lineWidth: 1))
                        .position(point)

                    Circle()
                        .fill(AetherTheme.accent)
                        .frame(width: 12, height: 12)
                        .overlay(Circle().stroke(AetherTheme.text, lineWidth: 2))
                        .shadow(color: AetherTheme.accent.opacity(0.45), radius: 7)
                        .position(point)

                    VStack {
                        HStack {
                            Text("−X")
                            Spacer()
                            Text("+X")
                        }
                        Spacer()
                        HStack {
                            Text("−Y")
                            Spacer()
                            Text("+Y")
                        }
                    }
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(AetherTheme.secondaryText.opacity(0.8))
                    .padding(9)
                    .allowsHitTesting(false)
                }
                .clipShape(RoundedRectangle(cornerRadius: 13))
                .contentShape(RoundedRectangle(cornerRadius: 13))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            updateTrackpadPosition(value.location, startLocation: value.startLocation, size: size)
                        }
                        .onEnded { _ in
                            dragStartLocation = nil
                        }
                )
            }
            .frame(height: 174)

            HStack {
                Text("DRAG TO MOVE")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(AetherTheme.secondaryText)

                Spacer()

                Button {
                    lockAxis.toggle()
                } label: {
                    Label(lockAxis ? "Axis Locked" : "Free Move", systemImage: lockAxis ? "lock.fill" : "lock.open")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(lockAxis ? AetherTheme.accent : AetherTheme.secondaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(AetherTheme.raised, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func trackpadPoint(in size: CGSize) -> CGPoint {
        let x = CGFloat((transform.positionX / positionRangeX + 1) * 0.5) * size.width
        let y = CGFloat((transform.positionY / positionRangeY + 1) * 0.5) * size.height
        return CGPoint(x: min(max(x, 0), size.width), y: min(max(y, 0), size.height))
    }

    private func updateTrackpadPosition(_ location: CGPoint, startLocation: CGPoint, size: CGSize) {
        if dragStartLocation == nil {
            dragStartLocation = startLocation
            dragStartPosition = CGPoint(x: transform.positionX, y: transform.positionY)
        }

        guard let origin = dragStartLocation else { return }
        let width = max(size.width, 1)
        let height = max(size.height, 1)
        var deltaX = Double((location.x - origin.x) / width) * positionRangeX * 2
        var deltaY = Double((location.y - origin.y) / height) * positionRangeY * 2

        if lockAxis {
            if abs(deltaX) >= abs(deltaY) {
                deltaY = 0
            } else {
                deltaX = 0
            }
        }

        transform.positionX = min(max(Double(dragStartPosition.x) + deltaX, -positionRangeX), positionRangeX)
        transform.positionY = min(max(Double(dragStartPosition.y) + deltaY, -positionRangeY), positionRangeY)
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
