import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct TextLayerSettingsPanel: View {
    let initialText: String
    let initialStyle: TimelineTextStyle
    let onApply: (String, TimelineTextStyle) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var fontLibrary = FontLibraryService()
    @State private var text: String
    @State private var style: TimelineTextStyle
    @State private var showingFontPicker = false
    @State private var showingFontImporter = false
    @State private var importError: String?

    init(text: String, style: TimelineTextStyle, onApply: @escaping (String, TimelineTextStyle) -> Void) {
        self.initialText = text
        self.initialStyle = style
        self.onApply = onApply
        _text = State(initialValue: text)
        _style = State(initialValue: style)
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("CONTENT")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(1)
                            .foregroundStyle(AetherTheme.secondaryText)
                        TextEditor(text: $text)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(AetherTheme.primaryText)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 86, maxHeight: 130)
                            .padding(8)
                            .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                    }

                    VStack(alignment: .leading, spacing: 9) {
                        Text("TYPOGRAPHY")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(1)
                            .foregroundStyle(AetherTheme.secondaryText)
                        Button { showingFontPicker = true } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "textformat")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(AetherTheme.accent)
                                    .frame(width: 34, height: 34)
                                    .background(AetherTheme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(style.fontFamilyName ?? "System Default")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(AetherTheme.primaryText)
                                    Text(style.fontPostScriptName == nil ? "Built-in font" : "Installed font")
                                        .font(.system(size: 9))
                                        .foregroundStyle(AetherTheme.secondaryText)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(AetherTheme.secondaryText)
                            }
                            .padding(10)
                            .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)

                        AetherRulerSlider(title: "Font Size", value: $style.fontSize, range: 8...512, step: 1, suffix: " pt", tickCount: 25)
                        HStack(spacing: 8) {
                            styleToggle("Bold", symbol: "bold", isOn: $style.isBold)
                            styleToggle("Italic", symbol: "italic", isOn: $style.isItalic)
                            styleToggle("Shadow", symbol: "shadow", isOn: $style.shadowEnabled)
                        }
                        HStack(spacing: 8) {
                            ForEach(TimelineTextAlignment.allCases, id: \.self) { alignment in
                                Button {
                                    style.alignment = alignment
                                } label: {
                                    Image(systemName: alignmentSymbol(alignment))
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(style.alignment == alignment ? AetherTheme.background : AetherTheme.primaryText)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 11)
                                        .background(style.alignment == alignment ? AetherTheme.accent : AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 9))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 13) {
                        Text("SPACING")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(1)
                            .foregroundStyle(AetherTheme.secondaryText)
                        AetherRulerSlider(title: "Letter Spacing", value: $style.letterSpacing, range: -20...80, step: 0.5, suffix: "", tickCount: 21)
                        AetherRulerSlider(title: "Line Spacing", value: $style.lineSpacing, range: 0...40, step: 0.5, suffix: "", tickCount: 21)
                    }

                    AetherColorPicker(title: "Text Colour", hex: $style.colorHex)

                    if let importError {
                        Text(importError)
                            .font(.system(size: 10))
                            .foregroundStyle(.red)
                    }
                }
                .padding(16)
            }
            .background(AetherTheme.background)
            .navigationTitle("Text Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        onApply(text, style)
                        dismiss()
                    }
                }
            }
        }
        .sheet(isPresented: $showingFontPicker) {
            FontPickerPanel(
                fonts: fontLibrary.fonts,
                selectedPostScriptName: style.fontPostScriptName,
                onSelect: { entry in
                    style.fontFamilyName = entry?.familyName
                    style.fontPostScriptName = entry?.postScriptName
                    showingFontPicker = false
                },
                onSelectSystem: { family, postScriptName in
                    style.fontFamilyName = family
                    style.fontPostScriptName = postScriptName
                    showingFontPicker = false
                },
                onImport: {
                    showingFontPicker = false
                    Task { @MainActor in
                        await Task.yield()
                        showingFontImporter = true
                    }
                }
            )
        }
        .fileImporter(
            isPresented: $showingFontImporter,
            allowedContentTypes: [
                UTType(filenameExtension: "ttf") ?? .data,
                UTType(filenameExtension: "otf") ?? .data,
                UTType(filenameExtension: "ttc") ?? .data
            ],
            allowsMultipleSelection: false
        ) { result in
            do {
                guard let url = try result.get().first else { return }
                _ = try fontLibrary.install(from: url)
            } catch {
                importError = error.localizedDescription
            }
        }
        .task { fontLibrary.reload() }
        .preferredColorScheme(.dark)
    }

    private func styleToggle(_ title: String, symbol: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Label(title, systemImage: symbol)
                .font(.system(size: 9, weight: .semibold))
                .labelStyle(.titleAndIcon)
        }
        .toggleStyle(.button)
        .tint(AetherTheme.accent)
        .frame(maxWidth: .infinity)
    }

    private func alignmentSymbol(_ alignment: TimelineTextAlignment) -> String {
        switch alignment {
        case .left: return "text.alignleft"
        case .center: return "text.aligncenter"
        case .right: return "text.alignright"
        }
    }
}

private struct FontPickerPanel: View {
    let fonts: [FontLibraryEntry]
    let selectedPostScriptName: String?
    let onSelect: (FontLibraryEntry?) -> Void
    let onSelectSystem: (String?, String?) -> Void
    let onImport: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section("System Fonts") {
                    Button {
                        onSelectSystem(nil, nil)
                        dismiss()
                    } label: {
                        HStack {
                            Text("System Default").foregroundStyle(AetherTheme.primaryText)
                            Spacer()
                            if selectedPostScriptName == nil {
                                Image(systemName: "checkmark").foregroundStyle(AetherTheme.accent)
                            }
                        }
                    }
                    ForEach(UIFont.familyNames.sorted(), id: \.self) { family in
                        let postScriptName = UIFont.fontNames(forFamilyName: family).first ?? family
                        Button {
                            onSelectSystem(family, postScriptName)
                            dismiss()
                        } label: {
                            HStack(spacing: 10) {
                                Text("Ag")
                                    .font(.custom(postScriptName, size: 17))
                                    .foregroundStyle(AetherTheme.accent)
                                    .frame(width: 34)
                                Text(family)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(AetherTheme.primaryText)
                                Spacer()
                                if selectedPostScriptName == postScriptName {
                                    Image(systemName: "checkmark").foregroundStyle(AetherTheme.accent)
                                }
                            }
                        }
                    }
                }
                Section("Installed Fonts") {
                    if fonts.isEmpty {
                        Text("No custom fonts installed yet.")
                            .font(.system(size: 11))
                            .foregroundStyle(AetherTheme.secondaryText)
                    }
                    ForEach(fonts) { font in
                        Button {
                            onSelect(font)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(font.familyName)
                                        .font(.custom(font.postScriptName, size: 14))
                                        .foregroundStyle(AetherTheme.primaryText)
                                    Text(font.postScriptName)
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(AetherTheme.secondaryText)
                                }
                                Spacer()
                                if selectedPostScriptName == font.postScriptName {
                                    Image(systemName: "checkmark").foregroundStyle(AetherTheme.accent)
                                }
                            }
                        }
                    }
                }
                Section {
                    Button(action: onImport) {
                        Label("Import Font File", systemImage: "plus")
                            .foregroundStyle(AetherTheme.accent)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AetherTheme.background)
            .navigationTitle("Font Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
