import SwiftUI

enum AetherTheme {
    private static var theme: String { UserDefaults.standard.string(forKey: "aether.theme") ?? "Aether Default" }
    private static func storedColor(_ key: String, fallback: String) -> Color {
        Color(hex: UserDefaults.standard.string(forKey: key) ?? fallback)
    }

    static var background: Color {
        switch theme {
        case "White Theme": return Color(hex: "#F3F5F4")
        case "Dark Theme (OLED)": return .black
        case "Eye Protection": return Color(hex: "#DCE6D2")
        case "Custom": return storedColor("aether.theme.background", fallback: "#080B0C")
        default: return Color(hex: "#080B0C")
        }
    }
    static var surface: Color {
        switch theme {
        case "White Theme": return Color(hex: "#FFFFFF")
        case "Dark Theme (OLED)": return Color(hex: "#050505")
        case "Eye Protection": return Color(hex: "#E8EEDF")
        case "Custom": return storedColor("aether.theme.surface", fallback: "#131719")
        default: return Color(hex: "#131719")
        }
    }
    static var elevated: Color {
        switch theme {
        case "White Theme": return Color(hex: "#E8ECEA")
        case "Dark Theme (OLED)": return Color(hex: "#111111")
        case "Eye Protection": return Color(hex: "#D0DAC5")
        case "Custom": return storedColor("aether.theme.elevated", fallback: "#1B2022")
        default: return Color(hex: "#1B2022")
        }
    }
    static var raised: Color { theme == "White Theme" ? Color(hex: "#DDE3E0") : elevated }
    static var accent: Color {
        theme == "Custom" ? storedColor("aether.theme.accent", fallback: "#57E99A") :
            (theme == "White Theme" ? Color(hex: "#168653") : Color(hex: "#57E99A"))
    }
    private static var lightSurface: Bool {
        if theme == "White Theme" || theme == "Eye Protection" { return true }
        guard theme == "Custom" else { return false }
        let hex = UserDefaults.standard.string(forKey: "aether.theme.background") ?? "#080B0C"
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x080B0C
        let red = Double((value >> 16) & 0xFF) / 255
        let green = Double((value >> 8) & 0xFF) / 255
        let blue = Double(value & 0xFF) / 255
        return 0.2126 * red + 0.7152 * green + 0.0722 * blue > 0.58
    }
    static var primaryText: Color {
        lightSurface ? Color(hex: "#17201B") : .white
    }
    static var secondaryText: Color {
        lightSurface ? Color(hex: "#526057") : Color.white.opacity(0.58)
    }
    static var subtleText: Color {
        lightSurface ? Color(hex: "#758078") : Color.white.opacity(0.34)
    }
    static var separator: Color {
        ["White Theme", "Eye Protection"].contains(theme) ? Color.black.opacity(0.10) : Color.white.opacity(0.075)
    }

    static func panel<Content: ShapeStyle>(_ style: Content) -> some View {
        Rectangle().fill(style)
    }
}
