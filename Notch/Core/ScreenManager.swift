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

/// Uma tela conectada, do jeito que as configurações e a escolha precisam.
struct ScreenInfo: Identifiable, Equatable {
    /// Identificador que continua o mesmo quando o monitor é desligado e ligado de novo.
    var id: String
    var name: String
    var frame: CGRect
    var hasNotch: Bool
}

/// Escolhe a tela do notch e acompanha mudanças de monitor e de resolução.
final class ScreenManager: ObservableObject {
    @Published private(set) var metrics = NotchMetrics()
    /// Telas conectadas agora, para a página de configurações.
    @Published private(set) var connected: [ScreenInfo] = []
    /// Identificador da tela em uso.
    @Published private(set) var currentID = ""
    /// Verdadeiro quando o notch deve acompanhar o cursor e existe mais de uma tela permitida.
    /// Fica guardado aqui para o caminho do mouse não ler as preferências a cada evento.
    private(set) var followsCursor = false
    /// Telas permitidas no modo de acompanhar, guardadas pelo mesmo motivo.
    private var allowed: [ScreenInfo] = []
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

    /// Número da tela nesta sessão. Muda quando o monitor é reconectado.
    static func displayID(_ s: NSScreen) -> String {
        (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.stringValue ?? s.localizedName
    }

    /// Identificador estável da tela, dado pelo sistema.
    static func stableID(_ s: NSScreen) -> String {
        guard let number = (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else { return displayID(s) }
        return CFUUIDCreateString(nil, uuid) as String
    }

    static func info(_ s: NSScreen) -> ScreenInfo {
        ScreenInfo(id: stableID(s), name: s.localizedName, frame: s.frame, hasNotch: hasNotch(s))
    }

    /// Decide a tela do notch. Não consulta o sistema, para poder ser conferida com telas de exemplo.
    /// - Parameters:
    ///   - main: tela com a janela em uso, para a preferência "Tela principal".
    ///   - cursor: posição do cursor, usada só no modo de acompanhar.
    ///   - current: tela em uso agora; continua nela quando o cursor está em uma tela não permitida.
    static func pick(screens: [ScreenInfo], mode: String, preferred: String, excluded: [String],
                     main: String?, cursor: CGPoint?, current: String?) -> ScreenInfo? {
        guard let first = screens.first else { return nil }
        let notch = screens.first(where: \.hasNotch) ?? first
        if mode == "follow" {
            var allowed = screens.filter { !excluded.contains($0.id) }
            // Com todas desligadas o notch não pode sumir: volta para a tela padrão.
            if allowed.isEmpty { allowed = [notch] }
            if let cursor, let under = allowed.first(where: { $0.frame.contains(cursor) }) { return under }
            if let current, let same = allowed.first(where: { $0.id == current }) { return same }
            return allowed.first(where: \.hasNotch) ?? allowed[0]
        }
        switch preferred {
        case "main":
            return screens.first { $0.id == main } ?? first
        case "auto", "builtin":
            return notch
        default:
            return screens.first { $0.id == preferred } ?? notch
        }
    }

    /// Tela onde o notch deve aparecer, conforme a preferência.
    var targetScreen: NSScreen? { target(cursor: NSEvent.mouseLocation) }

    private func target(cursor: CGPoint) -> NSScreen? {
        let screens = NSScreen.screens
        let infos = screens.map(ScreenManager.info)
        // Preferências antigas guardavam o número da tela; converte para o identificador estável.
        var preferred = settings.preferredScreen
        if let old = screens.first(where: { ScreenManager.displayID($0) == preferred }) {
            preferred = ScreenManager.stableID(old)
        }
        let chosen = ScreenManager.pick(
            screens: infos, mode: settings.screenMode, preferred: preferred, excluded: settings.excludedScreens,
            main: NSScreen.main.map(ScreenManager.stableID), cursor: cursor, current: currentID.isEmpty ? nil : currentID)
        return screens.first { ScreenManager.stableID($0) == chosen?.id } ?? screens.first
    }

    /// Chamado quando o cursor sai da tela em uso, no modo de acompanhar.
    func follow(_ cursor: CGPoint) {
        guard followsCursor,
              let under = allowed.first(where: { $0.frame.insetBy(dx: 0, dy: -1).contains(cursor) }),
              under.id != currentID,
              let screen = NSScreen.screens.first(where: { ScreenManager.stableID($0) == under.id }) else { return }
        apply(screen)
    }

    func refresh() {
        let infos = NSScreen.screens.map(ScreenManager.info)
        if infos != connected { connected = infos }
        let excluded = settings.excludedScreens
        allowed = infos.filter { !excluded.contains($0.id) }
        followsCursor = settings.screenMode == "follow" && allowed.count > 1
        guard let screen = targetScreen else { return }
        apply(screen)
    }

    private func apply(_ screen: NSScreen) {
        let id = ScreenManager.stableID(screen)
        if id != currentID { currentID = id }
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
