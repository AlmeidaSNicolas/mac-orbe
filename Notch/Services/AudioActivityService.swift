import AppKit
import ApplicationServices
import CoreAudio
import SwiftUI

/// Sabe quais aplicativos estão usando o microfone ou tocando som agora, pela API pública do Core Audio
/// (lista de processos de áudio do macOS 14.2+). Não escuta nem grava nada: só lê "está usando" ou "não está".
/// Com isso o Notch mostra quando o Discord está com o microfone aberto e pode pausar a música
/// durante chamadas ou quando um vídeo começa no navegador, se o usuário ligar essas opções.
final class AudioActivityService: ObservableObject {
    @Published private(set) var discordRunning = false
    @Published private(set) var discordMicInUse = false
    @Published private(set) var browserPlaying = false
    /// Aumenta a cada comando enviado ao Discord, para a animação de resposta.
    @Published private(set) var discordPulse = 0
    @Published private(set) var lastDiscordAction: String?

    private let settings: AppSettings
    private let activities: ActivityManager
    private let music: MusicService
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var browserQuietSince: Date?
    private var pausedFor: String?

    static let discordBundle = "com.hnc.Discord"
    private static let browserPrefixes = ["com.google.Chrome", "com.apple.WebKit", "com.apple.Safari", "company.thebrowser.Browser",
                                          "org.mozilla.firefox", "com.microsoft.edgemac", "com.brave.Browser"]

    init(settings: AppSettings, activities: ActivityManager, music: MusicService) {
        self.settings = settings
        self.activities = activities
        self.music = music
    }

    func start() {
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.reschedule() })
        }
        reschedule()
    }

    /// Só consulta o sistema quando há motivo: Discord aberto ou alguma automação de música ligada.
    func reschedule() {
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.discordBundle).isEmpty
        if running != discordRunning { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { discordRunning = running } }
        let needed = running || settings.pauseMusicOnVideo
        if needed, timer == nil {
            let t = Timer(timeInterval: settings.ecoMode ? 5 : 2.5, repeats: true) { [weak self] _ in self?.poll() }
            t.tolerance = 0.8
            RunLoop.main.add(t, forMode: .common)
            timer = t
            poll()
        } else if !needed, timer != nil {
            timer?.invalidate()
            timer = nil
            apply(mic: false, browser: false)
        }
    }

    private func poll() {
        var mic = false
        var browser = false
        for p in Self.audioProcesses() {
            if p.input, p.bundle.hasPrefix(Self.discordBundle) { mic = true }
            if p.output, Self.browserPrefixes.contains(where: p.bundle.hasPrefix) { browser = true }
        }
        apply(mic: mic, browser: browser)
    }

    private func apply(mic: Bool, browser: Bool) {
        if mic != discordMicInUse {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { discordMicInUse = mic }
            if mic {
                activities.setLive(LiveActivity(id: "discord", priority: 15,
                                                leading: AnyView(DiscordCompactLeading()),
                                                trailing: AnyView(DiscordCompactTrailing()), kind: .discord))
                if settings.pauseMusicOnCalls { pauseMusic(for: "call") }
            } else {
                activities.removeLive("discord")
                if pausedFor == "call" { resumeMusic() }
            }
        }
        // O som do navegador some por instantes entre vídeos; só considera parado depois de alguns segundos.
        if browser {
            browserQuietSince = nil
            if !browserPlaying {
                browserPlaying = true
                if settings.pauseMusicOnVideo { pauseMusic(for: "video") }
            }
        } else if browserPlaying {
            if browserQuietSince == nil { browserQuietSince = Date() }
            if Date().timeIntervalSince(browserQuietSince ?? Date()) >= 5 {
                browserPlaying = false
                browserQuietSince = nil
                if pausedFor == "video", settings.resumeMusicAfter { resumeMusic() } else if pausedFor == "video" { pausedFor = nil }
            }
        }
    }

    private func pauseMusic(for reason: String) {
        guard pausedFor == nil, music.pauseForInterruption() else { return }
        pausedFor = reason
    }

    private func resumeMusic() {
        pausedFor = nil
        guard settings.resumeMusicAfter else { music.forgetInterruption(); return }
        music.resumeAfterInterruption()
    }

    // MARK: - Core Audio

    private struct AudioProcess { var bundle: String; var input: Bool; var output: Bool }

    private static func audioProcesses() -> [AudioProcess] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }

        func flag(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
            var a = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var value: UInt32 = 0
            var s = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectGetPropertyData(id, &a, 0, nil, &s, &value) == noErr && value != 0
        }
        var result: [AudioProcess] = []
        for id in ids {
            let input = flag(id, kAudioProcessPropertyIsRunningInput)
            let output = flag(id, kAudioProcessPropertyIsRunningOutput)
            guard input || output else { continue }
            var b = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var cf: Unmanaged<CFString>?
            var cs = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(id, &b, 0, nil, &cs, &cf) == noErr, let name = cf?.takeRetainedValue() as String? else { continue }
            result.append(AudioProcess(bundle: name, input: input, output: output))
        }
        return result
    }

    // MARK: - Comandos do Discord

    enum DiscordCommand {
        case mute, deafen
        /// Atalhos padrão do Discord no macOS: ⌘⇧M e ⌘⇧D.
        var keyCode: CGKeyCode { self == .mute ? 0x2E : 0x02 }
        var title: String { self == .mute ? "Microfone alternado" : "Áudio alternado" }
    }

    var canSendKeys: Bool { AXIsProcessTrusted() }

    /// Envia o atalho direto para o Discord, sem trazer a janela para frente.
    /// O Discord não informa o estado, então isto é sempre um "alternar", nunca um estado confirmado.
    func send(_ command: DiscordCommand) {
        guard AXIsProcessTrusted() else {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
            lastDiscordAction = "Permita a Acessibilidade para o Mac Otto"
            return
        }
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.discordBundle).first else { return }
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: command.keyCode, keyDown: down)
            event?.flags = [.maskCommand, .maskShift]
            event?.postToPid(app.processIdentifier)
        }
        if settings.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now) }
        lastDiscordAction = command.title
        discordPulse += 1
        let stamp = discordPulse
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            if self?.discordPulse == stamp { withAnimation(.easeOut(duration: 0.2)) { self?.lastDiscordAction = nil } }
        }
    }

    func openDiscord() { AppIdentity.open(bundleID: Self.discordBundle) }
}

struct DiscordCompactLeading: View {
    var body: some View {
        Group {
            if let icon = AppIdentity.icon(bundleID: AudioActivityService.discordBundle) {
                Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit).frame(width: 19, height: 19)
            } else {
                Image(systemName: "headphones").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 6)
        .accessibilityLabel("Discord com o microfone em uso")
    }
}

struct DiscordCompactTrailing: View {
    @ObservedObject private var audio = AppEnvironment.shared.audio
    var body: some View {
        Image(systemName: "mic.fill")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(NotchColors.green)
            .symbolEffect(.bounce, value: audio.discordPulse)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 8)
    }
}
