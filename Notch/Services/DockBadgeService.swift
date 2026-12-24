import AppKit
import ApplicationServices
import SwiftUI

/// Lê os contadores vermelhos dos aplicativos no Dock (Discord, WhatsApp, ChatGPT...) pela API pública
/// de Acessibilidade. Só lê o número que o próprio macOS já mostra: nunca o conteúdo das mensagens.
/// Fica desligado até o usuário ligar, e só então o macOS pede a permissão de Acessibilidade.
final class DockBadgeService: ObservableObject {
    /// Caminho do aplicativo -> texto do contador ("3", "•").
    @Published private(set) var badges: [String: String] = [:]
    @Published private(set) var trusted = AXIsProcessTrusted()

    private let settings: AppSettings
    private let activities: ActivityManager
    private var timer: Timer?
    private let queue = DispatchQueue(label: "notch.dockbadges", qos: .utility)
    private var primed = false
    private var busy = false

    init(settings: AppSettings, activities: ActivityManager) {
        self.settings = settings
        self.activities = activities
    }

    func setEnabled(_ on: Bool) {
        settings.appBadgesEnabled = on
        if on, !AXIsProcessTrusted() {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
        start()
    }

    func start() {
        timer?.invalidate()
        timer = nil
        primed = false
        guard settings.appBadgesEnabled else {
            if !badges.isEmpty { badges = [:] }
            return
        }
        let t = Timer(timeInterval: settings.ecoMode ? 10 : 4, repeats: true) { [weak self] _ in self?.poll() }
        t.tolerance = 1.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
        poll()
    }

    func badge(forPath path: String) -> String? { badges[path] }

    private func poll() {
        let ok = AXIsProcessTrusted()
        if ok != trusted { trusted = ok }
        guard ok, !busy,
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return }
        busy = true
        let pid = dock.processIdentifier
        queue.async { [weak self] in
            let found = DockBadgeService.readBadges(pid: pid)
            DispatchQueue.main.async {
                self?.busy = false
                self?.apply(found)
            }
        }
    }

    private static func readBadges(pid: pid_t) -> [String: String] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.6)
        func children(_ el: AXUIElement) -> [AXUIElement] {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(el, kAXChildrenAttribute as CFString, &value) == .success else { return [] }
            return (value as? [AXUIElement]) ?? []
        }
        var result: [String: String] = [:]
        for list in children(app) {
            for item in children(list) {
                var label: CFTypeRef?
                guard AXUIElementCopyAttributeValue(item, "AXStatusLabel" as CFString, &label) == .success,
                      let text = label as? String, !text.isEmpty else { continue }
                var urlRef: CFTypeRef?
                guard AXUIElementCopyAttributeValue(item, kAXURLAttribute as CFString, &urlRef) == .success,
                      let url = urlRef as? URL else { continue }
                result[url.path] = String(text.prefix(4))
            }
        }
        return result
    }

    private func apply(_ found: [String: String]) {
        let old = badges
        if found != old { badges = found }
        defer { primed = true }
        // A primeira leitura só registra o que já estava lá, sem avisar.
        guard primed, !settings.pauseActivities else { return }
        let front = NSWorkspace.shared.frontmostApplication?.bundleURL?.path
        for (path, text) in found where path != front {
            let now = Int(text) ?? 1
            let before = old[path].map { Int($0) ?? 1 } ?? 0
            guard now > before, let id = Bundle(path: path)?.bundleIdentifier,
                  settings.badgeAlertBundles.contains(id) else { continue }
            let name = FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
            let count = Int(text)
            activities.post(TemporaryActivity(
                symbol: "bell.badge.fill", tint: NotchColors.red, title: name,
                subtitle: count.map { $0 == 1 ? "1 notificação nova" : "\($0) notificações" } ?? "Notificação nova",
                actionTitle: "Abrir",
                action: { NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: NSWorkspace.OpenConfiguration()) },
                duration: 4, icon: NSWorkspace.shared.icon(forFile: path)))
        }
    }
}
