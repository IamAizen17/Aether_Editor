import SwiftUI

struct LayerSettingsPanel: View {
    let asset: MediaAsset
    @Binding var transform: TimelineTransform
    @Binding var shape: TimelineShape?
    @Binding var textContent: String
    @Binding var textStyle: TimelineTextStyle
    let currentFrame: Int
    let frameRate: Int
    let onAddKeyframe: (TimelineInterpolation) -> Void
    let onCommitChanges: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var interpolation: TimelineInterpolation = .easeInOut

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(Color.white.opacity(0.2)).frame(width: 38, height: 4).padding(.top, 10).padding(.bottom, 14)
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Layer Settings").font(.system(size: 18, weight: .bold))
                    Text(asset.originalName).font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText).lineLimit(1)
                }
                Spacer()
                Button("Done") { onCommitChanges(); dismiss() }.font(.system(size: 12, weight: .semibold)).foregroundStyle(AetherTheme.accent)
            }
            .padding(.horizontal, 18)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Image(systemName: icon(for: asset.kind)).font(.system(size: 20)).foregroundStyle(AetherTheme.accent)
                            .frame(width: 48, height: 48).background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(asset.kind.rawValue.capitalized).font(.system(size: 13, weight: .semibold))
                            Text(asset.originalName).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText).lineLimit(1)
                        }
                        Spacer()
                    }

                    sectionTitle("TRANSFORM")
                    VStack(spacing: 13) {
                        TransformValueControl(title: "Position X", value: $transform.positionX, range: -2000...2000, step: 1, suffix: "px", onCommit: onCommitChanges)
                        TransformValueControl(title: "Position Y", value: $transform.positionY, range: -2000...2000, step: 1, suffix: "px", onCommit: onCommitChanges)
                        TransformValueControl(title: "Scale X", value: $transform.scaleX, range: 0...400, step: 1, suffix: "%", onCommit: onCommitChanges)
                        TransformValueControl(title: "Scale Y", value: $transform.scaleY, range: 0...400, step: 1, suffix: "%", onCommit: onCommitChanges)
                        TransformValueControl(title: "Rotation", value: $transform.rotation, range: -360...360, step: 0.1, suffix: "°", onCommit: onCommitChanges)
                        TransformValueControl(title: "Opacity", value: $transform.opacity, range: 0...100, step: 1, suffix: "%", onCommit: onCommitChanges)
                        Button {
                            transform = .identity
                            onCommitChanges()
                        } label: {
                            Label("Reset Transform", systemImage: "arrow.counterclockwise")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AetherTheme.accent)
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .padding(13)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 14))

                    sectionTitle("ANIMATION")
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Frame \(currentFrame)").font(.system(size: 11, weight: .semibold, design: .monospaced))
                                Text(TimelineTimebase.timecode(for: currentFrame, frameRate: frameRate))
                                    .font(.system(size: 9, design: .monospaced)).foregroundStyle(AetherTheme.secondaryText)
                            }
                            Spacer()
                            Menu {
                                ForEach(TimelineInterpolation.allCases, id: \.self) { option in
                                    Button(option.rawValue.capitalized) { interpolation = option }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(interpolation.rawValue.capitalized)
                                    Image(systemName: "chevron.down")
                                }
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AetherTheme.accent)
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .background(AetherTheme.accent.opacity(0.1), in: Capsule())
                            }
                        }
                        Button { onAddKeyframe(interpolation) } label: {
                            Label("Add Transform Keyframe", systemImage: "diamond.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(AetherTheme.background)
                                .frame(maxWidth: .infinity).padding(.vertical, 11)
                                .background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .padding(13)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 14))

                    if shape != nil {
                        sectionTitle("SHAPE")
                        VStack(spacing: 12) {
                            TransformValueControl(title: "Width", value: shapeWidth, range: 1...3840, step: 1, suffix: "px", onCommit: onCommitChanges)
                            TransformValueControl(title: "Height", value: shapeHeight, range: 1...3840, step: 1, suffix: "px", onCommit: onCommitChanges)
                            Menu {
                                ForEach(["#57E99A", "#FFFFFF", "#FF5B5B", "#5C9DFF", "#FFD166", "#111111"], id: \.self) { color in
                                    Button {
                                        shape?.fillHex = color
                                        onCommitChanges()
                                    } label: {
                                        Label(color, systemImage: shape?.fillHex == color ? "checkmark.circle.fill" : "circle.fill")
                                    }
                                }
                            } label: {
                                HStack {
                                    Text("Fill Color").font(.system(size: 11, weight: .semibold))
                                    Spacer()
                                    Circle().fill(Color(hex: shape?.fillHex ?? "#57E99A")).frame(width: 20, height: 20)
                                    Text(shape?.fillHex ?? "#57E99A").font(.system(size: 10, design: .monospaced))
                                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                                }
                                .foregroundStyle(AetherTheme.primaryText)
                            }
                        }
                        .padding(13)
                        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                    }

                    if asset.kind == .text {
                        sectionTitle("TEXT")
                        TextField("Text content", text: $textContent, axis: .vertical)
                            .font(.system(size: 13))
                            .padding(12)
                            .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                            .onSubmit(onCommitChanges)
                        HStack {
                            Text("Font Size").font(.system(size: 11, weight: .semibold))
                            Spacer()
                            Text("\(Int(textStyle.fontSize)) pt").font(.system(size: 10, design: .monospaced)).foregroundStyle(AetherTheme.accent)
                        }
                        Stepper("", value: $textStyle.fontSize, in: 8...512, step: 2).labelsHidden()
                        HStack(spacing: 12) {
                            Toggle("Bold", isOn: $textStyle.isBold).font(.system(size: 10, weight: .medium)).tint(AetherTheme.accent)
                            Toggle("Italic", isOn: $textStyle.isItalic).font(.system(size: 10, weight: .medium)).tint(AetherTheme.accent)
                            Toggle("Shadow", isOn: $textStyle.shadowEnabled).font(.system(size: 10, weight: .medium)).tint(AetherTheme.accent)
                        }
                        Picker("Alignment", selection: $textStyle.alignment) {
                            Text("Left").tag(TimelineTextAlignment.left)
                            Text("Center").tag(TimelineTextAlignment.center)
                            Text("Right").tag(TimelineTextAlignment.right)
                        }
                        .pickerStyle(.segmented).tint(AetherTheme.accent)
                        AetherColorPicker(title: "Text Color", hex: $textStyle.colorHex)
                        HStack {
                            Text("Letter Spacing").font(.system(size: 10, weight: .medium))
                            Spacer()
                            Text(String(format: "%.1f", textStyle.letterSpacing)).font(.system(size: 10, design: .monospaced)).foregroundStyle(AetherTheme.accent)
                        }
                        Slider(value: $textStyle.letterSpacing, in: -5...20, step: 0.5).tint(AetherTheme.accent)
                    }
                }
                .padding(18)
            }
        }
        .background(AetherTheme.background)
        .preferredColorScheme(.dark)
        .onDisappear(perform: onCommitChanges)
    }

    private var shapeWidth: Binding<Double> {
        Binding(get: { shape?.width ?? 400 }, set: { shape?.width = $0 })
    }

    private var shapeHeight: Binding<Double> {
        Binding(get: { shape?.height ?? 400 }, set: { shape?.height = $0 })
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.system(size: 9, weight: .bold)).tracking(1.3).foregroundStyle(AetherTheme.accent)
    }

    private func icon(for kind: MediaKind) -> String {
        switch kind {
        case .video: return "video"
        case .image: return "photo"
        case .audio: return "waveform"
        case .unknown: return "doc"
        case .precomposition: return "square.stack.3d.up"
        case .shape: return "shapes"
        case .text: return "textformat"
        case .null: return "point.3.connected.trianglepath.dotted"
        case .adjustment: return "slider.horizontal.3"
        case .group: return "folder"
        case .camera: return "camera"
        case .null: return "scope"
        case .adjustment: return "slider.horizontal.3"
        case .group: return "square.stack.3d.up"
        case .camera: return "camera"
        }
    }
}

