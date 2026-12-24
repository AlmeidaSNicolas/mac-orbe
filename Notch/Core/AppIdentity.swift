import AppKit

/// Descobre o aplicativo por trás de um nome de origem ("Claude Code", "ChatGPT"...) para mostrar
/// o ícone do app instalado neste Mac. O ícone vem do próprio sistema; nada é embutido no Notch.
enum AppIdentity {
    private static var cache: [String: NSImage] = [:]

    private static let known: [(needle: String, bundles: [String])] = [
        ("claude", ["com.anthropic.claudefordesktop"]),
        ("codex", ["com.openai.codex", "com.openai.chat"]),
        ("chatgpt", ["com.openai.chat", "com.openai.codex"]),
        ("openai", ["com.openai.chat", "com.openai.codex"]),
        ("cursor", ["com.todesktop.230313mzl4w4u92"]),
        ("discord", ["com.hnc.Discord"]),
        ("spotify", ["com.spotify.client"]),
        ("xcode", ["com.apple.dt.Xcode"]),
        ("whatsapp", ["net.whatsapp.WhatsApp"]),
    ]

    static func bundleID(forSource source: String) -> String? {
        let s = source.lowercased()
        for entry in known where s.contains(entry.needle) {
            if let id = entry.bundles.first(where: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }) {
                return id
            }
        }
        return nil
    }

    static func icon(bundleID: String?) -> NSImage? {
        guard let bundleID, !bundleID.isEmpty else { return nil }
        if let hit = cache[bundleID] { return hit }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        cache[bundleID] = image
        return image
    }

    static func isRunning(bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    /// Abre o aplicativo ou traz a janela existente para frente.
    static func open(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    static func firstInstalled(_ ids: [String]) -> String? {
        ids.first { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }
    }

    /// Ícone pela origem; se a origem não for conhecida, usa o app que enviou o evento.
    static func icon(forSource source: String, fallback bundleID: String?) -> NSImage? {
        icon(bundleID: Self.bundleID(forSource: source)) ?? icon(bundleID: bundleID)
    }
}
