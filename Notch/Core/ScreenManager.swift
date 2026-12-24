import AppKit
import Combine

/// Medidas da tela e da região da câmera, sempre lidas do sistema.
struct NotchMetrics: Equatable {
    var screenFrame: CGRect = .zero
    var notchWidth: CGFloat = 185
    var notchHeight: CGFloat = 32
    var hasPhysicalNotch = false
    /// Centro horizontal do notch, em coordenadas globais.
    var centerX: CGFloat = 0
    var scale: CGFloat = 2
    var maxFPS: Int = 60
    var screenName = ""
}

/// Escolhe a tela do notch e acompanha mudanças de monitor e de resolução.
final class ScreenManager: ObservableObject {
    @Published private(set) var metrics = NotchMetrics()
    private let settings: AppSettings
    private var observers: [NSObjectProtocol] = []

    init(settings: AppSettings) {
        self.settings = settings
        refresh()
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() })
    }

    static func hasNotch(_ s: NSScreen) -> Bool {
        s.safeAreaInsets.top > 0 && s.auxiliaryTopLeftArea != nil && s.auxiliaryTopRightArea != nil
    }

    static func displayID(_ s: NSScreen) -> String {
        (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.stringValue ?? s.localizedName
    }

    /// Tela onde o notch deve aparecer, conforme a preferência.
    var targetScreen: NSScreen? {
        let screens = NSScreen.screens
        switch settings.preferredScreen {
        case "main":
            return NSScreen.main ?? screens.first
        case "auto", "builtin":
            return screens.first(where: ScreenManager.hasNotch) ?? screens.first
        default:
            return screens.first { ScreenManager.displayID($0) == settings.preferredScreen }
                ?? screens.first(where: ScreenManager.hasNotch) ?? screens.first
        }
    }

    func refresh() {
        guard let screen = targetScreen else { return }
        var m = NotchMetrics()
        m.screenFrame = screen.frame
        m.scale = screen.backingScaleFactor
        m.maxFPS = screen.maximumFramesPerSecond
        m.screenName = screen.localizedName
        if ScreenManager.hasNotch(screen),
           let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            m.hasPhysicalNotch = true
            m.notchWidth = right.minX - left.maxX
            m.notchHeight = screen.safeAreaInsets.top
            m.centerX = screen.frame.minX + left.maxX + m.notchWidth / 2
        } else {
            // Mac sem notch ou monitor externo: usa uma "ilha" do tamanho da barra de menus.
            let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
            m.hasPhysicalNotch = false
            m.notchHeight = menuBar > 10 ? menuBar : 28
            m.notchWidth = 180
            m.centerX = screen.frame.midX
        }
        if m != metrics { metrics = m }
    }
}
