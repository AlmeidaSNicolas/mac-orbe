import SwiftUI

/// Tipografia do sistema (SF Pro). Números de tempo usam dígitos monoespaçados.
enum NotchFont {
    static func title(_ scale: CGFloat = 1) -> Font { .system(size: 13 * scale, weight: .semibold) }
    static func body(_ scale: CGFloat = 1) -> Font { .system(size: 12 * scale, weight: .regular) }
    static func caption(_ scale: CGFloat = 1) -> Font { .system(size: 11 * scale, weight: .regular) }
    static func micro(_ scale: CGFloat = 1) -> Font { .system(size: 9.5 * scale, weight: .medium) }
    static func label(_ scale: CGFloat = 1) -> Font { .system(size: 10 * scale, weight: .semibold) }
    static func digits(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
    static func mono(_ size: CGFloat) -> Font { .system(size: size, weight: .regular, design: .monospaced) }
}
