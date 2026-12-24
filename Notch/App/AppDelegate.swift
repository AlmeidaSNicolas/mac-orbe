import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Evita duas cópias brigando pela mesma região da tela.
        if let id = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: id)
                .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if !others.isEmpty {
                NSApp.terminate(nil)
                return
            }
        }
        AppEnvironment.shared.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { AppEnvironment.shared.showWelcomeIfNeeded() }
        // Só para testes: `-debugOpen YES` abre o painel fixado ao iniciar.
        if UserDefaults.standard.bool(forKey: "debugOpen") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                AppEnvironment.shared.layout.select(index: UserDefaults.standard.integer(forKey: "debugPage"))
                AppEnvironment.shared.manager.open(pin: true)
            }
        }
        if let path = UserDefaults.standard.string(forKey: "debugSnapshot") {
            let delay = UserDefaults.standard.double(forKey: "debugSnapshotDelay")
            DispatchQueue.main.asyncAfter(deadline: .now() + (delay > 0 ? delay : 2.5)) { AppDelegate.snapshot(to: path) }
        }
    }

    /// Só para testes: `-debugSnapshot /caminho.png` salva uma imagem do próprio painel.
    static func snapshot(to path: String) {
        guard let view = AppEnvironment.shared.manager.panel?.contentView,
              // 4 pixels por ponto: sobra resolução para closes em vídeo.
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * 4, pixelsHigh: Int(view.bounds.height) * 4,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    #if DEBUG
    /// Comandos de teste, só na compilação Debug: /debug/open, /debug/close, /debug/page=1, /debug/snapshot=/caminho.png …
    static func debug(_ command: String) -> String {
        let env = AppEnvironment.shared
        let parts = command.split(separator: "=", maxSplits: 1).map(String.init)
        let arg = parts.count > 1 ? parts[1] : ""
        switch parts.first ?? "" {
        case "open": env.manager.open(pin: true)
        case "close": env.manager.close(force: true)
        case "toggle": env.manager.toggle()
        case "page": env.manager.selectPage(Int(arg) ?? 0)
        case "edit": env.manager.setEditing(arg != "0")
        case "snapshot": snapshot(to: arg)
        case "timer": env.timer.start(minutes: Int(arg) ?? 5)
        case "timerstop": env.timer.stop()
        case "welcome": env.showWelcome()
        case "settings": env.showSettings(section: SettingsSection(rawValue: arg))
        case "theme": env.settings.themeRaw = arg
        case "speed": env.settings.motionSpeed = Double(arg) ?? 1
        case "hotkey": if let a = HotKeyAction(rawValue: arg) { env.perform(a) }
        case "note": env.notes.create(); if let id = env.notes.selectedID { env.notes.update(id, text: arg) }
        case "drop": env.files.receive([NSItemProvider(object: URL(fileURLWithPath: arg) as NSURL)])
        case "music": env.music.connect()
        case "mouse":
            // Simula o cursor: dx,dy em pontos a partir do centro do topo do notch (dy para baixo).
            let v = arg.split(separator: ",").compactMap { Double($0) }
            if v.count == 2 { env.manager.debugMouse(dx: v[0], dy: v[1]) }
        case "pull": env.manager.dragPull(CGFloat(Double(arg) ?? 0))
        case "endpull": env.manager.endPull()
        case "sound":
            switch arg { case "close": SoundService.play(.close); case "done": SoundService.play(.done); default: SoundService.play(.open) }
        case "fps": FrameMeter.shared.start(in: env.manager.panel?.contentView)
        case "fpsread": return FrameMeter.shared.report()
        case "stats": return "\(env.manager.state.rawValue) mouse=\(env.manager.mouseEventCount) full=\(env.manager.isFullscreen) ignore=\(env.manager.panel?.ignoresMouseEvents ?? true)"
        default: break
        }
        return env.manager.state.rawValue
    }
    #endif

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

#if DEBUG
/// Mede a regularidade dos quadros na thread principal durante uma animação.
final class FrameMeter: NSObject {
    static let shared = FrameMeter()
    private var link: CADisplayLink?
    private var times: [CFTimeInterval] = []

    func start(in view: NSView?) {
        link?.invalidate(); times = []
        link = view?.displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick() { times.append(CACurrentMediaTime()) }

    func report() -> String {
        link?.invalidate(); link = nil
        let gaps = zip(times.dropFirst(), times).map { Int((($0 - $1) * 1000).rounded()) }
        return gaps.map(String.init).joined(separator: " ")
    }
}
#endif
