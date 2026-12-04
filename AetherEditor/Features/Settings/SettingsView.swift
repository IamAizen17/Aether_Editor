import SwiftUI
import UIKit
import Metal
import Darwin

private enum SupportTab: String, CaseIterable {
    case help = "Help"
    case device = "Device Info"
    case donate = "Donate"
}

struct SettingsView: View {
    @EnvironmentObject private var store: ProjectStore
    @AppStorage("aether.defaults.aspect") private var aspect = "1:1"
    @AppStorage("aether.defaults.resolution") private var resolution = "1080p"
    @AppStorage("aether.defaults.fps") private var frameRate = 30
    @AppStorage("aether.defaults.background") private var background = "#080B0C"
    @AppStorage("aether.app.language") private var language = "system"
    @AppStorage("aether.appearance.theme") private var appearanceTheme = "Aether Default"
    @AppStorage("aether.appearance.customAccent") private var customAccent = "#57E894"
    @AppStorage("aether.appearance.customBackground") private var customBackground = "#080B0C"
    @AppStorage("aether.theme") private var theme = "Aether Default"
    @AppStorage("aether.theme.background") private var customThemeBackground = "#080B0C"
    @AppStorage("aether.theme.surface") private var customThemeSurface = "#131719"
    @AppStorage("aether.theme.elevated") private var customThemeElevated = "#1B2022"
    @AppStorage("aether.theme.accent") private var customThemeAccent = "#57E99A"
    @State private var showingClearCache = false
    @State private var showingSupport = false
    @State private var isRunningCPU = false
    @State private var isRunningGPU = false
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

