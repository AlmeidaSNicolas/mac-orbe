import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

enum NotchColors {
    static let notch = Color.black
    static let surface = Color(hex: 0x151515)
    static let widget = Color(hex: 0x1C1C1E)
    static let widgetRaised = Color(hex: 0x2C2C2E)
    static let hover = Color(hex: 0x2C2C2E)
    static let textPrimary = Color.white
    static let textSecondary = Color(hex: 0xA1A1A6)
    static let textTertiary = Color(hex: 0x6E6E73)
    static let separator = Color.white.opacity(0.08)

    static let blue = Color(hex: 0x0A84FF)
    static let green = Color(hex: 0x30D158)
    static let orange = Color(hex: 0xFF9F0A)
    static let red = Color(hex: 0xFF453A)
    static let purple = Color(hex: 0xBF5AF2)
    static let pink = Color(hex: 0xFF375F)
    static let yellow = Color(hex: 0xFFD60A)
    static let claude = Color(hex: 0xD97757)
    static let whatsapp = Color(hex: 0x25D366)
    static let discord = Color(hex: 0x5865F2)

    static let accentNames = ["blue", "green", "orange", "red", "purple", "pink", "white"]

    static func accent(named name: String) -> Color {
        switch name {
        case "green": return green
        case "orange": return orange
        case "red": return red
        case "purple": return purple
        case "pink": return pink
        case "white": return .white
        default: return blue
        }
    }
}
