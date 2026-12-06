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
    @AppStorage("aether.defaults.background") private var defaultBackground = "#111113"
    @AppStorage("aether.defaults.autoProxy") private var defaultAutoProxy = true

    let onCreated: (EditorProject) -> Void

    @State private var name = "Untitled Project"
    @State private var aspect = "1:1"
    @State private var resolution = "1080p"
    @State private var frameRate = 30
    @State private var background = "#111113"
    @State private var customWidth = "1080"
    @State private var customHeight = "1080"
    @State private var autoProxy = true
    @State private var didLoadDefaults = false

    private let aspects = [
        AspectPreset(title: "9:16", width: 9, height: 16),
        AspectPreset(title: "16:9", width: 16, height: 9),
        AspectPreset(title: "4:5", width: 4, height: 5),
        AspectPreset(title: "1:1", width: 1, height: 1),
        AspectPreset(title: "4:3", width: 4, height: 3),
        AspectPreset(title: "2.35:1", width: 235, height: 100),
        AspectPreset(title: "Custom", width: 1, height: 1)
    ]

    private let resolutions = ["720p", "1080p", "2K", "4K", "Custom"]
    private let frameRates = [12, 15, 24, 30, 60, 120]
    private let backgrounds = ["#000000", "#111113", "#FFFFFF", "#252932", "#1AD69B"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    projectNameSection
                    aspectSection
                    resolutionSection
                    frameRateSection
                    backgroundSection
                    enginePreviewCard

                    if let error = store.lastError {
                        Text(error)
                            .font(.system(size: 11))
                            .foregroundStyle(Color(hex: "#F59E0B"))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 24)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background(AetherTheme.background)
            .safeAreaInset(edge: .top, spacing: 0) {
                modalHeader
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                createFooter
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .onAppear(perform: loadDefaults)
    }

    private var modalHeader: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AetherTheme.primaryText)
                    .frame(width: 38, height: 38)
                    .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 11))
            }
            .accessibilityLabel("Close new project panel")
            Spacer()
            Text("NEW PROJECT")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(AetherTheme.primaryText)
            Spacer()
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.clear)
                .frame(width: 38, height: 38)
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .background(AetherTheme.background)
        .overlay(alignment: .bottom) {
            Rectangle().fill(AetherTheme.separator).frame(height: 1)
        }
    }

    private var projectNameSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            fieldLabel("PROJECT NAME")
            TextField("Untitled Project", text: $name)
                .font(.system(size: 14, weight: .medium))
                .textInputAutocapitalization(.words)
                .padding(.horizontal, 13)
                .frame(height: 46)
                .foregroundStyle(AetherTheme.primaryText)
                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(AetherTheme.separator, lineWidth: 1))
        }
    }

    private var aspectSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            fieldLabel("ASPECT RATIO")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(aspects) { preset in
                        Button { aspect = preset.title } label: {
                            VStack(spacing: 8) {
                                AspectPreview(width: preset.width, height: preset.height, selected: aspect == preset.title)
                                    .frame(width: 42, height: 49)
                                Text(preset.title)
                                    .font(.system(size: 9, weight: aspect == preset.title ? .bold : .medium, design: .monospaced))
                                    .foregroundStyle(aspect == preset.title ? AetherTheme.accent : AetherTheme.secondaryText)
                            }
                            .frame(width: 76, height: 88)
                            .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 11))
                            .overlay(RoundedRectangle(cornerRadius: 11).stroke(aspect == preset.title ? AetherTheme.accent : AetherTheme.separator, lineWidth: aspect == preset.title ? 1.5 : 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var resolutionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            fieldLabel("RESOLUTION")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(resolutions, id: \.self) { value in
                        optionChip(value, selected: resolution == value) {
                            resolution = value
                        }
                    }
                }
            }
            if resolution == "Custom" || aspect == "Custom" {
                HStack(spacing: 9) {
                    dimensionField("Width", value: $customWidth)
                    dimensionField("Height", value: $customHeight)
                }
            }
        }
    }

    private var frameRateSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            fieldLabel("FRAME RATE")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(frameRates, id: \.self) { value in
                        optionChip("\(value) fps", selected: frameRate == value) {
                            frameRate = value
                        }
                    }
                }
            }
        }
    }

    private var backgroundSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            fieldLabel("BACKGROUND")
            HStack(spacing: 13) {
                ForEach(backgrounds, id: \.self) { color in
                    Button { background = color } label: {
                        Circle()
                            .fill(Color(hex: color))
                            .frame(width: 34, height: 34)
                            .overlay(Circle().stroke(.white.opacity(background == color ? 0.95 : 0.18), lineWidth: background == color ? 2 : 1))
                            .overlay {
                                if background == color {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(color == "#FFFFFF" || color == "#1AD69B" ? .black : .white)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Background \(AetherColorPreset.name(for: color))")
                }
                Spacer(minLength: 0)
                AetherColorPicker(title: "Custom", hex: $background)
                    .frame(width: 54, height: 44)
            }
        }
    }

    private var enginePreviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("ENGINE SETUP")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(AetherTheme.secondaryText)
                    Text("Metal preview pipeline")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AetherTheme.primaryText)
                }
                Spacer()
                Image(systemName: "cpu")
                    .font(.system(size: 17))
                    .foregroundStyle(AetherTheme.accent)
                    .frame(width: 36, height: 36)
                    .background(AetherTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }

            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(AetherTheme.stage)
                    AspectPreview(width: previewDimensions.width, height: previewDimensions.height, selected: true)
                        .padding(10)
                }
                .frame(width: 78, height: 86)
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(previewDimensions.width) × \(previewDimensions.height)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(AetherTheme.primaryText)
                    Text("\(frameRate) frames per second")
                        .font(.system(size: 10))
                        .foregroundStyle(AetherTheme.secondaryText)
                    Text("Original media is retained for final export.")
                        .font(.system(size: 10))
                        .foregroundStyle(AetherTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            Toggle(isOn: $autoProxy) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Auto Proxy")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AetherTheme.primaryText)
                    Text("Generate lightweight preview media for supported high-resolution clips")
                        .font(.system(size: 9))
                        .foregroundStyle(AetherTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(AetherTheme.accent)
        }
        .padding(13)
        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(AetherTheme.separator, lineWidth: 1))
    }

    private var createFooter: some View {
        Button(action: createProject) {
            HStack(spacing: 9) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                Text("CREATE PROJECT")
                    .font(.system(size: 13, weight: .bold))
                    .tracking(0.6)
            }
            .foregroundStyle(AetherTheme.accentInk)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 13))
        }
        .disabled(!isConfigurationValid)
        .opacity(isConfigurationValid ? 1 : 0.45)
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(AetherTheme.background)
        .overlay(alignment: .top) {
            Rectangle().fill(AetherTheme.separator).frame(height: 1)
        }
    }

    private var previewDimensions: (width: Int, height: Int) {
        resolvedDimensions()
    }

    private var isConfigurationValid: Bool {
        let dimensions = resolvedDimensions()
        return dimensions.width >= 16 && dimensions.height >= 16 &&
            dimensions.width <= 3840 && dimensions.height <= 3840
    }

    private func loadDefaults() {
        guard !didLoadDefaults else { return }
        aspect = aspects.contains(where: { $0.title == defaultAspect }) ? defaultAspect : "1:1"
        switch defaultResolution {
        case "1440p": resolution = "2K"
        case "480p": resolution = "720p"
        case "720p", "1080p", "2K", "4K", "Custom": resolution = defaultResolution
        default: resolution = "1080p"
        }
        frameRate = frameRates.contains(defaultFPS) ? defaultFPS : 30
        background = defaultBackground
        autoProxy = defaultAutoProxy
        didLoadDefaults = true
    }

    private func createProject() {
        guard isConfigurationValid else { return }
        let dimensions = resolvedDimensions()
        guard var project = store.createProject(
            name: name,
            width: dimensions.width,
            height: dimensions.height,
            frameRate: frameRate,
            backgroundHex: background,
            aspectPreset: aspect
        ) else { return }
        project.previewSettings.useVideoProxies = autoProxy
        store.save(project)
        defaultAspect = aspect
        defaultResolution = resolution == "2K" ? "1440p" : (resolution == "Custom" ? "1080p" : resolution)
        defaultFPS = frameRate
        defaultBackground = background
        defaultAutoProxy = autoProxy
        onCreated(project)
    }

    private func resolvedDimensions() -> (width: Int, height: Int) {
        if aspect == "Custom" || resolution == "Custom" {
            return (Int(customWidth) ?? 0, Int(customHeight) ?? 0)
        }

        let preset = aspects.first { $0.title == aspect } ?? aspects[3]
        let shortSide: Int
        switch resolution {
        case "720p": shortSide = 720
        case "2K": shortSide = 1440
        case "4K": shortSide = 2160
        default: shortSide = 1080
        }

        if preset.width >= preset.height {
            return (
                max(1, Int((Double(shortSide) * Double(preset.width) / Double(preset.height)).rounded())),
                shortSide
            )
        }
        return (
            shortSide,
            max(1, Int((Double(shortSide) * Double(preset.height) / Double(preset.width)).rounded()))
        )
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 9, weight: .bold))
            .tracking(1.2)
            .foregroundStyle(AetherTheme.secondaryText)
    }

    private func optionChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(selected ? AetherTheme.accentInk : AetherTheme.primaryText)
                .padding(.horizontal, 13)
                .frame(height: 36)
                .background(selected ? AetherTheme.accent : AetherTheme.elevated, in: Capsule())
                .overlay(Capsule().stroke(selected ? AetherTheme.accent : AetherTheme.separator, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func dimensionField(_ title: String, value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(AetherTheme.secondaryText)
            TextField(title, text: value)
                .keyboardType(.numberPad)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(AetherTheme.primaryText)
                .padding(.horizontal, 11)
                .frame(height: 38)
                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(AetherTheme.separator, lineWidth: 1))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(selected ? AetherTheme.accent : AetherTheme.secondaryText.opacity(0.4), lineWidth: selected ? 1.5 : 1))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
