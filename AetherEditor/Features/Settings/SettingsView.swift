import SwiftUI
import UIKit
import Metal
import Darwin
import UniformTypeIdentifiers

private enum SupportTab: String, CaseIterable {
    case help = "Help"
    case device = "Device Info"
    case donate = "Donate"
}

struct SettingsView: View {
    @EnvironmentObject private var store: ProjectStore
    @EnvironmentObject private var renderQueue: RenderQueueService
    @StateObject private var fontLibrary = FontLibraryService()
    @ObservedObject private var memoryMonitor = MemoryPressureMonitor.shared
    @AppStorage("aether.defaults.aspect") private var aspect = "1:1"
    @AppStorage("aether.defaults.resolution") private var resolution = "1080p"
    @AppStorage("aether.defaults.fps") private var frameRate = 30
    @AppStorage("aether.defaults.background") private var background = "#111113"
    @AppStorage("aether.preview.cacheWhenIdle") private var cacheFramesWhenIdle = true
    @AppStorage("aether.editing.showAllLayersWhenSelected") private var showAllLayersWhenSelected = true
    @AppStorage("aether.defaults.autoProxy") private var autoProxy = true
    @AppStorage("aether.editor.leftHandedControls") private var leftHandedControls = false
    @AppStorage("aether.editor.haptics") private var hapticsEnabled = true
    @AppStorage("aether.theme") private var theme = "Aether Default"
    @AppStorage("aether.theme.background") private var customThemeBackground = "#15171B"
    @AppStorage("aether.theme.surface") private var customThemeSurface = "#1D2026"
    @AppStorage("aether.theme.elevated") private var customThemeElevated = "#252932"
    @AppStorage("aether.theme.accent") private var customThemeAccent = "#1AD69B"
    @State private var showingPurgePreviewCache = false
    @State private var showingPurgeAllCaches = false
    @State private var showingSupport = false
    @State private var showingFontImporter = false
    @State private var fontImportMessage: String?
    @State private var isRunningCPU = false
    @State private var isRunningGPU = false
    @State private var isRunningMemory = false
    @State private var memoryResult: String?
    @State private var previewRecommendation: String?
    @State private var cpuResult: String?
    @State private var gpuResult: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Settings").font(.system(size: 29, weight: .bold, design: .rounded)).foregroundStyle(AetherTheme.primaryText)
                    Text("Preferences, storage, diagnostics and application information.")
                        .font(.system(size: 12)).foregroundStyle(AetherTheme.secondaryText)
                }

                section("PLAYBACK & PROXY ENGINE", "Composition defaults and preview media behavior.") {
                    settingRow("Aspect Ratio", detail: "Default composition shape") {
                        Picker("Aspect Ratio", selection: $aspect) {
                            ForEach(["16:9", "9:16", "4:5", "1:1", "4:3", "2.35:1", "Custom"], id: \.self) {
                                Text($0).tag($0)
                            }
                        }
                        .labelsHidden()
                        .tint(AetherTheme.accent)
                    }
                    divider
                    settingRow("Resolution", detail: "Default composition output size") {
                        Picker("Resolution", selection: $resolution) {
                            ForEach(["480p", "720p", "1080p", "1440p", "4K"], id: \.self) {
                                Text($0).tag($0)
                            }
                        }
                        .labelsHidden()
                        .tint(AetherTheme.accent)
                    }
                    divider
                    settingRow("Frame Rate", detail: "Default composition frame rate") {
                        Picker("Frame Rate", selection: $frameRate) {
                            ForEach([12, 15, 24, 25, 30, 48, 50, 60, 90, 120], id: \.self) {
                                Text("\($0) FPS").tag($0)
                            }
                        }
                        .labelsHidden()
                        .tint(AetherTheme.accent)
                    }
                    divider
                    VStack(alignment: .leading, spacing: 12) {
                        settingRow("Background", detail: "Default composition background") {
                            Menu {
                                ForEach(AetherColorPreset.all) { preset in
                                    Button { background = preset.hex } label: {
                                        Label(preset.name, systemImage: background.uppercased() == preset.hex ? "checkmark.circle.fill" : "circle.fill")
                                    }
                                }
                            } label: {
                                HStack(spacing: 7) {
                                    Circle().fill(Color(hex: background)).frame(width: 23, height: 23)
                                        .overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 1))
                                    Text(AetherColorPreset.name(for: background))
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(AetherTheme.primaryText)
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(AetherTheme.secondaryText)
                                }
                            }
                        }
                        AetherColorPicker(title: "Custom background", hex: $background)
                    }
                    divider
                    Toggle(isOn: $autoProxy) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Auto Proxy")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AetherTheme.primaryText)
                            Text("Generate preview proxies for supported high-resolution media. Original media remains in final exports.")
                                .font(.system(size: 10))
                                .foregroundStyle(AetherTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(AetherTheme.accent)
                }

                section("EDITOR ERGONOMICS", "Personalize the workspace appearance and interaction.") {
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(["Aether Default", "White Theme", "Dark Theme (OLED)", "Eye Protection", "Custom"], id: \.self) { option in
                            Button { theme = option } label: {
                                HStack(spacing: 12) {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(themeSwatch(option))
                                        .frame(width: 42, height: 32)
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(AetherTheme.separator, lineWidth: 1))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(option)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(AetherTheme.primaryText)
                                        Text(themeDescription(option))
                                            .font(.system(size: 10))
                                            .foregroundStyle(AetherTheme.secondaryText)
                                    }
                                    Spacer()
                                    if theme == option {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(AetherTheme.accent)
                                    }
                                }
                                .padding(9)
                                .background(theme == option ? AetherTheme.accent.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 11))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        if theme == "Custom" {
                            AetherColorPicker(title: "Background", hex: $customThemeBackground)
                            AetherColorPicker(title: "Panel", hex: $customThemeSurface)
                            AetherColorPicker(title: "Raised controls", hex: $customThemeElevated)
                            AetherColorPicker(title: "Accent", hex: $customThemeAccent)
                        }
                    }
                    divider
                    Toggle(isOn: $showAllLayersWhenSelected) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Show All Layers")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AetherTheme.primaryText)
                            Text("Keep every layer visible and highlight the active layer.")
                                .font(.system(size: 10))
                                .foregroundStyle(AetherTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(AetherTheme.accent)
                    .accessibilityLabel("Show all timeline layers when a layer is selected")
                    divider
                    Toggle(isOn: $leftHandedControls) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Left-Handed Controls")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AetherTheme.primaryText)
                            Text("Mirror the editor's transform and inspector control rails.")
                                .font(.system(size: 10))
                                .foregroundStyle(AetherTheme.secondaryText)
                        }
                    }
                    .tint(AetherTheme.accent)
                    divider
                    Toggle(isOn: $hapticsEnabled) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Haptics")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AetherTheme.primaryText)
                            Text("Enable tactile feedback for timeline and keyframe actions.")
                                .font(.system(size: 10))
                                .foregroundStyle(AetherTheme.secondaryText)
                        }
                    }
                    .tint(AetherTheme.accent)
                    divider
                    settingRow("Interface Language", detail: "English is the currently supported interface language.") {
                        Text("English")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AetherTheme.secondaryText)
                    }
                }

                section("METAL & MEMORY PRESSURE", "Live memory budgets and preview resource usage.") {
                    Toggle(isOn: $cacheFramesWhenIdle) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Cache Frames When Idle")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AetherTheme.primaryText)
                            Text("Decode upcoming preview frames in the background, reuse them while scrubbing, and discard frames outside the active window.")
                                .font(.system(size: 10))
                                .foregroundStyle(AetherTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(AetherTheme.accent)
                    .accessibilityLabel("Cache frames when idle")
                    divider
                    settingRow("Memory Pressure", detail: "Proactive iOS memory-pressure monitoring") {
                        Text(memoryMonitor.pressureLevel.rawValue.capitalized)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(memoryMonitor.pressureLevel == .normal ? AetherTheme.accent : AetherTheme.primaryText)
                    }
                    divider
                    settingRow("Available Memory", detail: "Current process memory headroom") {
                        Text(memoryMonitor.availableMemoryBytes.map { formattedSize(Int64($0)) } ?? "Unavailable")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AetherTheme.primaryText)
                    }
                    divider
                    settingRow("Preview Frame Cache", detail: "In-memory composition frames") {
                        Text(formattedSize(Int64(memoryMonitor.cacheUsage.previewFrameBytes)))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AetherTheme.primaryText)
                    }
                    divider
                    settingRow("Decoded Frame Cache", detail: "Decoded video pixel buffers") {
                        Text(formattedSize(Int64(memoryMonitor.cacheUsage.decodedFrameBytes)))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AetherTheme.primaryText)
                    }
                    divider
                    settingRow("Metal Texture Pool", detail: "Reusable GPU textures") {
                        Text(formattedSize(Int64(memoryMonitor.cacheUsage.metalTextureBytes)))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AetherTheme.primaryText)
                    }
                    divider
                    settingRow("Total Cache RAM", detail: "Tracked preview, decoded and Metal memory") {
                        Text(formattedSize(Int64(memoryMonitor.cacheUsage.totalBytes)))
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(AetherTheme.accent)
                    }
                }

                section("CUSTOM EFFECT PACKS", "Manage installed Metal shaders and reusable layer presets.") {
                    NavigationLink {
                        PacksPresetsView()
                    } label: {
                        actionRow("Manage Packs & Presets", detail: "Installed .aethereffect packages and saved layer setups", symbol: "sparkles")
                    }
                }

                section("FONT LIBRARY", "Install and inspect fonts available to text layers.") {
                    if fontLibrary.fonts.isEmpty {
                        Text("No custom fonts installed.")
                            .font(.system(size: 11))
                            .foregroundStyle(AetherTheme.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 5)
                    } else {
                        ForEach(fontLibrary.fonts) { font in
                            settingRow(font.familyName, detail: font.postScriptName) {
                                Text("Installed")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(AetherTheme.accent)
                            }
                            divider
                        }
                    }
                    Button { showingFontImporter = true } label: {
                        actionRow("Import Font", detail: "Install a .ttf, .otf or .ttc font file", symbol: "textformat")
                    }
                }

                section("CACHE & RENDER QUEUE", "Project storage, disposable caches and background exports.") {
                    settingRow("Project Storage", detail: "Manifests and imported media") {
                        Text(formattedSize(store.storageSize()))
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AetherTheme.accent)
                    }
                    divider
                    NavigationLink {
                        RenderQueuePanel()
                    } label: {
                        actionRow(
                            "Render Queue",
                            detail: "\(renderQueue.jobs.filter { $0.state == .queued || $0.state == .rendering }.count) active · \(renderQueue.jobs.count) total jobs",
                            symbol: "tray.and.arrow.up"
                        )
                    }
                    divider
                    Button { showingPurgePreviewCache = true } label: {
                        actionRow("Purge Preview Cache", detail: "Release editor RAM and GPU preview resources", symbol: "memorychip")
                    }
                    .confirmationDialog("Purge preview cache?", isPresented: $showingPurgePreviewCache, titleVisibility: .visible) {
                        Button("Purge Preview Cache", role: .destructive) {
                            memoryMonitor.purgePreviewCaches()
                            memoryMonitor.refreshMetrics()
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Active preview, decoded-frame and pooled Metal resources are released. Projects and imported media are preserved.")
                    }
                    divider
                    Button { showingPurgeAllCaches = true } label: {
                        actionRow("Purge All Caches", detail: "Release RAM and remove disposable disk caches", symbol: "trash")
                    }
                    .confirmationDialog("Purge all caches?", isPresented: $showingPurgeAllCaches, titleVisibility: .visible) {
                        Button("Purge All Caches", role: .destructive) {
                            Task {
                                await memoryMonitor.purgeAllCaches()
                                store.clearCache()
                                memoryMonitor.refreshMetrics()
                            }
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("All registered preview caches and disposable disk caches are removed. Projects and imported media are preserved.")
                    }
                }

                section("DEVICE DIAGNOSTICS", "Run separate CPU and Metal GPU workloads on this device.") {
                    diagnosticRow("Run CPU Test", detail: "Measure a local processor workload", symbol: "cpu",
                                  running: isRunningCPU, result: cpuResult) { runCPUTest() }
                    divider
                    diagnosticRow("Run GPU Test", detail: "Render the radial-blur workload through Metal", symbol: "square.3.layers.3d",
                                  running: isRunningGPU, result: gpuResult) { runGPUTest() }
                    divider
                    diagnosticRow("Run Memory Pressure Test", detail: "Check bounded allocation and memory headroom", symbol: "memorychip",
                                  running: isRunningMemory, result: memoryResult) { runMemoryTest() }
                    if let previewRecommendation {
                        HStack(spacing: 9) {
                            Image(systemName: "sparkles").foregroundStyle(AetherTheme.accent)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Recommended Preview Quality").font(.system(size: 11, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                                Text(previewRecommendation).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                            }
                        }
                        .padding(11).background(AetherTheme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
                    }
                    Text("Tests use the same radial-blur rendering path as the editor. Results are local estimates, not certified benchmarks.")
                        .font(.system(size: 10)).foregroundStyle(AetherTheme.subtleText)
                }

                section("ABOUT", "Application identity and project information.") {
                    settingRow("Version", detail: "Aether Editor") {
                        Text("0.1.0").font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(AetherTheme.accent)
                    }
                    divider
                    NavigationLink { PatchNotesView() } label: {
                        actionRow("Patch Notes", detail: "Recent changes and release notes", symbol: "doc.text")
                    }
                    divider
                    NavigationLink { DeviceInformationView() } label: {
                        actionRow("Device Information", detail: "Hardware, operating system and runtime details", symbol: "iphone")
                    }
                    divider
                    Link(destination: URL(string: "https://github.com/IamAizen17/Aether_Editor")!) {
                        actionRow("Project Repository", detail: "Official source repository", symbol: "chevron.left.forwardslash.chevron.right")
                    }
                    divider
                    settingRow("License", detail: "Proprietary software · All rights reserved") {
                        Text("CLOSED SOURCE").font(.system(size: 9, weight: .bold)).tracking(0.7).foregroundStyle(AetherTheme.accent)
                    }
                    divider
                    Button { showingSupport = true } label: {
                        actionRow("Help & Support", detail: "Guides, troubleshooting and ways to support development", symbol: "questionmark.circle")
                    }
                }

                Text("AETHER EDITOR  ·  BUILT FOR CREATORS")
                    .font(.system(size: 9, weight: .semibold)).tracking(1.3)
                    .foregroundStyle(AetherTheme.subtleText).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 18).padding(.top, 25).padding(.bottom, 30)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .background(AetherTheme.background)
        .onAppear { fontLibrary.reload() }
        .fileImporter(
            isPresented: $showingFontImporter,
            allowedContentTypes: [
                UTType(filenameExtension: "ttf") ?? .data,
                UTType(filenameExtension: "otf") ?? .data,
                UTType(filenameExtension: "ttc") ?? .data
            ],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                do {
                    let entry = try fontLibrary.install(from: url)
                    fontImportMessage = "Installed \(entry.familyName)."
                } catch {
                    fontImportMessage = "Font import failed: \(error.localizedDescription)"
                }
            case .failure(let error):
                fontImportMessage = "Font import failed: \(error.localizedDescription)"
            }
        }
        .alert("Font Library", isPresented: Binding(
            get: { fontImportMessage != nil },
            set: { if !$0 { fontImportMessage = nil } }
        )) {
            Button("OK", role: .cancel) { fontImportMessage = nil }
        } message: {
            Text(fontImportMessage ?? "")
        }
        .task {
            memoryMonitor.refreshMemoryAvailability()
            while !Task.isCancelled {
                memoryMonitor.refreshMemoryAvailability()
                memoryMonitor.refreshMetrics()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
        .sheet(isPresented: $showingSupport) {
            NavigationStack {
                HelpSupportView()
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") { showingSupport = false }.foregroundStyle(AetherTheme.accent)
                        }
                    }
            }
        }
    }

    private func themeSwatch(_ option: String) -> Color {
        switch option {
        case "White Theme": return Color(hex: "#F3F5F4")
        case "Dark Theme (OLED)": return .black
        case "Eye Protection": return Color(hex: "#DCE6D2")
        case "Custom": return Color(hex: customThemeBackground)
        default: return Color(hex: "#15171B")
        }
    }

    private func themeDescription(_ option: String) -> String {
        switch option {
        case "White Theme": return "Bright surfaces with dark interface text"
        case "Dark Theme (OLED)": return "True black surfaces for OLED displays"
        case "Eye Protection": return "Soft green-tinted low-glare surfaces"
        case "Custom": return "Choose your own interface colours"
        default: return "Aether's signature dark and green appearance"
        }
    }

    private var divider: some View { Rectangle().fill(AetherTheme.separator).frame(height: 1) }

    private func section<Content: View>(_ title: String, _ subtitle: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 10, weight: .bold)).tracking(1.5).foregroundStyle(AetherTheme.accent)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText)
            }
            VStack(alignment: .leading, spacing: 11, content: content)
                .padding(14).background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 17))
                .overlay(RoundedRectangle(cornerRadius: 17).stroke(AetherTheme.separator, lineWidth: 1))
        }
    }

    private func settingRow<Trailing: View>(_ title: String, detail: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                Text(detail).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
            }
            Spacer(minLength: 8)
            trailing()
        }
    }

    private func actionRow(_ title: String, detail: String, symbol: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(AetherTheme.accent)
                .frame(width: 32, height: 32).background(AetherTheme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                Text(detail).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(AetherTheme.subtleText)
        }
        .contentShape(Rectangle()).padding(.vertical, 2)
    }

    private func diagnosticRow(_ title: String, detail: String, symbol: String, running: Bool, result: String?, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: action) {
                HStack(spacing: 11) {
                    Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(AetherTheme.accent)
                        .frame(width: 32, height: 32).background(AetherTheme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(running ? "Testing…" : title).font(.system(size: 13, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                        Text(detail).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                    }
                    Spacer()
                    if running { ProgressView().tint(AetherTheme.accent) }
                    else { Image(systemName: "play.fill").font(.system(size: 10)).foregroundStyle(AetherTheme.accent) }
                }
            }
            .buttonStyle(.plain).disabled(running || isRunningCPU || isRunningGPU || isRunningMemory)
            if let result { Text(result).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText) }
        }
    }

    private func formattedSize(_ bytes: Int64) -> String {
        if bytes < 1_048_576 { return "\(bytes / 1_024) KB" }
        return String(format: "%.1f MB", Double(bytes) / 1_048_576)
    }

    private func runCPUTest() {
        isRunningCPU = true
        cpuResult = nil
        Task.detached(priority: .userInitiated) {
            let result = RenderingDiagnostics.measure(backend: .cpu)
            await MainActor.run {
                cpuResult = result
                isRunningCPU = false
            }
        }
    }

    private func runGPUTest() {
        isRunningGPU = true
        gpuResult = nil
        Task.detached(priority: .userInitiated) {
            let result = RenderingDiagnostics.measure(backend: .gpu)
            await MainActor.run {
                gpuResult = result
                isRunningGPU = false
            }
        }
    }

    private func runMemoryTest() {
        isRunningMemory = true
        memoryResult = nil
        Task.detached(priority: .userInitiated) {
            let report = RenderingDiagnostics.memoryPressureTest()
            await MainActor.run {
                memoryResult = report.summary
                previewRecommendation = report.recommendation
                isRunningMemory = false
            }
        }
    }

}

