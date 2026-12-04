import SwiftUI

enum AetherTheme {
    static let background = Color(red: 0.035, green: 0.043, blue: 0.047)
    static let surface = Color(red: 0.075, green: 0.086, blue: 0.090)
    static let elevated = Color(red: 0.11, green: 0.125, blue: 0.13)
    static let raised = Color(red: 0.15, green: 0.17, blue: 0.175)
    static let accent = Color(red: 0.34, green: 0.91, blue: 0.58)
    static let secondaryText = Color.white.opacity(0.58)
    static let subtleText = Color.white.opacity(0.34)
    static let separator = Color.white.opacity(0.075)

    static func panel<Content: ShapeStyle>(_ style: Content) -> some View {
        Rectangle().fill(style)
    }
}
