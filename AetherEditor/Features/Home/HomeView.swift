import SwiftUI
import UIKit

private struct QuickAspectPreset: Identifiable {
    let title: String
    let width: Int
    let height: Int
    var id: String { title }
}

struct HomeView: View {
    @EnvironmentObject private var store: ProjectStore
    @AppStorage("aether.defaults.resolution") private var defaultResolution = "1080p"
    @AppStorage("aether.defaults.fps") private var defaultFPS = 30
    @AppStorage("aether.defaults.background") private var defaultBackground = "#111113"

    let onCreate: () -> Void
    let onOpen: (EditorProject) -> Void
    let onOpenPacks: () -> Void

    @State private var installedPacks: [EffectPackageManifest] = []

    private let quickAspects = [
        QuickAspectPreset(title: "9:16", width: 9, height: 16),
        QuickAspectPreset(title: "16:9", width: 16, height: 9),
        QuickAspectPreset(title: "1:1", width: 1, height: 1),
        QuickAspectPreset(title: "4:5", width: 4, height: 5)
    ]

    private var recentProjects: [EditorProject] {
        Array(store.projects.sorted { $0.modifiedAt > $1.modifiedAt }.prefix(3))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Make something\nworth watching.")
                        .font(.system(size: 29, weight: .bold, design: .rounded))
                        .foregroundStyle(AetherTheme.primaryText)
                    Text("Your next composition starts here.")
                        .font(.system(size: 12))
                        .foregroundStyle(AetherTheme.secondaryText)
                }
                .padding(.top, 18)

                quickStartSection

                recentProjectsSection

                installedPacksSection

