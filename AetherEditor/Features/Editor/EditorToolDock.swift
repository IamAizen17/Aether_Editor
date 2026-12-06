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
        case .elements: return "square.3.layers.3d"
        case .effects: return "ellipsis"
        }
    }
}

private enum AddLayerCategory: String, CaseIterable, Identifiable {
    case shape = "Shape"
    case media = "Media"
    case audio = "Audio"
    case elements = "Elements"
    case text = "Text"
    case more = "More"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .shape: return "square.on.circle"
        case .media: return "photo.on.rectangle"
        case .audio: return "waveform"
        case .elements: return "square.3.layers.3d"
        case .text: return "textformat"
        case .more: return "ellipsis"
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

    @State private var showingAddLayer = false

    var body: some View {
        Button {
            showingAddLayer = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(AetherTheme.accentInk)
                .frame(width: 52, height: 52)
                .background(AetherTheme.accent, in: Circle())
                .overlay(Circle().stroke(AetherTheme.background, lineWidth: 3))
                .shadow(color: AetherTheme.accent.opacity(0.22), radius: 12, y: 3)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add layer")
        .sheet(isPresented: $showingAddLayer) {
            AddLayerSheet(
                selection: $selection,
                onImportMedia: onImportMedia,
                onImportPhotos: onImportPhotosAction,
                onImportAudio: onImportAudio,
                onMore: onMore,
                onSelectTool: onSelectTool
            )
            .presentationDetents([.height(360)])
            .presentationDragIndicator(.hidden)
        }
    }
}

private struct AddLayerSheet: View {
    @Binding var selection: EditorTool
    let onImportMedia: () -> Void
    let onImportPhotos: () -> Void
    let onImportAudio: () -> Void
    let onMore: () -> Void
    let onSelectTool: (EditorTool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedCategory: AddLayerCategory = .shape

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(AetherTheme.secondaryText.opacity(0.45))
                .frame(width: 36, height: 4)
                .padding(.top, 9)
                .padding(.bottom, 10)

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("ADD TO COMPOSITION")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .tracking(1.3)
                        .foregroundStyle(AetherTheme.secondaryText)
                    Text(selectedCategory.rawValue)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(AetherTheme.primaryText)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AetherTheme.secondaryText)
                        .frame(width: 32, height: 32)
                        .background(AetherTheme.control, in: Circle())
                }
                .accessibilityLabel("Close Add Layer")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)

            HStack(spacing: 3) {
                ForEach(AddLayerCategory.allCases) { category in
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { selectedCategory = category }
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: category.symbol)
                                .font(.system(size: 16, weight: .medium))
                            Text(category.rawValue)
                                .font(.system(size: 8, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(selectedCategory == category ? AetherTheme.accent : AetherTheme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(selectedCategory == category ? AetherTheme.accent.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 10)

            Rectangle().fill(AetherTheme.separator).frame(height: 1)

            ScrollView {
                categoryContent
                    .padding(14)
            }
        }
        .background(AetherTheme.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1)
        }
    }

    @ViewBuilder
    private var categoryContent: some View {
        switch selectedCategory {
        case .shape:
            HStack(spacing: 9) {
                actionTile("Shape Library", symbol: "square.on.circle", detail: "Add vector shapes") {
                    performTool(.shape)
                }
                actionTile("Vector Drawing", symbol: "scribble.variable", detail: "Draw a custom path") {
                    performMore()
                }
            }
        case .media:
            HStack(spacing: 9) {
                actionTile("Photos", symbol: "photo.on.rectangle", detail: "Images and videos") {
                    performImport(.media, action: onImportPhotos)
                }
                actionTile("Files", symbol: "folder", detail: "Browse device files") {
                    performImport(.media, action: onImportMedia)
                }
            }
        case .audio:
            actionTile("Import Audio", symbol: "waveform", detail: "Add music or sound effects") {
                performImport(.audio, action: onImportAudio)
            }
        case .elements:
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    elementHint("Null", symbol: "point.3.connected.trianglepath.dotted")
                    elementHint("Empty Group", symbol: "folder.badge.plus")
                    elementHint("Project", symbol: "square.stack.3d.up")
                }
                actionTile("Open Elements", symbol: "square.3.layers.3d", detail: "Create objects or import another project") {
                    performTool(.elements)
                }
            }
        case .text:
            actionTile("Add Text Layer", symbol: "textformat", detail: "Create editable text on the canvas") {
                performTool(.text)
            }
        case .more:
            actionTile("More Tools", symbol: "ellipsis", detail: "Vector drawing and additional editor tools") {
                performMore()
            }
        }
    }

    private func actionTile(_ title: String, symbol: String, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(AetherTheme.accent)
                    .frame(width: 40, height: 40)
                    .background(AetherTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AetherTheme.primaryText)
                    Text(detail)
                        .font(.system(size: 9))
                        .foregroundStyle(AetherTheme.secondaryText)
                        .lineLimit(2)
                }
                Spacer(minLength: 2)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(AetherTheme.secondaryText)
            }
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherTheme.separator, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func elementHint(_ title: String, symbol: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .foregroundStyle(AetherTheme.accent)
            Text(title)
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(AetherTheme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 10))
    }

    private func performTool(_ tool: EditorTool) {
        dismiss()
        selection = tool
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            onSelectTool(tool)
        }
    }

    private func performImport(_ tool: EditorTool, action: @escaping () -> Void) {
        dismiss()
        selection = tool
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: action)
    }

    private func performMore() {
        dismiss()
        selection = .effects
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            onMore()
        }
    }
}
