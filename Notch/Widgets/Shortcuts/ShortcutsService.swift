import AppKit
import SwiftUI

struct ShortcutItem: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case app, folder, link, shortcut }
    var id = UUID()
    var kind: Kind
    var name: String
    /// Caminho (app ou pasta), URL (link) ou nome do atalho do aplicativo Atalhos.
    var target: String
    var bundleID: String?
}

struct ShortcutGroup: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var items: [ShortcutItem]
}

/// Central de atalhos: aplicativos, pastas, links e atalhos do aplicativo Atalhos.
final class ShortcutsService: ObservableObject {
    @Published var groups: [ShortcutGroup] { didSet { JSONStore.save(groups, "shortcuts") } }
    @Published var currentGroup = 0
    @Published private(set) var running = Set<String>()
    @Published private(set) var availableShortcuts: [String] = []
    private var icons: [String: NSImage] = [:]
    private var observers: [NSObjectProtocol] = []

    init() {
        groups = JSONStore.load([ShortcutGroup].self, "shortcuts").flatMap { $0.isEmpty ? nil : $0 } ?? ShortcutsService.defaults()
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.refreshRunning() })
        }
        refreshRunning()
    }

    /// Monta os grupos iniciais só com os aplicativos que existem neste Mac.
    static func defaults() -> [ShortcutGroup] {
        func apps(_ ids: [String]) -> [ShortcutItem] {
            ids.compactMap { id in
                guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
                return ShortcutItem(kind: .app, name: FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""),
                                    target: url.path, bundleID: id)
            }
        }
        let favorites = apps(["com.apple.finder", "com.apple.Safari", "com.google.Chrome", "com.apple.Terminal", "com.apple.dt.Xcode",
                              "md.obsidian", "com.figma.Desktop", "com.spotify.client", "com.apple.Notes", "com.apple.iCal"])
        let dev = apps(["com.apple.Terminal", "com.apple.dt.Xcode", "com.anthropic.claudefordesktop", "com.openai.chat", "com.openai.codex",
                        "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "com.github.GitHubClient"])
        let ai = apps(["com.anthropic.claudefordesktop", "com.openai.chat", "com.openai.codex"])
        let design = apps(["com.figma.Desktop", "com.adobe.Photoshop", "com.adobe.illustrator", "com.lemon.lvoverseas", "com.apple.Preview"])
        let study = apps(["md.obsidian", "com.apple.Safari", "notion.id", "com.apple.Notes", "com.apple.iBooksX"])
        let talk = apps(["net.whatsapp.WhatsApp", "com.hnc.Discord", "com.tinyspeck.slackmacgap", "com.apple.MobileSMS", "com.apple.mail", "com.apple.FaceTime"])
        let fun = apps(["com.spotify.client", "com.apple.Music", "com.apple.TV", "com.hnc.Discord", "com.apple.podcasts"])
        return [
            ShortcutGroup(name: "Favoritos", items: favorites),
            ShortcutGroup(name: "Desenvolvimento", items: dev),
            ShortcutGroup(name: "IA", items: ai),
            ShortcutGroup(name: "Design", items: design),
            ShortcutGroup(name: "Estudos", items: study),
            ShortcutGroup(name: "Comunicação", items: talk),
            ShortcutGroup(name: "Entretenimento", items: fun),
        ].filter { !$0.items.isEmpty }
    }

    var safeGroup: Int { min(max(0, currentGroup), max(0, groups.count - 1)) }
    var items: [ShortcutItem] { groups.isEmpty ? [] : groups[safeGroup].items }

    private func refreshRunning() {
        let ids = Set(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.bundleIdentifier))
        if ids != running { running = ids }
    }

    func isRunning(_ item: ShortcutItem) -> Bool { item.bundleID.map(running.contains) ?? false }

    func icon(for item: ShortcutItem) -> NSImage {
        if let cached = icons[item.target] { return cached }
        let image: NSImage
        switch item.kind {
        case .app, .folder: image = NSWorkspace.shared.icon(forFile: item.target)
        case .link: image = NSImage(systemSymbolName: "link", accessibilityDescription: nil) ?? NSImage()
        case .shortcut: image = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil) ?? NSImage()
        }
        icons[item.target] = image
        return image
    }

    // MARK: - Ações

    func open(_ item: ShortcutItem) {
        switch item.kind {
        case .app:
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: item.target), configuration: NSWorkspace.OpenConfiguration())
        case .folder:
            NSWorkspace.shared.open(URL(fileURLWithPath: item.target))
        case .link:
            if let url = URL(string: item.target) { NSWorkspace.shared.open(url) }
        case .shortcut:
            // Linha de comando pública do aplicativo Atalhos.
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = ["run", item.target]
            try? p.run()
        }
    }

    /// Abre todos os itens do grupo de uma vez (um "ambiente" de trabalho).
    func openAll() { items.forEach(open) }

    func add(url: URL) {
        guard !groups.isEmpty else { return }
        var item: ShortcutItem
        if url.isFileURL {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return }
            let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            if url.pathExtension == "app" {
                item = ShortcutItem(kind: .app, name: name, target: url.path, bundleID: Bundle(url: url)?.bundleIdentifier)
            } else if isDir.boolValue {
                item = ShortcutItem(kind: .folder, name: name, target: url.path)
            } else { return }
        } else {
            item = ShortcutItem(kind: .link, name: url.host ?? url.absoluteString, target: url.absoluteString)
        }
        guard !groups[safeGroup].items.contains(where: { $0.target == item.target }) else { return }
        item.id = UUID()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { groups[safeGroup].items.append(item) }
    }

    func addShortcut(named name: String) {
        guard !groups.isEmpty else { return }
        groups[safeGroup].items.append(ShortcutItem(kind: .shortcut, name: name, target: name))
    }

    func remove(_ item: ShortcutItem) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { groups[safeGroup].items.removeAll { $0.id == item.id } }
    }

    func move(_ item: ShortcutItem, by delta: Int) {
        var list = groups[safeGroup].items
        guard let i = list.firstIndex(of: item) else { return }
        let j = min(max(0, i + delta), list.count - 1)
        guard i != j else { return }
        list.move(fromOffsets: IndexSet(integer: i), toOffset: j > i ? j + 1 : j)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { groups[safeGroup].items = list }
    }

    func addGroup(named name: String) {
        groups.append(ShortcutGroup(name: name, items: []))
        currentGroup = groups.count - 1
    }

    func renameCurrentGroup(to name: String) {
        guard !groups.isEmpty else { return }
        groups[safeGroup].name = name
    }

    func move(_ item: ShortcutItem, toGroup index: Int) {
        guard groups.indices.contains(index), index != safeGroup else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            groups[safeGroup].items.removeAll { $0.id == item.id }
            if !groups[index].items.contains(where: { $0.target == item.target }) { groups[index].items.append(item) }
        }
    }

    func removeCurrentGroup() {
        guard groups.count > 1 else { return }
        groups.remove(at: safeGroup)
        currentGroup = 0
    }

    /// Escolhe um aplicativo ou uma pasta pelo painel padrão do macOS.
    func pickAndAdd() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Adicionar"
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK { panel.urls.forEach(add(url:)) }
    }

    func loadAvailableShortcuts() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let p = Process()
            let pipe = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = ["list"]
            p.standardOutput = pipe
            p.standardError = Pipe()
            guard (try? p.run()) != nil else { return }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let names = String(data: data, encoding: .utf8)?.split(separator: "\n").map(String.init) ?? []
            DispatchQueue.main.async { self?.availableShortcuts = names }
        }
    }
}
