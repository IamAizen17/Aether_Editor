import SwiftUI

enum EditorTool: String, CaseIterable, Identifiable {
    case select, shape, media, audio, text, elements, effects
    var id: String { rawValue }
    var title: String {
        switch self {
        case .select: return "Select"
        case .shape: return "Shape"
        case .media: return "Media"
        case .audio: return "Audio"
        case .text: return "Text"
        case .elements: return "Elements"
        case .effects: return "More"
        }
    }
    var symbol: String {
        switch self {
        case .select: return "cursorarrow"
        case .shape: return "square.on.circle"
        case .media: return "photo.on.rectangle"
        case .audio: return "waveform"
        case .text: return "textformat"
        case .elements: return "square.grid.2x2"
        case .effects: return "ellipsis"
        }
    }
}

struct EditorToolDock: View {
    @Binding var selection: EditorTool
    let onImportMedia: () -> Void
    let onImportPhotosAction: () -> Void
    let onImportPhotos: () -> Void
    let onImportAudio: () -> Void
    let onMore: () -> Void
    let onSelectTool: (EditorTool) -> Void
    private let tools: [EditorTool] = [.shape, .media, .audio, .text, .elements, .effects]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(tools) { tool in
                if tool == .media {
                    Menu {
                        Button { selection = .media; onImportPhotosAction() } label: { Label("Import from Photos", systemImage: "photo.on.rectangle") }
                        Button { selection = .media; onImportMedia() } label: { Label("Import from Files", systemImage: "folder") }
                    } label: {
                        toolButton(tool)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Import Media")
                } else {
                    Button {
                        selection = tool
                        switch tool {
                        case .audio: onImportAudio()
                        case .effects: onMore()
                        default: onSelectTool(tool)
                        }
                    } label: {
                        toolButton(tool)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tool.title)
                }
            }
        }
        .padding(.horizontal, 5).padding(.top, 4)
        .background(AetherTheme.surface)
        .overlay(alignment: .top) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }

    private func toolButton(_ tool: EditorTool) -> some View {
        VStack(spacing: 5) {
            Image(systemName: tool.symbol).font(.system(size: 17, weight: .medium))
            Text(tool.title).font(.system(size: 9, weight: .semibold))
        }
        .foregroundStyle(selection == tool ? AetherTheme.accent : AetherTheme.secondaryText)
        .frame(maxWidth: .infinity).frame(height: 58).contentShape(Rectangle())
    }
}