private struct TransformValueControl: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let suffix: String
    var onCommit: () -> Void = {}

    private var progress: CGFloat {
        CGFloat((value - range.lowerBound) / max(range.upperBound - range.lowerBound, 0.0001))
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(title).font(.system(size: 10, weight: .medium)).foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                Text("\(value, specifier: "%.1f")\(suffix)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(AetherTheme.primaryText)
            }
            GeometryReader { geometry in
                let width = max(geometry.size.width - 14, 1)
                ZStack(alignment: .leading) {
                    Capsule().fill(AetherTheme.elevated).frame(height: 5)
                    Capsule().fill(AetherTheme.accent).frame(width: max(width * progress, 5), height: 5)
                    Circle().fill(.white).frame(width: 14, height: 14)
                        .overlay(Circle().stroke(AetherTheme.accent, lineWidth: 2))
                        .offset(x: min(max(width * progress, 0), width))
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            let fraction = min(max(gesture.location.x / max(geometry.size.width, 1), 0), 1)
                            let raw = range.lowerBound + Double(fraction) * (range.upperBound - range.lowerBound)
                            value = min(max((raw / step).rounded() * step, range.lowerBound), range.upperBound)
                        }
                        .onEnded { _ in onCommit() }
                )
            }
            .frame(height: 18)
        }
    }
}
