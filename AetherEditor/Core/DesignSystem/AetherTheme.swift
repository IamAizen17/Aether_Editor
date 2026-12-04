import SwiftUI
import UIKit

enum AetherTheme {
    private static var themeName: String {
        UserDefaults.standard.string(forKey: "aether.appearance.theme") ?? "Aether Default"
    }

    private static var customAccent: Color {
        Color(hex: UserDefaults.standard.string(forKey: "aether.appearance.customAccent") ?? "#57E894")
    }

    private static var customBackground: Color {
        Color(hex: UserDefaults.standard.string(forKey: "aether.appearance.customBackground") ?? "#080B0C")
    }

    static var background: Color {
        switch themeName {
        case "White Theme": return Color(red: 0.94, green: 0.95, blue: 0.96)
        case "Dark Theme": return .black
        case "Eye Protection": return Color(red: 0.13, green: 0.12, blue: 0.095)
        case "Custom": return customBackground
        default: return Color(red: 0.035, green: 0.043, blue: 0.047)
        }
    }

    static var surface: Color {
        switch themeName {
        case "White Theme": return Color.white
        case "Dark Theme": return Color(red: 0.045, green: 0.05, blue: 0.055)
        case "Eye Protection": return Color(red: 0.18, green: 0.165, blue: 0.125)
        case "Custom": return background.opacity(0.88)
        default: return Color(red: 0.075, green: 0.086, blue: 0.090)
        }
    }

    static var elevated: Color {
        switch themeName {
        case "White Theme": return Color(red: 0.88, green: 0.90, blue: 0.92)
        case "Dark Theme": return Color(red: 0.09, green: 0.10, blue: 0.11)
        case "Eye Protection": return Color(red: 0.23, green: 0.21, blue: 0.16)
        case "Custom": return background.opacity(0.72)
        default: return Color(red: 0.11, green: 0.125, blue: 0.13)
        }
    }

    static var raised: Color {
        switch themeName {
        case "White Theme": return Color(red: 0.82, green: 0.85, blue: 0.87)
        case "Dark Theme": return Color(red: 0.14, green: 0.15, blue: 0.16)
        case "Eye Protection": return Color(red: 0.28, green: 0.25, blue: 0.19)
        default: return Color(red: 0.15, green: 0.17, blue: 0.175)
        }
    }

    static var accent: Color {
        switch themeName {
        case "White Theme": return Color(red: 0.05, green: 0.48, blue: 0.29)
        case "Eye Protection": return Color(red: 0.91, green: 0.68, blue: 0.34)
        case "Custom": return customAccent
        default: return Color(red: 0.34, green: 0.91, blue: 0.58)
        }
    }

    private static var usesDarkText: Bool {
        guard themeName == "White Theme" || themeName == "Custom" else { return false }
        let color = UIColor(themeName == "White Theme" ? Color.white : customBackground)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: nil) else { return themeName == "White Theme" }
        return (0.2126 * red + 0.7152 * green + 0.0722 * blue) > 0.58
    }

    static var primaryText: Color {
        usesDarkText ? Color(red: 0.08, green: 0.10, blue: 0.12) : .white
    }

    static var secondaryText: Color {
        usesDarkText ? Color.black.opacity(0.58) : Color.white.opacity(0.58)
    }

    static var subtleText: Color {
        usesDarkText ? Color.black.opacity(0.36) : Color.white.opacity(0.34)
    }

    static var separator: Color {
        usesDarkText ? Color.black.opacity(0.09) : Color.white.opacity(0.075)
    }

    static func panel<Content: ShapeStyle>(_ style: Content) -> some View {
        Rectangle().fill(style)
    }
}
