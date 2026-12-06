import SwiftUI

enum AetherTheme {
    private static var theme: String {
        UserDefaults.standard.string(forKey: "aether.theme") ?? "Aether Default"
    }

    private static func storedColor(_ key: String, fallback: String) -> Color {
        Color(hex: UserDefaults.standard.string(forKey: key) ?? fallback)
    }

    static var background: Color {
        switch theme {
        case "White Theme": return Color(hex: "#F3F5F4")
        case "Dark Theme (OLED)": return .black
        case "Eye Protection": return Color(hex: "#DCE6D2")
        case "Custom": return storedColor("aether.theme.background", fallback: "#15171B")
        default: return Color(hex: "#15171B")
        }
    }

    static var surface: Color {
        switch theme {
        case "White Theme": return Color(hex: "#FFFFFF")
        case "Dark Theme (OLED)": return Color(hex: "#050505")
        case "Eye Protection": return Color(hex: "#E8EEDF")
        case "Custom": return storedColor("aether.theme.surface", fallback: "#1D2026")
        default: return Color(hex: "#1D2026")
        }
    }

    static var elevated: Color {
        switch theme {
        case "White Theme": return Color(hex: "#E8ECEA")
        case "Dark Theme (OLED)": return Color(hex: "#111111")
        case "Eye Protection": return Color(hex: "#D0DAC5")
        case "Custom": return storedColor("aether.theme.elevated", fallback: "#252932")
        default: return Color(hex: "#252932")
        }
    }

    static var raised: Color {
        theme == "White Theme" ? Color(hex: "#DDE3E0") : control
    }

    static var control: Color {
        theme == "White Theme" ? Color(hex: "#DDE3E0") :
            (theme == "Dark Theme (OLED)" ? Color(hex: "#191919") : Color(hex: "#2F3440"))
    }

    static var stage: Color { theme == "White Theme" ? Color(hex: "#E8ECEA") : Color(hex: "#111113") }

    static var accent: Color {
        if theme == "Custom" { return storedColor("aether.theme.accent", fallback: "#1AD69B") }
        return theme == "White Theme" ? Color(hex: "#168653") : Color(hex: "#1AD69B")
    }

    static var accentInk: Color { Color(hex: "#061A13") }

    private static var lightSurface: Bool {
        if theme == "White Theme" || theme == "Eye Protection" { return true }
        guard theme == "Custom" else { return false }
        let hex = UserDefaults.standard.string(forKey: "aether.theme.background") ?? "#15171B"
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x15171B
        let red = Double((value >> 16) & 0xFF) / 255
        let green = Double((value >> 8) & 0xFF) / 255
        let blue = Double(value & 0xFF) / 255
        return 0.2126 * red + 0.7152 * green + 0.0722 * blue > 0.58
    }

    static var primaryText: Color {
        lightSurface ? Color(hex: "#17201B") : Color(hex: "#F2F4F8")
    }

    static var secondaryText: Color {
        lightSurface ? Color(hex: "#526057") : Color(hex: "#8A93A8")
    }

    static var subtleText: Color {
        lightSurface ? Color(hex: "#758078") : Color(hex: "#687184")
    }

    static var separator: Color {
        ["White Theme", "Eye Protection"].contains(theme)
            ? Color.black.opacity(0.10)
            : Color(hex: "#2A2E38")
    }

    static func panel<Content: ShapeStyle>(_ style: Content) -> some View {
        Rectangle().fill(style)
    }
}
