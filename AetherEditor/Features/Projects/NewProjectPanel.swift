import SwiftUI

private struct AspectPreset: Identifiable {
    let title: String
    let width: Int
    let height: Int
    var id: String { title }
}

struct NewProjectPanel: View {
    @EnvironmentObject private var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("aether.defaults.aspect") private var defaultAspect = "1:1"
    @AppStorage("aether.defaults.resolution") private var defaultResolution = "1080p"
    @AppStorage("aether.defaults.fps") private var defaultFPS = 30
    @AppStorage("aether.defaults.background") private var defaultBackground = "#080B0C"

    let onCreated: (EditorProject) -> Void
    @State private var name = ""
    @State private var aspect = "1:1"
    @State private var resolution = "1080p"
    @State private var frameRate = 30
    @State private var background = "#080B0C"
    @State private var customWidth = "1080"
    @State private var customHeight = "1080"
    @State private var didLoadDefaults = false

    private let aspects = [
        AspectPreset(title: "16:9", width: 16, height: 9),
        AspectPreset(title: "9:16", width: 9, height: 16),
        AspectPreset(title: "4:5", width: 4, height: 5),
        AspectPreset(title: "1:1", width: 1, height: 1),
        AspectPreset(title: "4:3", width: 4, height: 3),
        AspectPreset(title: "Custom", width: 1, height: 1)
    ]
    private let resolutions = ["480p", "720p", "1080p", "1440p", "4K"]
    private let frameRates = [24, 25, 30, 48, 50, 60, 90, 120]
    private let backgrounds = ["#080B0C", "#FFFFFF", "#000000", "#202B36", "#163A2B", "#382020"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 21) {
                    VStack(alignment: .center, spacing: 7) {
                        Text("NEW COMPOSITION")
                            .font(.system(size: 19, weight: .black, design: .monospaced))
                            .tracking(2.1)
                            .foregroundStyle(AetherTheme.primaryText)
                            .multilineTextAlignment(.center)
                        Text("Set up your canvas before entering the editor.")
                            .font(.system(size: 12)).foregroundStyle(AetherTheme.secondaryText)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 9) {
                        fieldLabel("PROJECT NAME")
                        TextField("New Project", text: $name)
                            .textInputAutocapitalization(.words)
                            .padding(13)
                            .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
                    }

                    VStack(alignment: .leading, spacing: 11) {
                        fieldLabel("ASPECT RATIO")
                        HStack(alignment: .bottom, spacing: 8) {
                            ForEach(aspects) { preset in
                                Button { aspect = preset.title } label: {
                                    VStack(spacing: 7) {
                                        AspectPreview(width: preset.width, height: preset.height, selected: aspect == preset.title)
                                            .frame(width: 39, height: 42)
                                        Text(preset.title)
                                            .font(.system(size: 9, weight: aspect == preset.title ? .bold : .medium))
                                            .foregroundStyle(aspect == preset.title ? AetherTheme.accent : AetherTheme.secondaryText)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if aspect == "Custom" {
                        HStack(spacing: 10) {
                            dimensionField("Width", value: $customWidth)
                            dimensionField("Height", value: $customHeight)
                        }
                    }

                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            fieldLabel("RESOLUTION")
                            Menu {
                                ForEach(resolutions, id: \.self) { value in
                                    Button(value) { resolution = value }
                                }
                            } label: { settingValue(resolution) }
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            fieldLabel("FRAME RATE")
                            Menu {
                                ForEach(frameRates, id: \.self) { value in
                                    Button("\(value) FPS") { frameRate = value }
                                }
                            } label: { settingValue("\(frameRate) FPS") }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        fieldLabel("COMPOSITION BACKGROUND")
                        HStack(spacing: 13) {
                            ForEach(backgrounds, id: \.self) { color in
                                Button { background = color } label: {
                                    Circle().fill(Color(hex: color)).frame(width: 29, height: 29)
                                        .overlay(Circle().stroke(.white.opacity(background == color ? 0.9 : 0.16), lineWidth: background == color ? 2 : 1))
                                        .overlay {
                                            if background == color {
                                                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(color == "#FFFFFF" ? .black : .white)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Background \(AetherColorPreset.name(for: color))")
                            }
                            Spacer()
                        }
                        AetherColorPicker(title: "Custom background", hex: $background)
                    }

                    if let error = store.lastError {
                        Text(error).font(.system(size: 11)).foregroundStyle(.orange)
                    }

                    Button(action: createProject) {
                        HStack {
                            Image(systemName: "plus")
                            Text("Create Project")
                        }
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(AetherTheme.background)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(!isConfigurationValid)
                    .opacity(isConfigurationValid ? 1 : 0.45)
                    .padding(.top, 5)
                }
                .padding(22)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background(AetherTheme.background)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AetherTheme.secondaryText)
                            .frame(width: 30, height: 30)
                            .background(AetherTheme.elevated, in: Circle())
                    }
                    .accessibilityLabel("Close new project panel")
                }
                ToolbarItem(placement: .principal) {
                    Text("CREATE PROJECT").font(.system(size: 10, weight: .bold)).tracking(1.6)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            guard !didLoadDefaults else { return }
            aspect = defaultAspect
            resolution = defaultResolution
            frameRate = defaultFPS
            background = defaultBackground
            didLoadDefaults = true
        }
    }

    private var isConfigurationValid: Bool {
        let dimensions = resolvedDimensions()
        return dimensions.width > 0 && dimensions.height > 0 &&
            dimensions.width <= 3840 && dimensions.height <= 3840 &&
            (aspect != "Custom" || (dimensions.width >= 16 && dimensions.height >= 16))
    }

    private func createProject() {
        guard isConfigurationValid else { return }
        let dimensions = resolvedDimensions()
        let project = store.createProject(
            name: name,
            width: dimensions.width,
            height: dimensions.height,
            frameRate: frameRate,
            backgroundHex: background
        )
        if let project { onCreated(project) }
    }

    private func resolvedDimensions() -> (width: Int, height: Int) {
        if aspect == "Custom" {
            return (Int(customWidth) ?? 0, Int(customHeight) ?? 0)
        }
        let preset = aspects.first { $0.title == aspect } ?? aspects[3]
        let shortSide: Int
        switch resolution {
        case "480p": shortSide = 480
        case "720p": shortSide = 720
        case "1440p": shortSide = 1440
        case "4K": shortSide = 2160
        default: shortSide = 1080
        }
        if preset.width >= preset.height {
            return (max(1, Int((Double(shortSide) * Double(preset.width) / Double(preset.height)).rounded())), shortSide)
        }
        return (shortSide, max(1, Int((Double(shortSide) * Double(preset.height) / Double(preset.width)).rounded())))
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title).font(.system(size: 9, weight: .bold)).tracking(1.3).foregroundStyle(AetherTheme.secondaryText)
    }

    private func settingValue(_ value: String) -> some View {
        HStack {
            Text(value).font(.system(size: 13, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
            Spacer()
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(AetherTheme.secondaryText)
        }
        .padding(13)
        .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 11))
    }

    private func dimensionField(_ title: String, value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
            TextField(title, text: value)
                .keyboardType(.numberPad)
                .padding(12)
                .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

private struct AspectPreview: View {
    let width: Int
    let height: Int
    let selected: Bool

    var body: some View {
        GeometryReader { geometry in
            let ratio = CGFloat(width) / CGFloat(max(height, 1))
            let frameWidth = ratio >= 1 ? geometry.size.width : geometry.size.height * ratio
            let frameHeight = ratio >= 1 ? geometry.size.width / ratio : geometry.size.height
            RoundedRectangle(cornerRadius: 4)
                .fill(selected ? AetherTheme.accent.opacity(0.18) : AetherTheme.elevated)
                .frame(width: min(frameWidth, geometry.size.width), height: min(frameHeight, geometry.size.height))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(selected ? AetherTheme.accent : AetherTheme.secondaryText.opacity(0.4), lineWidth: selected ? 2 : 1))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
