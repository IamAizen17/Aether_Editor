import SwiftUI

private enum ProjectSettingsTab: String, CaseIterable, Identifiable {
    case format = "Format"
    case preview = "Preview"
    case editing = "Editing"
    case mediaImport = "Import"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .format: return "rectangle.expand"
        case .preview: return "eye"
        case .editing: return "slider.horizontal.3"
        case .mediaImport: return "square.and.arrow.down"
        }
    }
}

struct ProjectSettingsPanel: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var project: EditorProject
    @State private var selectedTab: ProjectSettingsTab = .format
    @State private var customWidth = ""
    @State private var customHeight = ""
    @State private var selectedAspect = "1:1"

    private let backgrounds = ["#080B0C", "#000000", "#FFFFFF", "#202B36", "#163A2B", "#382020"]

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(Color.white.opacity(0.2)).frame(width: 38, height: 4).padding(.top, 10)
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Project Settings").font(.system(size: 17, weight: .bold))
                    Text(project.name).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AetherTheme.secondaryText)
                        .frame(width: 32, height: 32).background(AetherTheme.elevated, in: Circle())
                }
                .accessibilityLabel("Close project settings")
            }
            .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 14)

            HStack(spacing: 5) {
                ForEach(ProjectSettingsTab.allCases) { tab in
                    Button { selectedTab = tab } label: {
                        VStack(spacing: 5) {
                            Image(systemName: tab.symbol).font(.system(size: 14, weight: .semibold))
                            Text(tab.rawValue).font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(selectedTab == tab ? AetherTheme.accent : AetherTheme.secondaryText)
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(selectedTab == tab ? AetherTheme.accent.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 10)

            Rectangle().fill(AetherTheme.separator).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch selectedTab {
                    case .format: formatContent
                    case .preview: previewContent
                    case .editing: editingContent
                    case .mediaImport: importContent
                    }
                }
                .padding(18)
            }
        }
        .background(AetherTheme.surface)
        .onAppear {
            customWidth = String(project.width)
            customHeight = String(project.height)
            selectedAspect = project.aspectPreset
        }
    }

    private var formatContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            sectionTitle("COMPOSITION FORMAT")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 10) {
                ForEach(["16:9", "9:16", "4:5", "1:1", "4:3", "Custom"], id: \.self) { aspect in
                    let ratio = aspectValue(aspect)
                    let selected = selectedAspect == aspect
                    Button {
                        selectedAspect = aspect
                        applyAspect(aspect)
                    } label: {
                        VStack(spacing: 6) {
                            GeometryReader { proxy in
                                let w = ratio > 1 ? proxy.size.width : proxy.size.height * ratio
                                let h = ratio > 1 ? proxy.size.width / ratio : proxy.size.height
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(selected ? AetherTheme.accent.opacity(0.2) : AetherTheme.elevated)
                                    .frame(width: min(w, proxy.size.width), height: min(h, proxy.size.height))
                                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(selected ? AetherTheme.accent : AetherTheme.secondaryText.opacity(0.35), lineWidth: selected ? 2 : 1))
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                            .frame(height: 38)
                            Text(aspect).font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(selected ? AetherTheme.accent : AetherTheme.secondaryText)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
            if selectedAspect == "Custom" {
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle("CUSTOM DIMENSIONS")
                    HStack(spacing: 10) {
                        dimensionField("Width", value: $customWidth)
                        dimensionField("Height", value: $customHeight)
                        Button("Apply") { applyCustomDimensions() }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(AetherTheme.accent)
                    }
                    Text("Set a custom canvas size from 16 to 3,840 pixels.")
                        .font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                }
            }
            sectionTitle("RESOLUTION")
            Picker("Resolution", selection: Binding(
                get: { resolutionLabel },
                set: { applyResolution($0) }
            )) {
                ForEach(["480p", "720p", "1080p", "1440p", "4K"], id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.menu).tint(AetherTheme.accent)
            HStack {
                settingLabel("Frame rate")
                Spacer()
                Picker("Frame rate", selection: $project.frameRate) {
                    ForEach([24, 25, 30, 48, 50, 60, 90, 120], id: \.self) { Text("\($0) FPS").tag($0) }
                }
                .pickerStyle(.menu).tint(AetherTheme.accent)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    settingLabel("Composition duration")
                    Spacer()
                    Text(durationLabel).font(.system(size: 12, weight: .semibold, design: .monospaced))
                }
                AetherRulerSlider(title: "Duration", value: $project.duration, range: 5...600, step: 1, suffix: "s", tickCount: 25)
                Text("Duration expands automatically when the timeline contains content beyond this range.")
                    .font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
            }
            sectionTitle("BACKGROUND")
            HStack(spacing: 12) {
                ForEach(backgrounds, id: \.self) { color in
                    Button { project.backgroundHex = color } label: {
                        Circle().fill(Color(hex: color)).frame(width: 30, height: 30)
                            .overlay(Circle().stroke(project.backgroundHex.uppercased() == color ? AetherTheme.accent : Color.white.opacity(0.2), lineWidth: project.backgroundHex.uppercased() == color ? 3 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(AetherColorPreset.name(for: color))
                }
            }
            AetherColorPicker(title: "Custom background", hex: $project.backgroundHex)
        }
    }

    private var previewContent: some View {
        VStack(alignment: .leading, spacing: 17) {
            VStack(alignment: .leading, spacing: 5) {
                sectionTitle("PREVIEW QUALITY")
                Text("Choose the preview resolution independently of final render quality. Auto adapts the preview scale using measured render cost and device headroom.")
                    .font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 8) {
                previewQualityOption("Auto", subtitle: "Adapts preview scale to render time and available device headroom.", symbol: "sparkles")
                previewQualityOption("Full", subtitle: "100% of the composition resolution. Sharpest preview, highest workload.", symbol: "viewfinder")
                previewQualityOption("Half", subtitle: "50% width and height. A balanced choice for most projects.", symbol: "square.resize")
                previewQualityOption("Quarter", subtitle: "25% width and height. Faster interaction on demanding compositions.", symbol: "square")
                previewQualityOption("Eighth", subtitle: "12.5% width and height. Lowest preview workload for heavy scenes.", symbol: "square.dashed")
                previewQualityOption("1/16", subtitle: "6.25% width and height. Lowest preview workload for demanding scenes.", symbol: "square.dashed.inset.filled")
            }
            .padding(10)
            .background(AetherTheme.elevated.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 8) {
                sectionTitle("EFFECT COMPARISON PREVIEW")
                Text("Choose the source image used by the Effects panel's 50/50 original and processed comparison.")
                    .font(.system(size: 10))
                    .foregroundStyle(AetherTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Picker("Preview Source", selection: $project.previewSettings.effectPreviewSource) {
                    Text("Current Frame").tag("Current Frame")
                    Text("Project Thumbnail").tag("Project Thumbnail")
                    Text("Aether Default").tag("Aether Default")
                }
                .pickerStyle(.segmented)
                .tint(AetherTheme.accent)
            }
            .padding(12)
            .background(AetherTheme.elevated.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
            settingsToggle("Lock Composition Scale", detail: "Disable pinch zoom and double-tap reset in the composition viewer.", value: $project.previewSettings.lockCompositionScale)
        }
    }

    private var editingContent: some View {
        VStack(alignment: .leading, spacing: 17) {
            sectionTitle("TIMELINE BEHAVIOR")
            settingsToggle(
                "Clip Snapping",
                detail: "Snap moved and trimmed clip edges to neighboring clip boundaries.",
                value: $project.editingSettings.clipSnapping
            )
            settingsToggle(
                "Magnetic Timeline",
                detail: "Snap clips and trim edges to the playhead and timeline markers.",
                value: $project.editingSettings.magneticTimeline
            )

            sectionTitle("KEYFRAMES")
            settingsToggle(
                "Keyframe All Layers",
                detail: "Add transform keyframes to every unlocked layer when you add a keyframe.",
                value: $project.editingSettings.keyframeAllLayers
            )

            sectionTitle("TIMELINE TOOLS")
            VStack(alignment: .leading, spacing: 8) {
                Text("Remove Empty Gaps")
                    .font(.system(size: 12, weight: .semibold))
                Text("Close empty spaces between clips on each layer without changing source in-points, clip durations or overlaps.")
                    .font(.system(size: 10))
                    .foregroundStyle(AetherTheme.secondaryText)
                Button(action: removeEmptyGaps) {
                    Label("Remove Empty Gaps", systemImage: "arrow.left.and.right")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .foregroundStyle(AetherTheme.primaryText)
                .disabled(!hasEmptyGaps)
                .opacity(hasEmptyGaps ? 1 : 0.45)
            }
        }
    }

    private var importContent: some View {
        VStack(alignment: .leading, spacing: 17) {
            sectionTitle("VIDEO PROXY GENERATION")
            settingsToggle(
                "Use 540p Video Proxies",
                detail: "Generate disk-backed proxies for 1080p and high-bitrate clips. Proxies are preview-only; final renders always use original media.",
                value: $project.previewSettings.useVideoProxies
            )
            Text("Proxy generation is limited to high-resolution or high-bitrate video. Images, audio and smaller clips remain on their original media.")
                .font(.system(size: 10))
                .foregroundStyle(AetherTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var hasEmptyGaps: Bool {
        project.compositions.contains { composition in
            composition.layers.contains { TimelineEngine.hasEmptyGaps(in: $0.clips) }
        }
    }

    private func removeEmptyGaps() {
        for compositionIndex in project.compositions.indices {
            var composition = project.compositions[compositionIndex]
            for layerIndex in composition.layers.indices {
                composition.layers[layerIndex].clips = TimelineEngine.removeEmptyGaps(
                    from: composition.layers[layerIndex].clips
                )
            }
            composition.revision += 1
            project.compositions[compositionIndex] = composition
        }
    }

    private func previewQualityOption(_ quality: String, subtitle: String, symbol: String) -> some View {
        let selected = project.previewSettings.quality == quality
        return Button {
            project.previewSettings.quality = quality
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(selected ? AetherTheme.accent : AetherTheme.secondaryText)
                    .frame(width: 30, height: 30)
                    .background(selected ? AetherTheme.accent.opacity(0.12) : AetherTheme.surface, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 3) {
                    Text(quality).font(.system(size: 11, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                    Text(subtitle).font(.system(size: 9)).foregroundStyle(AetherTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(selected ? AetherTheme.accent : AetherTheme.subtleText)
            }
            .padding(9)
            .background(selected ? AetherTheme.accent.opacity(0.07) : Color.clear, in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(selected ? AetherTheme.accent.opacity(0.45) : AetherTheme.separator, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var isCustomAspect: Bool {
        !["16:9", "9:16", "4:5", "1:1", "4:3"].contains {
            abs(Double(project.width) / Double(max(project.height, 1)) - aspectValue($0)) < 0.015
        }
    }

    private var resolutionLabel: String {
        let shortSide = min(project.width, project.height)
        switch shortSide {
        case ..<600: return "480p"
        case ..<900: return "720p"
        case ..<1200: return "1080p"
        case ..<1900: return "1440p"
        default: return "4K"
        }
    }

    private var durationLabel: String {
        let seconds = Int(project.duration)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private func aspectValue(_ aspect: String) -> Double {
        switch aspect {
        case "16:9": return 16.0 / 9.0
        case "9:16": return 9.0 / 16.0
        case "4:5": return 4.0 / 5.0
        case "4:3": return 4.0 / 3.0
        default: return 1
        }
    }

    private func applyAspect(_ aspect: String) {
        project.aspectPreset = aspect
        guard aspect != "Custom" else { return }
        let dimensions: (Int, Int)
        switch aspect {
        case "16:9": dimensions = (16, 9)
        case "9:16": dimensions = (9, 16)
        case "4:5": dimensions = (4, 5)
        case "4:3": dimensions = (4, 3)
        default: dimensions = (1, 1)
        }
        let shortSide = min(project.width, project.height)
        if dimensions.0 >= dimensions.1 {
            project.width = max(1, Int((Double(shortSide) * Double(dimensions.0) / Double(dimensions.1)).rounded()))
            project.height = shortSide
        } else {
            project.width = shortSide
            project.height = max(1, Int((Double(shortSide) * Double(dimensions.1) / Double(dimensions.0)).rounded()))
        }
        customWidth = String(project.width)
        customHeight = String(project.height)
    }

    private func applyResolution(_ label: String) {
        let shortSide: Int
        switch label {
        case "480p": shortSide = 480
        case "720p": shortSide = 720
        case "1440p": shortSide = 1440
        case "4K": shortSide = 2160
        default: shortSide = 1080
        }
        let ratio = Double(project.width) / Double(max(project.height, 1))
        if ratio >= 1 {
            project.height = shortSide
            project.width = Int((Double(shortSide) * ratio).rounded())
        } else {
            project.width = shortSide
            project.height = Int((Double(shortSide) / ratio).rounded())
        }
        customWidth = String(project.width)
        customHeight = String(project.height)
    }

    private func applyCustomDimensions() {
        guard let width = Int(customWidth), let height = Int(customHeight),
              (16...3840).contains(width), (16...3840).contains(height) else { return }
        project.width = width
        project.height = height
        project.aspectPreset = "Custom"
    }

    private func numericSetting(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, suffix: String) -> some View {
        AetherRulerSlider(title: title, value: value, range: range, step: step, suffix: suffix)
    }

    private func settingsToggle(_ title: String, detail: String, value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(detail).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
            }
        }
        .tint(AetherTheme.accent)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.system(size: 9, weight: .bold)).tracking(1.3).foregroundStyle(AetherTheme.secondaryText)
    }

    private func settingLabel(_ title: String) -> some View {
        Text(title).font(.system(size: 12, weight: .medium))
    }

    private func dimensionField(_ title: String, value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 9)).foregroundStyle(AetherTheme.secondaryText)
            TextField(title, text: value).keyboardType(.numberPad)
                .padding(9).background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

private struct NumericEntry: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let suffix: String
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("", text: $text)
            .keyboardType(.decimalPad)
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .multilineTextAlignment(.trailing)
            .focused($isFocused)
            .padding(.horizontal, 8).padding(.vertical, 7)
            .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 7))
            .onAppear { syncText() }
            .onChange(of: value) { _ in if !isFocused { syncText() } }
            .onChange(of: text) { newValue in if let parsed = Double(newValue), range.contains(parsed) { value = parsed } }
            .onChange(of: isFocused) { focused in if !focused { commit() } }
            .onSubmit { commit(); isFocused = false }
                }

    private func syncText() {
        text = value.rounded() == value ? String(Int(value)) + suffix : String(format: "%.1f%@", value, suffix)
    }

    private func commit() {
        let cleaned = text.replacingOccurrences(of: suffix, with: "")
        if let parsed = Double(cleaned) { value = min(max(parsed, range.lowerBound), range.upperBound) }
        syncText()
    }
}
