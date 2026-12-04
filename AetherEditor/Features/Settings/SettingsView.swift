import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: ProjectStore
    @AppStorage("aether.defaults.aspect") private var aspect = "1:1"
    @AppStorage("aether.defaults.resolution") private var resolution = "1080p"
    @AppStorage("aether.defaults.fps") private var frameRate = 30
    @AppStorage("aether.defaults.background") private var background = "#080B0C"
    @AppStorage("aether.app.language") private var language = "system"
    @State private var showingClearCache = false
    @State private var isStressTesting = false
    @State private var stressResult: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Settings").font(.system(size: 27, weight: .bold, design: .rounded))
                    Text("Configure Aether Editor and your workspace.")
                        .font(.system(size: 12)).foregroundStyle(AetherTheme.secondaryText)
                }

                settingsSection("PROJECT DEFAULTS", subtitle: "Applied to new projects. Existing projects keep their own settings.") {
                    settingRow("Aspect Ratio", detail: "Default composition shape") {
                        Picker("Aspect Ratio", selection: $aspect) {
                            ForEach(["16:9", "9:16", "4:5", "1:1", "4:3", "Custom"], id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden().tint(AetherTheme.accent)
                    }
                    divider
                    settingRow("Resolution", detail: "Up to 4K") {
                        Picker("Resolution", selection: $resolution) {
                            ForEach(["480p", "720p", "1080p", "1440p", "4K"], id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden().tint(AetherTheme.accent)
                    }
                    divider
                    settingRow("Frame Rate", detail: "Up to 120 FPS") {
                        Picker("Frame Rate", selection: $frameRate) {
                            ForEach([24, 25, 30, 48, 50, 60, 90, 120], id: \.self) { Text("\($0) FPS").tag($0) }
                        }
                        .labelsHidden().tint(AetherTheme.accent)
                    }
                    divider
                    settingRow("Background", detail: "Default composition background") {
                        Menu {
                            ForEach(["#080B0C", "#FFFFFF", "#000000", "#202B36", "#163A2B", "#382020"], id: \.self) { value in
                                Button {
                                    background = value
                                } label: {
                                    Label(value, systemImage: background == value ? "checkmark.circle.fill" : "circle.fill")
                                }
                            }
                        } label: {
                            Circle().fill(Color(hex: background)).frame(width: 25, height: 25)
                                .overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 1))
                        }
                    }
                }

                settingsSection("LANGUAGE", subtitle: "Choose the app language preference. Translated interface strings will be added progressively.") {
                    Picker("App Language", selection: $language) {
                        Text("System Default").tag("system")
                        Text("English").tag("en")
                        Text("French").tag("fr")
                        Text("Spanish").tag("es")
                        Text("Portuguese").tag("pt")
                        Text("Arabic").tag("ar")
                        Text("Japanese").tag("ja")
                    }
                    .tint(AetherTheme.accent)
                }

                settingsSection("STORAGE MANAGEMENT", subtitle: "Project media is kept separate from disposable cache data.") {
                    settingRow("Project Storage", detail: "Manifests and imported media") {
                        Text(formattedSize(store.storageSize()))
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AetherTheme.accent)
                    }
                    divider
                    Button { showingClearCache = true } label: {
                        HStack {
                            Label("Clear Cache", systemImage: "trash")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(AetherTheme.secondaryText)
                        }
                        .padding(.vertical, 5)
                    }
                    .confirmationDialog("Clear Aether cache?", isPresented: $showingClearCache, titleVisibility: .visible) {
                        Button("Clear Cache", role: .destructive) { store.clearCache() }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("This removes disposable cached data only. Your projects and imported media are preserved.")
                    }
                }

                settingsSection("DIAGNOSTICS", subtitle: "Run a short local CPU workload to check basic device responsiveness.") {
                    Button {
                        runStressTest()
                    } label: {
                        HStack {
                            Label(isStressTesting ? "Running Stress Test…" : "Run Stress Test", systemImage: "speedometer")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            if isStressTesting { ProgressView().tint(AetherTheme.accent) }
                            else { Image(systemName: "play.fill").foregroundStyle(AetherTheme.accent) }
                        }
                        .padding(.vertical, 5)
                    }
                    .disabled(isStressTesting)
                    if let stressResult {
                        Text(stressResult).font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText)
                    }
                }

                settingsSection("ABOUT & SUPPORT", subtitle: "Release information and ways to get help.") {
                    settingRow("Version", detail: "Aether Editor") {
                        Text("0.1.0").font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(AetherTheme.accent)
                    }
                    divider
                    NavigationLink {
                        PatchNotesView()
                    } label: {
                        Label("Patch Notes", systemImage: "doc.text")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    }
                    .padding(.vertical, 5)
                    divider
                    Link(destination: URL(string: "mailto:support@toxxic.tech?subject=Aether%20Editor%20Support")!) {
                        Label("Contact Support", systemImage: "questionmark.circle")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    }
                    .padding(.vertical, 5)
                    divider
                    Link(destination: URL(string: "https://github.com/IamAizen17/Aether_Editor")!) {
                        Label("Project Repository", systemImage: "chevron.left.forwardslash.chevron.right")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    }
                    .padding(.vertical, 5)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 25)
            .padding(.bottom, 30)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(AetherTheme.background)
    }

    private var divider: some View {
        Rectangle().fill(AetherTheme.separator).frame(height: 1)
    }

    private func settingsSection<Content: View>(_ title: String, subtitle: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 10, weight: .bold)).tracking(1.5).foregroundStyle(AetherTheme.accent)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText)
            }
            VStack(alignment: .leading, spacing: 11, content: content)
                .padding(14)
                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(AetherTheme.separator, lineWidth: 1))
        }
    }

    private func settingRow<Trailing: View>(_ title: String, detail: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
            }
            Spacer(minLength: 8)
            trailing()
        }
    }

    private func formattedSize(_ bytes: Int64) -> String {
        if bytes < 1_048_576 { return "\(bytes / 1_024) KB" }
        return String(format: "%.1f MB", Double(bytes) / 1_048_576)
    }

    private func runStressTest() {
        isStressTesting = true
        stressResult = nil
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
                stressResult = String(format: "Completed local CPU workload in %.2f seconds. This is a basic responsiveness check, not a hardware benchmark.", elapsed)
                isStressTesting = false
            }
        }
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
                    .font(.footnote)
                    .foregroundStyle(AetherTheme.secondaryText)
            }
        }
        .scrollContentBackground(.hidden)
        .background(AetherTheme.background)
        .navigationTitle("Patch Notes")
        .navigationBarTitleDisplayMode(.inline)
    }
}
