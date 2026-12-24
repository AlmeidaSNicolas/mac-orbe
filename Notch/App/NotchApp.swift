import AppKit

/// Ponto de entrada. O aplicativo é AppKit puro com views em SwiftUI,
/// para ter controle total sobre a janela do notch.
@main
enum NotchApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
