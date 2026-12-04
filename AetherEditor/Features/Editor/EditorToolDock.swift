import SwiftUI

enum EditorTool: String, CaseIterable, Identifiable {
    case select, transform, media, audio, effects, text

    var id: String { rawValue }
    var title: String {
        switch self {
        case .select: return "Select"
        case .transform: return "Transform"
        case .media: return "Media"
        case .audio: return "Audio"
        case .effects: return "Effects"
        case .text: return "Text"
        }
    }
    var symbol: String {
        switch self {
        case .select: return "cursorarrow"
        case .transform: return "move.3d"
        case .media: return "photo.on.rectangle"
        case .audio: return "waveform"
        case .effects: return "slider.horizontal.3"
        case .text: return "textformat"
        }
    }
}

struct EditorToolDock: View {
    @Binding var selection: EditorTool
    let onImport: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(EditorTool.allCases) { tool in
                Button {
                    if tool == .media {
                        onImport()
                    } else {
                        selection = tool
                    }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: tool.symbol)
                            .font(.system(size: 17, weight: selection == tool ? .semibold : .regular))
                        Text(tool.title)
                            .font(.system(size: 9, weight: selection == tool ? .bold : .medium))
                    }
                    .foregroundStyle(selection == tool ? AetherTheme.accent : AetherTheme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 62)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tool.title)
                .accessibilityAddTraits(selection == tool ? .isSelected : [])
            }
        }
        .padding(.horizontal, 5)
        .padding(.top, 5)
        .background(AetherTheme.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(AetherTheme.separator).frame(height: 1)
        }
    }
}