                if let error = store.lastError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: "#F59E0B"))
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(AetherTheme.background)
        .task {
            let loaded = await Task.detached(priority: .utility) {
                (try? EffectPackageService().installedPackages().map(\.manifest)) ?? []
            }.value
            installedPacks = loaded
        }
    }

    private var quickStartSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            sectionHeader("QUICK START", subtitle: "Start with a format")
            HStack(spacing: 9) {
                ForEach(quickAspects) { preset in
                    Button {
                        createQuickProject(preset)
                    } label: {
                        VStack(spacing: 8) {
                            QuickAspectPreview(width: preset.width, height: preset.height)
                                .frame(width: 34, height: 35)
                            Text(preset.title)
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(AetherTheme.primaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 76)
                        .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherTheme.separator, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Create \(preset.title) project")
                }
            }

            Button(action: onCreate) {
                HStack(spacing: 10) {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(AetherTheme.accentInk)
                        .frame(width: 34, height: 34)
                        .background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Custom composition")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                        Text("Choose dimensions, frame rate and background")
                            .font(.system(size: 10))
                            .foregroundStyle(AetherTheme.secondaryText)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AetherTheme.accent)
                }
                .padding(11)
                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherTheme.separator, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var recentProjectsSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            sectionHeader("CONTINUE EDITING", subtitle: recentProjects.isEmpty ? "Your recent projects will appear here" : "Latest projects")

            if recentProjects.isEmpty {
                VStack(spacing: 9) {
                    Image(systemName: "rectangle.stack.badge.plus")
                        .font(.system(size: 27, weight: .light))
                        .foregroundStyle(AetherTheme.accent)
                    Text("Your studio is ready")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AetherTheme.primaryText)
                    Text("Create a composition to start building your first edit.")
                        .font(.system(size: 11))
                        .foregroundStyle(AetherTheme.secondaryText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 240)
                    Button("Create project", action: onCreate)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AetherTheme.accentInk)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(AetherTheme.accent, in: Capsule())
                        .padding(.top, 3)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 26)
                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(AetherTheme.separator, lineWidth: 1))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(recentProjects) { project in
                            Button {
                                onOpen(project)
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    ProjectThumbnail(project: project, height: 108)
                                        .frame(width: 220)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(project.name)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(AetherTheme.primaryText)
                                            .lineLimit(1)
                                        HStack(spacing: 5) {
                                            Text("\(project.width)×\(project.height)")
                                            Text("·")
                                            Text("\(project.frameRate) fps")
                                            Spacer(minLength: 2)
                                            Text(String(format: "%.1fs", max(project.duration, 0)))
                                                .monospacedDigit()
                                        }
                                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                                        .foregroundStyle(AetherTheme.secondaryText)
                                        TimelineView(.periodic(from: .now, by: 60)) { context in
                                            Text(relativeLabel(for: project, at: context.date))
                                                .font(.system(size: 9))
                                                .foregroundStyle(AetherTheme.subtleText)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 2)
                                }
                                .padding(9)
                                .frame(width: 240)
                                .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(AetherTheme.separator, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    store.duplicate(project)
                                } label: {
                                    Label("Duplicate Project", systemImage: "plus.square.on.square")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var installedPacksSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("INSTALLED PACKS")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.4)
                        .foregroundStyle(AetherTheme.secondaryText)
                    Text("Metal effects ready for your layers")
                        .font(.system(size: 11))
                        .foregroundStyle(AetherTheme.subtleText)
                }
                Spacer()
                Button("Browse") { onOpenPacks() }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(AetherTheme.accent)
            }

            if installedPacks.isEmpty {
                Button(action: onOpenPacks) {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles.rectangle.stack")
                            .font(.system(size: 19))
                            .foregroundStyle(AetherTheme.accent)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Open Packs & Presets")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AetherTheme.primaryText)
                            Text("Browse installed shaders and saved layer presets")
                                .font(.system(size: 10))
                                .foregroundStyle(AetherTheme.secondaryText)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AetherTheme.secondaryText)
                    }
                    .padding(13)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherTheme.separator, lineWidth: 1))
                }
                .buttonStyle(.plain)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
                    ForEach(Array(installedPacks.prefix(4)), id: \.id) { pack in
                        Button(action: onOpenPacks) {
                            HStack(spacing: 9) {
                                Image(systemName: effectSymbol(for: pack.category))
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundStyle(AetherTheme.accent)
                                    .frame(width: 32, height: 32)
                                    .background(AetherTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(pack.name)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(AetherTheme.primaryText)
                                        .lineLimit(1)
                                    Text("ABI v\(pack.shaderContractVersion) · v\(pack.version)")
                                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                                        .foregroundStyle(AetherTheme.secondaryText)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(9)
                            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                            .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 11))
                            .overlay(RoundedRectangle(cornerRadius: 11).stroke(AetherTheme.separator, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func sectionHeader(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(AetherTheme.secondaryText)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(AetherTheme.subtleText)
        }
    }

    private func createQuickProject(_ preset: QuickAspectPreset) {
        let shortSide: Int
        switch defaultResolution {
        case "480p": shortSide = 480
        case "720p": shortSide = 720
        case "1440p", "2K": shortSide = 1440
        case "4K": shortSide = 2160
        default: shortSide = 1080
        }
        let dimensions: (Int, Int)
        if preset.width >= preset.height {
            dimensions = (Int((Double(shortSide) * Double(preset.width) / Double(preset.height)).rounded()), shortSide)
        } else {
            dimensions = (shortSide, Int((Double(shortSide) * Double(preset.height) / Double(preset.width)).rounded()))
        }
        guard let project = store.createProject(
            name: "New Project",
            width: dimensions.0,
            height: dimensions.1,
            frameRate: defaultFPS,
            backgroundHex: defaultBackground,
            aspectPreset: preset.title
        ) else { return }
        onOpen(project)
    }

    private func relativeLabel(for project: EditorProject, at date: Date) -> String {
        let seconds = max(0, Int(date.timeIntervalSince(project.modifiedAt)))
        if seconds < 60 { return "just now" }
        if seconds < 3_600 { return "\(seconds / 60) min ago" }
        if seconds < 86_400 { return "\(seconds / 3_600) hr ago" }
        if seconds < 604_800 { return "\(seconds / 86_400) day ago" }
        return project.modifiedAt.formatted(date: .abbreviated, time: .omitted)
    }

    private func effectSymbol(for category: String) -> String {
        let value = category.lowercased()
        if value.contains("blur") { return "camera.filters" }
        if value.contains("color") { return "circle.lefthalf.filled" }
        if value.contains("light") || value.contains("glow") { return "sun.max" }
        return "slider.horizontal.3"
    }
}

private struct QuickAspectPreview: View {
    let width: Int
    let height: Int

    var body: some View {
        GeometryReader { geometry in
            let ratio = CGFloat(width) / CGFloat(max(height, 1))
            let frameWidth = ratio >= 1 ? geometry.size.width : geometry.size.height * ratio
            let frameHeight = ratio >= 1 ? geometry.size.width / ratio : geometry.size.height
            RoundedRectangle(cornerRadius: 4)
                .fill(AetherTheme.accent.opacity(0.10))
                .frame(width: min(frameWidth, geometry.size.width), height: min(frameHeight, geometry.size.height))
                .overlay {
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(AetherTheme.accent, lineWidth: 1.3)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct HomeProjectRow: View {
    let project: EditorProject

    var body: some View {
        HStack(spacing: 12) {
            ProjectThumbnail(project: project, height: 68)
                .frame(width: 68)
            VStack(alignment: .leading, spacing: 5) {
                Text(project.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AetherTheme.primaryText)
                    .lineLimit(1)
                Text("\(project.aspectRatioLabel) · \(project.width) × \(project.height)")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(AetherTheme.secondaryText)
                Text("\(project.frameRate) fps · \(String(format: "%.1fs", max(project.duration, 0)))")
                    .font(.system(size: 9))
                    .foregroundStyle(AetherTheme.subtleText)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(AetherTheme.secondaryText)
        }
        .padding(9)
        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherTheme.separator, lineWidth: 1))
    }
}

struct ProjectThumbnail: View {
    let project: EditorProject
    var height: CGFloat = 104
    @State private var thumbnail: UIImage?

    private var thumbnailAssetID: UUID? {
        project.media.first(where: { $0.kind == .image || $0.kind == .video })?.id
    }

    var body: some View {
        ZStack {
            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
            } else {
                Color(hex: project.backgroundHex)
                Image(systemName: "play.rectangle")
                    .font(.system(size: 18, weight: .ultraLight))
                    .foregroundStyle(AetherTheme.accent.opacity(0.75))
            }
            RoundedRectangle(cornerRadius: 5)
                .stroke(AetherTheme.accent.opacity(0.55), lineWidth: 1)
                .padding(10)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(AetherTheme.separator, lineWidth: 1))
        .task(id: thumbnailAssetID) {
            thumbnail = nil
            guard thumbnailAssetID != nil,
                  let data = await ProjectThumbnailService().thumbnailData(for: project),
                  !Task.isCancelled else { return }
            thumbnail = UIImage(data: data)
        }
    }
}