                section("WORKSPACE", "Defaults used when creating a new composition.") {
                    settingRow("Aspect Ratio", detail: "Default composition shape") {
                        Picker("Aspect Ratio", selection: $aspect) {
                            ForEach(["16:9", "9:16", "4:5", "1:1", "4:3", "Custom"], id: \.self) { Text($0).tag($0) }
                        }.labelsHidden().tint(AetherTheme.accent)
                    }
                    divider
                    settingRow("Resolution", detail: "Maximum default output size") {
                        Picker("Resolution", selection: $resolution) {
                            ForEach(["480p", "720p", "1080p", "1440p", "4K"], id: \.self) { Text($0).tag($0) }
                        }.labelsHidden().tint(AetherTheme.accent)
                    }
                    divider
                    settingRow("Frame Rate", detail: "Default composition frame rate") {
                        Picker("Frame Rate", selection: $frameRate) {
                            ForEach([24, 25, 30, 48, 50, 60, 90, 120], id: \.self) { Text("\($0) FPS").tag($0) }
                        }.labelsHidden().tint(AetherTheme.accent)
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
                                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(AetherTheme.secondaryText)
                                }
                            }
                        }
                        AetherColorPicker(title: "Custom background", hex: $background)
                    }
                }

                section("APPEARANCE", "Choose the workspace appearance and interface colours.") {
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(["Aether Default", "White Theme", "Dark Theme (OLED)", "Eye Protection", "Custom"], id: \.self) { option in
                            Button { theme = option } label: {
                                HStack(spacing: 12) {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(themeSwatch(option))
                                        .frame(width: 42, height: 32)
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(AetherTheme.separator, lineWidth: 1))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(option).font(.system(size: 12, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                                        Text(themeDescription(option)).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                                    }
                                    Spacer()
                                    if theme == option { Image(systemName: "checkmark.circle.fill").foregroundStyle(AetherTheme.accent) }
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
                }

                section("PREFERENCES", "Application-level display preferences.") {
                    Picker("App Language", selection: $language) {
                        Text("System Default").tag("system")
                        Text("English").tag("en")
                        Text("French").tag("fr")
                        Text("Spanish").tag("es")
                        Text("Portuguese").tag("pt")
                        Text("Arabic").tag("ar")
                        Text("Japanese").tag("ja")
                    }.tint(AetherTheme.accent)
                }


                section("THEMES", "Choose the workspace appearance. Dark Theme uses a true-black base for OLED displays.") {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
                        ForEach(["Aether Default", "White Theme", "Dark Theme", "Eye Protection", "Custom"], id: \.self) { theme in
                            Button { appearanceTheme = theme } label: {
                                VStack(alignment: .leading, spacing: 9) {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(theme == "White Theme" ? Color.white : theme == "Dark Theme" ? Color.black : theme == "Eye Protection" ? Color(red: 0.2, green: 0.18, blue: 0.13) : Color(red: 0.06, green: 0.08, blue: 0.08))
                                            .frame(width: 22, height: 22)
                                            .overlay(Circle().stroke(AetherTheme.secondaryText.opacity(0.35), lineWidth: 1))
                                        Capsule()
                                            .fill(theme == "White Theme" ? Color(red: 0.05, green: 0.48, blue: 0.29) : theme == "Eye Protection" ? Color.orange : theme == "Custom" ? Color(hex: customAccent) : Color(red: 0.34, green: 0.91, blue: 0.58))
                                            .frame(width: 28, height: 6)
                                        Spacer()
                                        if appearanceTheme == theme { Image(systemName: "checkmark.circle.fill").foregroundStyle(AetherTheme.accent) }
                                    }
                                    Text(theme).font(.system(size: 11, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                                    Text(theme == "Dark Theme" ? "OLED black" : theme == "Eye Protection" ? "Warm, softer contrast" : theme == "White Theme" ? "Bright workspace" : theme == "Custom" ? "Your own UI colours" : "Original Aether palette")
                                        .font(.system(size: 9)).foregroundStyle(AetherTheme.secondaryText)
                                }
                                .padding(11)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(AetherTheme.elevated.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(appearanceTheme == theme ? AetherTheme.accent : AetherTheme.separator, lineWidth: appearanceTheme == theme ? 1.5 : 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if appearanceTheme == "Custom" {
                        AetherColorPicker(title: "Interface accent", hex: $customAccent)
                        AetherColorPicker(title: "Interface background", hex: $customBackground)
                        Text("Custom colours apply to the main interface surfaces and accent elements.")
                            .font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                    }
                }

                section("STORAGE", "Project files and disposable cache are stored separately.") {
                    settingRow("Project Storage", detail: "Manifests and imported media") {
                        Text(formattedSize(store.storageSize()))
                            .font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(AetherTheme.accent)
                    }
                    divider
                    Button { showingClearCache = true } label: {
                        actionRow("Clear Cache", detail: "Remove temporary cached data", symbol: "trash")
                    }
                    .confirmationDialog("Clear Aether cache?", isPresented: $showingClearCache, titleVisibility: .visible) {
                        Button("Clear Cache", role: .destructive) { store.clearCache() }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Only disposable cache data is removed. Projects and imported media are preserved.")
                    }
                }

                section("DEVICE DIAGNOSTICS", "Run separate CPU and Metal GPU workloads on this device.") {
                    diagnosticRow("Run CPU Test", detail: "Measure a local processor workload", symbol: "cpu",
                                  running: isRunningCPU, result: cpuResult) { runCPUTest() }
                    divider
                    diagnosticRow("Run GPU Test", detail: "Execute a Metal compute workload", symbol: "square.3.layers.3d",
                                  running: isRunningGPU, result: gpuResult) { runGPUTest() }
                    Text("These are lightweight diagnostics, not certified performance, thermal or stability benchmarks.")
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
        default: return Color(hex: "#080B0C")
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
            .buttonStyle(.plain).disabled(running || isRunningCPU || isRunningGPU)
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
            let start = Date()
            var value = 0.123456789
            while Date().timeIntervalSince(start) < 1.5 {
                for index in 1...12_000 {
                    value = (value + Double(index) * 0.000001).truncatingRemainder(dividingBy: 97.0)
                    value = sqrt(abs(value) + 1.0)
                }
            }
            let elapsed = Date().timeIntervalSince(start)
            await MainActor.run {
                cpuResult = String(format: "CPU workload completed in %.2f seconds.", elapsed)
                isRunningCPU = false
            }
        }
    }

    private func runGPUTest() {
        isRunningGPU = true
        gpuResult = nil
        Task.detached(priority: .userInitiated) {
            let result = Self.performMetalTest()
            await MainActor.run {
                gpuResult = result
                isRunningGPU = false
            }
        }
    }

    nonisolated private static func performMetalTest() -> String {
        guard let device = MTLCreateSystemDefaultDevice() else {
            return "GPU test unavailable: no Metal device is exposed by this hardware."
        }
        let shader = """
        #include <metal_stdlib>
        using namespace metal;
        kernel void aetherCompute(device float *values [[buffer(0)]], uint index [[thread_position_in_grid]]) {
            float value = values[index];
            for (uint iteration = 0; iteration < 256; ++iteration) {
                value = sqrt(abs(value) + 1.0001f);
                value = fmod(value * 1.61803f + 0.1234f, 17.0f);
            }
            values[index] = value;
        }
        """
        do {
            let library = try device.makeLibrary(source: shader, options: nil)
            guard let function = library.makeFunction(name: "aetherCompute") else { return "GPU test failed: compute kernel unavailable." }
            let pipeline = try device.makeComputePipelineState(function: function)
            let count = 65_536
            guard let buffer = device.makeBuffer(length: count * MemoryLayout<Float>.size, options: .storageModeShared),
                  let queue = device.makeCommandQueue(),
                  let commandBuffer = queue.makeCommandBuffer(),
                  let encoder = commandBuffer.makeComputeCommandEncoder() else {
                return "GPU test failed: Metal resources could not be allocated."
            }
            let values = buffer.contents().bindMemory(to: Float.self, capacity: count)
            for index in 0..<count { values[index] = Float(index % 97) * 0.01 + 0.5 }
            encoder.setComputePipelineState(pipeline)
            encoder.setBuffer(buffer, offset: 0, index: 0)
            let threads = min(pipeline.maxTotalThreadsPerThreadgroup, 256)
            encoder.dispatchThreads(MTLSize(width: count, height: 1, depth: 1),
                                    threadsPerThreadgroup: MTLSize(width: threads, height: 1, depth: 1))
            encoder.endEncoding()
            let start = Date()
            commandBuffer.commit()
            commandBuffer.waitUntilCompleted()
            let elapsed = Date().timeIntervalSince(start)
            if let error = commandBuffer.error { return "GPU test failed: \(error.localizedDescription)" }
            return String(format: "Metal compute completed in %.3f seconds on %@.", elapsed, device.name)
        } catch {
            return "GPU test unavailable: \(error.localizedDescription)"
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
