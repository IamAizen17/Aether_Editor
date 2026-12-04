import SwiftUI
import UIKit

struct AetherColorPreset: Identifiable {
    let name: String
    let hex: String
    var id: String { hex }

    static let all = [
        AetherColorPreset(name: "Charcoal", hex: "#080B0C"),
        AetherColorPreset(name: "White", hex: "#FFFFFF"),
        AetherColorPreset(name: "Black", hex: "#000000"),
        AetherColorPreset(name: "Slate", hex: "#202B36"),
        AetherColorPreset(name: "Forest Green", hex: "#163A2B"),
        AetherColorPreset(name: "Burgundy", hex: "#382020")
    ]

    static func name(for hex: String) -> String {
        all.first { $0.hex.caseInsensitiveCompare(hex) == .orderedSame }?.name ?? "Custom"
    }
}

struct AetherColorPicker: View {
    let title: String
    @Binding var hex: String
    @State private var hexInput = ""
    @FocusState private var isHexFocused: Bool

    private var selectedColor: Binding<Color> {
        Binding(
            get: { Color(hex: hex) },
            set: { hex = $0.aetherHex }
        )
    }

    var body: some View {
        HStack(spacing: 12) {
            ColorPicker(title, selection: selectedColor, supportsOpacity: false)
                .labelsHidden()
                .accessibilityLabel(title)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AetherTheme.primaryText)
                Text(AetherColorPreset.name(for: hex))
                    .font(.system(size: 9))
                    .foregroundStyle(AetherTheme.secondaryText)
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                Text("#").foregroundStyle(AetherTheme.secondaryText)
                TextField("RRGGBB", text: $hexInput)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .focused($isHexFocused)
                    .frame(width: 65)
                    .onChange(of: hexInput) { value in
                        let cleaned = String(value.filter(\.isHexDigit).prefix(6)).uppercased()
                        if cleaned != value { hexInput = cleaned }
                        if cleaned.count == 6, UInt32(cleaned, radix: 16) != nil {
                            hex = "#\(cleaned)"
                        }
                    }
                    .onSubmit { isHexFocused = false; syncHexInput() }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 9))
        }
        .onAppear(perform: syncHexInput)
        .onChange(of: hex) { _ in
            if !isHexFocused { syncHexInput() }
        }
    }

    private func syncHexInput() {
        hexInput = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).uppercased()
    }
}

private extension Color {
    var aetherHex: String {
        let color = UIColor(self)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: nil) else {
            return "#080B0C"
        }
        return String(format: "#%02X%02X%02X",
                      Int((red * 255).rounded()),
                      Int((green * 255).rounded()),
                      Int((blue * 255).rounded()))
    }
}
