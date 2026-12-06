import SwiftUI
import UniformTypeIdentifiers

private enum PacksHubTab: String, CaseIterable {
    case effects = "Metal Shaders"
    case presets = "Layer Presets"
}

struct PacksPresetsView: View {
    @State private var selectedTab: PacksHubTab = .effects
    @State private var packages: [EffectPackageManifest] = []
    @State private var presets: [TimelineLayerPreset] = []
    @State private var isLoading = true
    @State private var isImporting = false
    @State private var showingImporter = false
    @State private var alertMessage: String?

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Your creative toolkit")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(AetherTheme.primaryText)
                    Text("Installed effects and reusable layer setups.")
                        .font(.system(size: 12))
                        .foregroundStyle(AetherTheme.secondaryText)
                }

                HStack(spacing: 4) {
                    ForEach(PacksHubTab.allCases, id: \.self) { tab in
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) { selectedTab = tab }
                        } label: {
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(selectedTab == tab ? AetherTheme.primaryText : AetherTheme.secondaryText)
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(
                                    selectedTab == tab ? AetherTheme.control : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))

                Button {
                    showingImporter = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: selectedTab == .effects ? "square.and.arrow.down" : "plus")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(AetherTheme.accent)
                            .frame(width: 34, height: 34)
                            .background(AetherTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(selectedTab == .effects ? "Import .aethereffect pack" : "Import a layer preset")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AetherTheme.primaryText)
                            Text(selectedTab == .effects ? "Install a validated Metal shader package" : "Preset files can be added from the preset library")
                                .font(.system(size: 10))
                                .foregroundStyle(AetherTheme.secondaryText)
                        }
                        Spacer()
                        Image(systemName: "arrow.down.to.line")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AetherTheme.secondaryText)
                    }
                    .padding(.horizontal, 13)
                    .frame(height: 60)
                    .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                            .foregroundStyle(AetherTheme.separator)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isImporting)

                if isLoading || isImporting {
                    HStack(spacing: 9) {
                        ProgressView().tint(AetherTheme.accent)
                        Text(isImporting ? "Installing package…" : "Loading library…")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(AetherTheme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else if selectedTab == .effects {
                    effectLibrary
                } else {
                    presetLibrary
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 28)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(AetherTheme.background)
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: selectedTab == .effects ? [.folder] : [.data],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                if selectedTab == .effects {
                    installPackages(urls)
                } else {
                    alertMessage = "Layer preset import is not available from external files yet. Saved presets created in the editor are listed here."
                }
            case .failure(let error):
                alertMessage = "Import failed: \(error.localizedDescription)"
            }
        }
        .alert("Aether Studio", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
        .task {
            await reloadLibrary()
        }
    }

    @ViewBuilder
    private var effectLibrary: some View {
        if packages.isEmpty {
            emptyState(
                symbol: "sparkles.rectangle.stack",
                title: "No effect packs installed",
                detail: "Bundled and imported .aethereffect packages will appear here."
            )
        } else {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(packages, id: \.id) { manifest in
                    VStack(alignment: .leading, spacing: 9) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(
                                    LinearGradient(
                                        colors: [AetherTheme.accent.opacity(0.18), AetherTheme.control],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                            Image(systemName: effectSymbol(for: manifest.category))
                                .font(.system(size: 25, weight: .light))
                                .foregroundStyle(AetherTheme.accent)
                        }
                        .frame(height: 68)

                        Text(manifest.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                            .lineLimit(1)
                        Text(manifest.category)
                            .font(.system(size: 10))
                            .foregroundStyle(AetherTheme.secondaryText)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            Text("ABI v\(manifest.shaderContractVersion)")
                            Spacer(minLength: 0)
                            Text("v\(manifest.version)")
                        }
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(AetherTheme.accent)
                    }
                    .padding(10)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(AetherTheme.separator, lineWidth: 1))
                }
            }
        }
    }

    @ViewBuilder
    private var presetLibrary: some View {
        if presets.isEmpty {
            emptyState(
                symbol: "square.grid.2x2",
                title: "No saved layer presets",
                detail: "Save a layer from the editor to reuse its transform, appearance and effects."
            )
        } else {
            LazyVStack(spacing: 9) {
                ForEach(presets) { preset in
                    HStack(spacing: 12) {
                        Image(systemName: "square.stack.3d.up")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(AetherTheme.accent)
                            .frame(width: 42, height: 42)
                            .background(AetherTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(preset.name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AetherTheme.primaryText)
                            Text("\((preset.effects ?? []).count + (preset.packageEffects ?? []).count) effects · \(preset.createdAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(.system(size: 10))
                                .foregroundStyle(AetherTheme.secondaryText)
                        }
                        Spacer()
                        Menu {
                            Button(role: .destructive) {
                                deletePreset(preset)
                            } label: {
                                Label("Delete Preset", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .foregroundStyle(AetherTheme.secondaryText)
                                .frame(width: 34, height: 34)
                        }
                    }
                    .padding(11)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherTheme.separator, lineWidth: 1))
                }
            }
        }
    }

    private func emptyState(symbol: String, title: String, detail: String) -> some View {
        VStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(AetherTheme.accent)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AetherTheme.primaryText)
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(AetherTheme.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 38)
        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 14))
    }

    private func effectSymbol(for category: String) -> String {
        let value = category.lowercased()
        if value.contains("blur") { return "camera.filters" }
        if value.contains("color") { return "circle.lefthalf.filled" }
        if value.contains("light") || value.contains("glow") { return "sun.max" }
        return "slider.horizontal.3"
    }

    @MainActor
    private func reloadLibrary() async {
        isLoading = true
        let loaded = await Task.detached(priority: .utility) {
            let installed = (try? EffectPackageService().installedPackages().map(\.manifest)) ?? []
            let saved = (try? LayerPresetStore().load()) ?? []
            return (installed, saved)
        }.value
        packages = loaded.0
        presets = loaded.1
        isLoading = false
    }

    @MainActor
    private func installPackages(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        isImporting = true
        Task {
            do {
                let installed = try await Task.detached(priority: .userInitiated) {
                    try urls.map { url -> EffectPackageManifest in
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        return try EffectPackageService().install(at: url).manifest
                    }
                }.value
                await reloadLibrary()
                alertMessage = "Installed \(installed.count) effect package\(installed.count == 1 ? "" : "s")."
            } catch {
                alertMessage = "Package installation failed: \(error.localizedDescription)"
            }
            isImporting = false
        }
    }

    @MainActor
    private func deletePreset(_ preset: TimelineLayerPreset) {
        Task {
            do {
                try await Task.detached(priority: .utility) {
                    try LayerPresetStore().delete(preset.id)
                }.value
                await reloadLibrary()
            } catch {
                alertMessage = "Could not delete preset: \(error.localizedDescription)"
            }
        }
    }
}