private struct DeviceInformationView: View {
    @State private var didCopy = false
    private let device = UIDevice.current
    private let gpu = MTLCreateSystemDefaultDevice()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 12) {
                        Image(systemName: "iphone.gen3")
                            .font(.system(size: 24, weight: .light))
                            .foregroundStyle(AetherTheme.accent)
                            .frame(width: 56, height: 56)
                            .background(AetherTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(device.name.isEmpty ? device.model : device.name)
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundStyle(AetherTheme.primaryText)
                            Text("DEVICE INFORMATION")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(1.4)
                                .foregroundStyle(AetherTheme.accent)
                        }
                        Spacer()
                    }
                    Text("Hardware and system details for troubleshooting and compatibility checks.")
                        .font(.system(size: 11))
                        .foregroundStyle(AetherTheme.secondaryText)
                }
                .padding(17)
                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(AetherTheme.separator, lineWidth: 1))

                infoSection("DEVICE") {
                    infoRow("Device", device.model)
                    infoRow("Model", hardwareIdentifier)
                    infoRow("OS", "iOS \(device.systemVersion)")
                }
                infoSection("HARDWARE") {
                    infoRow("Processor", "Apple Silicon · \(ProcessInfo.processInfo.processorCount) cores")
                    infoRow("Architecture", "ARM64")
                    infoRow("RAM", ByteCountFormatter.string(fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory), countStyle: .memory))
                    infoRow("Storage", storageSummary)
                    infoRow("Thermals", thermalState)
                    infoRow("GPU", gpu?.name ?? "Metal unavailable")
                    infoRow("Hardware Acceleration", gpu == nil ? "Metal unavailable" : "Metal compute available")
                    infoRow("Display", screenDescription)
                }
                infoSection("APPLICATION") {
                    infoRow("App", "Aether Editor")
                    infoRow("Version", Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
                    infoRow("Build", Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")
                    infoRow("Bundle ID", Bundle.main.bundleIdentifier ?? "Unknown")
                }

                Button(action: copyInformation) {
                    Label(didCopy ? "Copied Device Information" : "Copy Device Information",
                          systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AetherTheme.background)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 13))
                }
                .buttonStyle(.plain)

                Text("This information is read locally and copied only when you choose to use the copy action. Aether does not upload diagnostics automatically.")
                    .font(.system(size: 10))
                    .foregroundStyle(AetherTheme.subtleText)
            }
            .padding(18)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .background(AetherTheme.background)
        .navigationTitle("Device Information")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var hardwareIdentifier: String {
        var size = 0
        sysctlbyname("hw.machine", nil, &size, nil, 0)
        guard size > 0 else { return "Unavailable" }
        var value = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.machine", &value, &size, nil, 0)
        return String(cString: value)
    }

    private var storageSummary: String {
        let attributes = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        let total = (attributes?[.systemSize] as? NSNumber)?.int64Value
        let free = (attributes?[.systemFreeSize] as? NSNumber)?.int64Value
        guard let total, let free else { return "Unavailable" }
        return "\(ByteCountFormatter.string(fromByteCount: total, countStyle: .file)) total · \(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)) available"
    }

    private var screenDescription: String {
        let screen = UIScreen.main
        return String(format: "%.0f × %.0f @ %.1fx", screen.bounds.width * screen.scale, screen.bounds.height * screen.scale, screen.scale)
    }

    private var thermalState: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }

    private var diagnosticReport: String {
        """
        Aether Editor Device Report
        Device: \(device.model)
        Model: \(hardwareIdentifier)
        OS: iOS \(device.systemVersion)
        Processor: Apple Silicon · \(ProcessInfo.processInfo.processorCount) cores
        Architecture: ARM64
        RAM: \(ByteCountFormatter.string(fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory), countStyle: .memory))
        Storage: \(storageSummary)
        Thermals: \(thermalState)
        GPU: \(gpu?.name ?? "Metal unavailable")
        Hardware Acceleration: \(gpu == nil ? "Metal unavailable" : "Metal compute available")
        Display: \(screenDescription)
        App: Aether Editor
        Version: \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
        Build: \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")
        Bundle ID: \(Bundle.main.bundleIdentifier ?? "Unknown")
        """
    }

    private func copyInformation() {
        UIPasteboard.general.string = diagnosticReport
        didCopy = true
    }

    private func infoSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(AetherTheme.accent)
            VStack(spacing: 0, content: content)
                .padding(.horizontal, 14)
                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(AetherTheme.separator, lineWidth: 1))
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title).foregroundStyle(AetherTheme.secondaryText)
            Spacer(minLength: 8)
            Text(value)
                .foregroundStyle(AetherTheme.primaryText)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.system(size: 11))
        .padding(.vertical, 11)
        .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }
}

