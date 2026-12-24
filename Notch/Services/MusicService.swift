import AppKit
import SwiftUI
import CoreImage

enum PlayerKind: String, CaseIterable {
    case appleMusic, spotify

    var bundleID: String { self == .appleMusic ? "com.apple.Music" : "com.spotify.client" }
    var scriptName: String { self == .appleMusic ? "Music" : "Spotify" }
    var title: String { self == .appleMusic ? "Apple Music" : "Spotify" }
    var notification: Notification.Name {
        Notification.Name(self == .appleMusic ? "com.apple.Music.playerInfo" : "com.spotify.client.PlaybackStateChanged")
    }
    var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty }

    // O que cada integração realmente consegue fazer. A interface só mostra o que funciona.
    var supportsFavorite: Bool { self == .appleMusic }
}

struct NowPlaying: Equatable {
    var player: PlayerKind
    var title = ""
    var artist = ""
    var album = ""
    var duration: Double = 0
    var position: Double = 0
    var positionDate = Date()
    var isPlaying = false
    var shuffle: Bool?
    var repeating: Bool?
    var favorited: Bool?
    var volume: Double?

    func currentPosition(at date: Date = Date()) -> Double {
        guard isPlaying else { return position }
        return min(duration > 0 ? duration : .greatestFiniteMagnitude, position + date.timeIntervalSince(positionDate))
    }
}

/// Um adaptador por serviço. Usa só interfaces públicas: avisos distribuídos e AppleScript.
/// Sem a permissão de Automação, mostra o que os avisos informam e nada mais.
final class MusicService: ObservableObject {
    @Published private(set) var now: NowPlaying?
    @Published private(set) var artwork: NSImage?
    /// Capa já desfocada e saturada (feita uma vez por música), usada como luz de fundo do card.
    @Published private(set) var artworkGlow: NSImage?
    @Published private(set) var tint: Color = Color(hex: 0x2C2C2E)
    @Published private(set) var automationDenied = false

    private let settings: AppSettings
    private let activities: ActivityManager
    private let queue = DispatchQueue(label: "notch.music.script", qos: .userInitiated)
    private var observers: [NSObjectProtocol] = []
    private var artworkKey = ""
    private var lastAnnounced = ""

    init(settings: AppSettings, activities: ActivityManager) {
        self.settings = settings
        self.activities = activities
    }

