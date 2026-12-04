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
        case .shape: return "shapes"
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
    let onImportAudio: () -> Void
    let onMore: () -> Void
    let onSelectTool: (EditorTool) -> Void
    private let tools: [EditorTool] = [.shape, .media, .audio, .text, .elements, .effects]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(tools) { tool in
                Button {
                    selection = tool
                    switch tool {
                    case .media: onImportMedia()
                    case .audio: onImportAudio()
                    case .effects: onMore()
                    default: onSelectTool(tool)
                    }
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: tool.symbol).font(.system(size: 17, weight: .medium))
                        Text(tool.title).font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(selection == tool ? AetherTheme.accent : AetherTheme.secondaryText)
                    .frame(maxWidth: .infinity).frame(height: 58).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(tool.title)
            }
        }
        .padding(.horizontal, 5).padding(.top, 4)
        .background(AetherTheme.surface)
        .overlay(alignment: .top) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }
    }
}