private struct HelpSupportView: View {
    @State private var selectedTab: SupportTab = .help

    var body: some View {
        VStack(spacing: 0) {
            Picker("Support", selection: $selectedTab) {
                ForEach(SupportTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).padding(16)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch selectedTab {
                    case .help:
                        supportLink("Documentation & Repository", detail: "Visit the official Aether Editor repository.", symbol: "book",
                                    url: "https://github.com/IamAizen17/Aether_Editor")
                        supportLink("Report a Bug", detail: "Open a GitHub issue with steps to reproduce.", symbol: "ladybug",
                                    url: "https://github.com/IamAizen17/Aether_Editor/issues/new")
                        supportLink("Browse Existing Issues", detail: "Check known issues and support discussions.", symbol: "bubble.left.and.bubble.right",
                                    url: "https://github.com/IamAizen17/Aether_Editor/issues")
                        NavigationLink {
                            DeviceInformationView()
                        } label: {
                            supportCard("Device Information", detail: "Review diagnostics to include in a bug report.", symbol: "iphone")
                        }
                        Text("When reporting a problem, include your device model, iOS version, app version, reproduction steps and relevant screenshots.")
                            .font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText)
                    case .device:
                        NavigationLink {
                            DeviceInformationView()
                        } label: {
                            supportCard("Open Device Information", detail: "Hardware, OS, memory, graphics and application build details.", symbol: "iphone")
                        }
                        supportLink("Create Support Issue", detail: "Attach the relevant device details to a GitHub issue.", symbol: "ladybug",
                                    url: "https://github.com/IamAizen17/Aether_Editor/issues/new")
                    case .donate:
                        VStack(alignment: .leading, spacing: 10) {
                            Image(systemName: "heart").font(.system(size: 28, weight: .light)).foregroundStyle(AetherTheme.accent)
                            Text("Support Aether").font(.system(size: 20, weight: .bold)).foregroundStyle(AetherTheme.primaryText)
                            Text("Aether Editor is independently developed. Official donation options will appear here once a verified support channel is available.")
                                .font(.system(size: 12)).foregroundStyle(AetherTheme.secondaryText)
                            Text("DONATION LINK COMING SOON")
                                .font(.system(size: 9, weight: .bold)).tracking(1.1).foregroundStyle(AetherTheme.accent)
                                .padding(.horizontal, 11).padding(.vertical, 8)
                                .background(AetherTheme.accent.opacity(0.1), in: Capsule())
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(17)
                        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                    }
                }.padding(.horizontal, 16).padding(.bottom, 24)
            }
        }
        .background(AetherTheme.background)
        .navigationTitle("Help & Support").navigationBarTitleDisplayMode(.inline)
    }

    private func supportLink(_ title: String, detail: String, symbol: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            supportCard(title, detail: detail, symbol: symbol)
        }
    }

    private func supportCard(_ title: String, detail: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(AetherTheme.accent)
                .frame(width: 35, height: 35).background(AetherTheme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                Text(detail).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold)).foregroundStyle(AetherTheme.subtleText)
        }
        .padding(14).background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AetherTheme.separator, lineWidth: 1))
    }
}

private struct PatchNotesView: View {
    var body: some View {
        List {
            Section("0.1.0 · Foundation") {
                Label("Initial Aether Editor workspace and project library", systemImage: "checkmark")
                Label("Responsive preview and timeline foundation", systemImage: "checkmark")
                Label("Project persistence and media import foundation", systemImage: "checkmark")
                Label("Composition presets and project defaults", systemImage: "checkmark")
            }
            Section {
                Text("Editing tools, nonlinear timeline editing, effects, and export are still in development.")
                    .font(.footnote).foregroundStyle(AetherTheme.secondaryText)
            }
        }
        .scrollContentBackground(.hidden).background(AetherTheme.background)
        .navigationTitle("Patch Notes").navigationBarTitleDisplayMode(.inline)
    }
}
