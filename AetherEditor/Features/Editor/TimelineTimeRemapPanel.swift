import SwiftUI

struct TimelineTimeRemapPanel: View {
    @Environment(\.dismiss) private var dismiss
    private let durationFrames: Int
    private let currentOutputFrame: Int
    private let currentSourceFrame: Int
    private let sourceDurationFrames: Int
    private let initialKeyframes: [TimelineKeyframe]?
    private let onApply: ([TimelineKeyframe]?, TimelineTimeRemapInterpolation) -> Void

    @State private var isEnabled: Bool
    @State private var keyframes: [TimelineKeyframe]
    @State private var interpolation: TimelineTimeRemapInterpolation
    @State private var showingGraphEditor = false

    init(
        durationFrames: Int,
        currentOutputFrame: Int,
        currentSourceFrame: Int,
        sourceDurationFrames: Int,
        keyframes: [TimelineKeyframe]?,
        interpolation: TimelineTimeRemapInterpolation?,
        onApply: @escaping ([TimelineKeyframe]?, TimelineTimeRemapInterpolation) -> Void
    ) {
        self.durationFrames = max(durationFrames, 1)
        self.currentOutputFrame = max(currentOutputFrame, 0)
        self.currentSourceFrame = max(currentSourceFrame, 0)
        self.sourceDurationFrames = max(sourceDurationFrames, 1)
        self.initialKeyframes = keyframes
        self.onApply = onApply
        _isEnabled = State(initialValue: keyframes?.isEmpty == false)
        _keyframes = State(initialValue: keyframes ?? [])
        _interpolation = State(initialValue: interpolation ?? .nearest)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Enable Time Remapping", isOn: $isEnabled)
                        .tint(AetherTheme.accent)
                    if isEnabled {
                        Picker("Frame Interpolation", selection: $interpolation) {
                            Text("Nearest Frame").tag(TimelineTimeRemapInterpolation.nearest)
                            Text("Frame Blend").tag(TimelineTimeRemapInterpolation.frameBlend)
                        }
                        .pickerStyle(.segmented)
                    }
                } footer: {
                    Text("Time remapping maps each output frame to a source-media frame. Frame Blend mixes adjacent decoded frames; optical-flow interpolation is not included.")
                }

                if isEnabled {
                    Section("Animation Curve") {
                        HStack {
                            Label("\(keyframes.count) keyframes", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                            Spacer()
                            Button("Edit Graph") { showingGraphEditor = true }
                                .fontWeight(.semibold)
                                .disabled(keyframes.isEmpty)
                        }
                        Button {
                            addKeyframeAtPlayhead()
                        } label: {
                            Label("Add Keyframe at Playhead", systemImage: "plus.diamond")
                        }
                    }

                    Section("Mapping") {
                        LabeledContent("Output frame", value: String(currentOutputFrame))
                        LabeledContent("Source frame", value: String(currentSourceFrame))
                        LabeledContent("Source duration", value: "\(sourceDurationFrames) frames")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AetherTheme.background)
            .navigationTitle("Time Remapping")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onApply(isEnabled ? keyframes : nil, interpolation)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showingGraphEditor) {
                TimelineGraphEditorPanel(keyframes: keyframes) { updated in
                    keyframes = updated
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: isEnabled) { enabled in
            guard enabled, keyframes.isEmpty else { return }
            let lastOutput = max(durationFrames - 1, 1)
            let lastSource = max(sourceDurationFrames - 1, currentSourceFrame)
            keyframes = [
                TimelineKeyframe(frame: 0, property: "timeRemap", values: [Double(min(currentSourceFrame, lastSource)]) ),
                TimelineKeyframe(frame: lastOutput, property: "timeRemap", values: [Double(lastSource)])
            ]
        }
    }

    private func addKeyframeAtPlayhead() {
        keyframes = TimelineGraphEngine.addKeyframe(
            keyframes,
            property: "timeRemap",
            frame: currentOutputFrame,
            values: [Double(currentSourceFrame)]
        )
    }
}
