import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject private var store: ProjectStore
    let onCreate: () -> Void
    let onOpen: (EditorProject) -> Void

    private var recentProjects: [EditorProject] {
        Array(store.projects.sorted { $0.modifiedAt > $1.modifiedAt }.prefix(3))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 25) {
                HStack {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 7) {
                            Image(systemName: "circle.grid.3x3.fill").foregroundStyle(AetherTheme.accent)
                            Text("AETHER EDITOR")
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .tracking(2.2)
                                .foregroundStyle(AetherTheme.accent)
                        }
                        Text("Make something\ngreat.")
                            .font(.system(size: 31, weight: .bold, design: .rounded))
                            .foregroundStyle(AetherTheme.primaryText)
                        Text("Your creative space, ready when you are.")
                            .font(.system(size: 13))
                            .foregroundStyle(AetherTheme.secondaryText)
                    }
                    Spacer()
                    Image(systemName: "sparkles")
                        .font(.system(size: 27, weight: .ultraLight))
                        .foregroundStyle(AetherTheme.accent.opacity(0.8))
                }

                Button(action: onCreate) {
                    HStack(spacing: 14) {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .bold))
                            .frame(width: 48, height: 48)
                            .background(AetherTheme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 15))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("New Project").font(.system(size: 16, weight: .semibold))
                            Text("Start with a fresh composition").font(.system(size: 12)).foregroundStyle(AetherTheme.secondaryText)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right").foregroundStyle(AetherTheme.accent)
                    }
                    .foregroundStyle(AetherTheme.primaryText)
                    .padding(17)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(AetherTheme.separator, lineWidth: 1))
                }
                .buttonStyle(.plain)

                HStack {
                    Text("RECENT PROJECTS")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.7)
                        .foregroundStyle(AetherTheme.secondaryText)
                    Spacer()
                    Text("LATEST 3")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(AetherTheme.subtleText)
                }

                if recentProjects.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "rectangle.stack.badge.plus")
                            .font(.system(size: 31, weight: .ultraLight))
                            .foregroundStyle(AetherTheme.accent)
                        Text("Make your first project")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                        Text("Your latest work will show up here.")
                            .font(.system(size: 12))
                            .foregroundStyle(AetherTheme.secondaryText)
                        Button(action: onCreate) {
                            Text("Create your first project")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(AetherTheme.background)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 11)
                                .background(AetherTheme.accent, in: Capsule())
                        }
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 20))
                } else {
                    VStack(spacing: 10) {
                        ForEach(recentProjects) { project in
                            Button { onOpen(project) } label: {
                                HomeProjectRow(project: project)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if let error = store.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 25)
            .padding(.bottom, 25)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(AetherTheme.background)
    }
}

private struct HomeProjectRow: View {
    let project: EditorProject

    private func relativeLabel(referenceDate: Date) -> String {
        let seconds = max(0, Int(referenceDate.timeIntervalSince(project.modifiedAt)))
        if seconds < 60 { return "just now" }
        if seconds < 3_600 { return "\(seconds / 60) min ago" }
        if seconds < 86_400 { return "\(seconds / 3_600) hr ago" }
        if seconds < 604_800 { return "\(seconds / 86_400) day ago" }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: project.modifiedAt)
    }

    var body: some View {
        HStack(spacing: 13) {
            ProjectThumbnail(project: project, height: 62)
                .frame(width: 76)
            VStack(alignment: .leading, spacing: 5) {
                Text(project.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(AetherTheme.primaryText)
                    .lineLimit(1)
                Text("\(project.aspectRatioLabel)  ·  \(project.width) × \(project.height)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(AetherTheme.secondaryText)
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    Text(relativeLabel(referenceDate: context.date))
                        .font(.system(size: 10))
                        .foregroundStyle(AetherTheme.subtleText)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AetherTheme.secondaryText)
        }
        .padding(10)
        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(AetherTheme.separator, lineWidth: 1))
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