    func start() {
        let dnc = DistributedNotificationCenter.default()
        for kind in PlayerKind.allCases {
            observers.append(dnc.addObserver(forName: kind.notification, object: nil, queue: .main) { [weak self] note in
                self?.handle(note, kind: kind)
            })
        }
        let ws = NSWorkspace.shared.notificationCenter
        observers.append(ws.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            if app.bundleIdentifier == self.now?.player.bundleID { self.clear() }
        })
        if settings.musicAutomation { refresh() }
    }

    var runningPlayers: [PlayerKind] { PlayerKind.allCases.filter(\.isRunning) }

    private func clear() {
        now = nil
        artwork = nil
        artworkGlow = nil
        artworkKey = ""
        updateLive()
    }

    // MARK: - Avisos dos players

    private func handle(_ note: Notification, kind: PlayerKind) {
        guard settings.musicEnabled, let info = note.userInfo else { return }
        let stateText = (info["Player State"] as? String) ?? ""
        if stateText == "Stopped" {
            if now?.player == kind { clear() }
            return
        }
        let playing = stateText == "Playing"
        // Um player pausado não toma o lugar de outro que está tocando.
        if let current = now, current.player != kind, current.isPlaying, !playing { return }

        var np = now?.player == kind ? now! : NowPlaying(player: kind)
        let oldTitle = np.title
        np.title = (info["Name"] as? String) ?? np.title
        np.artist = (info["Artist"] as? String) ?? ""
        np.album = (info["Album"] as? String) ?? ""
        if kind == .spotify {
            if let d = info["Duration"] as? Double { np.duration = d / 1000 }
            else if let d = info["Duration"] as? Int { np.duration = Double(d) / 1000 }
            if let p = info["Playback Position"] as? Double { np.position = p; np.positionDate = Date() }
        } else {
            if let d = info["Total Time"] as? Double { np.duration = d / 1000 }
            else if let d = info["Total Time"] as? Int { np.duration = Double(d) / 1000 }
            if np.title != oldTitle { np.position = 0; np.positionDate = Date() }
        }
        if np.isPlaying, !playing { np.position = np.currentPosition(); np.positionDate = Date() }
        if !np.isPlaying, playing { np.positionDate = Date() }
        np.isPlaying = playing
        // Se a pessoa deu play por conta própria, a pausa deixa de ser do Notch.
        if playing { pausedByNotch = false }
        withAnimation(.spring(response: MotionTokens.trackChange, dampingFraction: 0.86)) { now = np }
        updateLive()
        announceIfChanged(np)
        if settings.musicAutomation { refresh() }
    }

    private func announceIfChanged(_ np: NowPlaying) {
        let key = np.title + "|" + np.artist
        guard np.isPlaying, !np.title.isEmpty, key != lastAnnounced else { return }
        let first = lastAnnounced.isEmpty
        lastAnnounced = key
        guard !first else { return }
        activities.post(TemporaryActivity(symbol: "music.note", tint: .white, title: np.title,
                                          subtitle: np.artist.isEmpty ? np.player.title : np.artist, duration: 2.6))
    }

    private func updateLive() {
        guard let np = now, np.isPlaying, settings.musicEnabled else {
            activities.removeLive("music")
            return
        }
        activities.setLive(LiveActivity(id: "music", priority: 10,
                                        leading: AnyView(MusicCompactLeading()),
                                        trailing: AnyView(MusicCompactTrailing()),
                                        kind: .music))
    }

    // MARK: - AppleScript

    /// Liga a integração completa. A primeira chamada faz o macOS pedir a permissão de Automação.
    func connect() {
        settings.musicAutomation = true
        refresh()
    }

    private func run(_ source: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let code = error?[NSAppleScript.errorNumber] as? Int, code == -1743 {
            DispatchQueue.main.async { self.automationDenied = true }
        } else if error == nil {
            DispatchQueue.main.async { if self.automationDenied { self.automationDenied = false } }
        }
        return result
    }

    private func number(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }

    /// Lê o estado completo do player ativo (ou do primeiro que estiver aberto).
    func refresh() {
        guard settings.musicEnabled, settings.musicAutomation else { return }
        let candidates = ([now?.player].compactMap { $0 } + PlayerKind.allCases).filter(\.isRunning)
        guard let kind = candidates.first else { return }
        queue.async { [weak self] in
            guard let self else { return }
            let sep = "\u{1F}"
            let script: String
            if kind == .appleMusic {
                script = """
                tell application "Music"
                    if player state is stopped then return "stopped"
                    set t to current track
                    set fav to "?"
                    try
                        set fav to (favorited of t) as text
                    end try
                    return (name of t) & "\(sep)" & (artist of t) & "\(sep)" & (album of t) & "\(sep)" & ((duration of t) as text) & "\(sep)" & (player position as text) & "\(sep)" & (player state as text) & "\(sep)" & (shuffle enabled as text) & "\(sep)" & (song repeat as text) & "\(sep)" & fav & "\(sep)" & (sound volume as text)
                end tell
                """
            } else {
                script = """
                tell application "Spotify"
                    if player state is stopped then return "stopped"
                    set t to current track
                    return (name of t) & "\(sep)" & (artist of t) & "\(sep)" & (album of t) & "\(sep)" & (((duration of t) / 1000) as text) & "\(sep)" & (player position as text) & "\(sep)" & (player state as text) & "\(sep)" & (shuffling as text) & "\(sep)" & (repeating as text) & "\(sep)" & "?" & "\(sep)" & (sound volume as text) & "\(sep)" & (artwork url of t)
                end tell
                """
            }
            guard let text = self.run(script)?.stringValue else { return }
            if text == "stopped" {
                DispatchQueue.main.async { if self.now?.player == kind { self.clear() } }
                return
            }
            let p = text.components(separatedBy: sep)
            guard p.count >= 10 else { return }
            var np = NowPlaying(player: kind)
            np.title = p[0]; np.artist = p[1]; np.album = p[2]
            np.duration = self.number(p[3])
            np.position = self.number(p[4])
            np.positionDate = Date()
            np.isPlaying = p[5].lowercased().contains("playing")
            np.shuffle = p[6] == "true"
            np.repeating = kind == .appleMusic ? (p[7] != "off") : (p[7] == "true")
            np.favorited = p[8] == "?" ? nil : (p[8] == "true")
            np.volume = self.number(p[9]) / 100
            let artURL = p.count > 10 ? p[10] : ""
            DispatchQueue.main.async {
                self.now = np
                self.updateLive()
                self.loadArtwork(for: np, spotifyURL: artURL)
            }
        }
    }

    private func loadArtwork(for np: NowPlaying, spotifyURL: String) {
        let key = np.player.rawValue + np.title + np.album
        guard key != artworkKey else { return }
        artworkKey = key
        if np.player == .spotify {
            guard let url = URL(string: spotifyURL), url.scheme == "https" else { setArtwork(nil, key: key); return }
            URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                let image = data.flatMap { NSImage(data: $0) }
                DispatchQueue.main.async { self?.setArtwork(image, key: key) }
            }.resume()
        } else {
            queue.async { [weak self] in
                let d = self?.run("tell application \"Music\" to get data of artwork 1 of current track")
                let image = d.flatMap { NSImage(data: $0.data) }
                DispatchQueue.main.async { self?.setArtwork(image, key: key) }
            }
        }
    }

    private func setArtwork(_ image: NSImage?, key: String) {
        guard key == artworkKey else { return }
        withAnimation(.easeInOut(duration: 0.3)) {
            artwork = image
            artworkGlow = image.flatMap(MusicService.glowImage)
            tint = image.flatMap(MusicService.dominantColor) ?? Color(hex: 0x2C2C2E)
        }
    }

    /// Versão pequena, bem desfocada e mais saturada da capa. Feita uma vez, para não desfocar a cada quadro.
    static func glowImage(_ image: NSImage) -> NSImage? {
        guard let tiff = image.tiffRepresentation, let ci = CIImage(data: tiff), ci.extent.width > 0 else { return nil }
        let scale = 96 / max(ci.extent.width, ci.extent.height)
        let small = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let out = small.clampedToExtent()
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.6])
            .applyingGaussianBlur(sigma: 14)
            .cropped(to: small.extent)
        guard let cg = CIContext().createCGImage(out, from: small.extent) else { return nil }
        return NSImage(cgImage: cg, size: small.extent.size)
    }

    /// Cor média da capa, escurecida para servir de fundo.
    static func dominantColor(_ image: NSImage) -> Color? {
        guard let tiff = image.tiffRepresentation, let ci = CIImage(data: tiff) else { return nil }
        let filter = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)])
        guard let out = filter?.outputImage else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        CIContext(options: [.workingColorSpace: NSNull()]).render(out, toBitmap: &px, rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
        let ns = NSColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ns.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: Double(h), saturation: Double(min(1, s * 1.25)), brightness: Double(min(0.42, max(0.2, b * 0.55))))
    }

    // MARK: - Controles

    private func command(_ body: String, then refreshAfter: Bool = true) {
        settings.musicAutomation = true
        guard let kind = ([now?.player].compactMap { $0 } + PlayerKind.allCases).first(where: \.isRunning) else { return }
        queue.async { [weak self] in
            _ = self?.run("tell application \"\(kind.scriptName)\" to \(body)")
            if refreshAfter {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self?.refresh() }
            }
        }
    }

    // MARK: - Pausa automática (com "dono" da pausa)

    /// Verdadeiro só enquanto a música estiver parada porque o Notch pausou.
    private(set) var pausedByNotch = false

    /// Pausa a música por causa de uma chamada ou de um vídeo. Devolve se realmente pausou.
    @discardableResult
    func pauseForInterruption() -> Bool {
        guard settings.musicAutomation, let np = now, np.isPlaying else { return false }
        pausedByNotch = true
        command("pause")
        return true
    }

    /// Retoma apenas se foi o Notch que pausou e ninguém mexeu no player desde então.
    func resumeAfterInterruption() {
        guard pausedByNotch else { return }
        pausedByNotch = false
        if let np = now, !np.isPlaying { command("play") }
    }

    func forgetInterruption() { pausedByNotch = false }

    func playPause() {
        pausedByNotch = false
        if var np = now {
            // Resposta imediata na interface; o estado real chega em seguida.
            np.position = np.currentPosition(); np.positionDate = Date(); np.isPlaying.toggle()
            now = np
            updateLive()
        }
        command("playpause")
    }

    func next() { command("next track") }
    func previous() { command("previous track") }

    func seek(to seconds: Double) {
        guard var np = now else { return }
        np.position = max(0, min(np.duration, seconds)); np.positionDate = Date()
        now = np
        command("set player position to \(String(format: "%.1f", np.position).replacingOccurrences(of: ",", with: "."))", then: false)
    }

    func skip(_ delta: Double) {
        guard let np = now else { return }
        seek(to: np.currentPosition() + delta)
    }

    func setVolume(_ v: Double) {
        now?.volume = v
        command("set sound volume to \(Int(max(0, min(1, v)) * 100))", then: false)
    }

    func toggleShuffle() {
        guard let np = now else { return }
        let on = !(np.shuffle ?? false)
        now?.shuffle = on
        command(np.player == .appleMusic ? "set shuffle enabled to \(on)" : "set shuffling to \(on)")
    }

    func toggleRepeat() {
        guard let np = now else { return }
        let on = !(np.repeating ?? false)
        now?.repeating = on
        command(np.player == .appleMusic ? "set song repeat to \(on ? "all" : "off")" : "set repeating to \(on)")
    }

    func toggleFavorite() {
        guard let np = now, np.player.supportsFavorite, let fav = np.favorited else { return }
        now?.favorited = !fav
        command("set favorited of current track to \(!fav)")
    }

    func openPlayer() {
        guard let kind = now?.player ?? runningPlayers.first ?? .some(.appleMusic),
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: kind.bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

struct MusicCompactLeading: View {
    @ObservedObject private var music = AppEnvironment.shared.music
    var body: some View {
        Group {
            if let art = music.artwork {
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    NotchColors.widgetRaised
                    Image(systemName: "music.note").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: 22, height: 22)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 6)
    }
}

struct MusicCompactTrailing: View {
    @ObservedObject private var music = AppEnvironment.shared.music
    var body: some View {
        PlaybackBars(playing: music.now?.isPlaying ?? false, tint: .white, count: 4, height: 12)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 8)
    }
}
