import SwiftUI

/// Uma conta do Claude Code neste Mac. Cada pasta de configuração (~/.claude, ~/.claude-pessoal…) tem o próprio limite.
struct UsageAccount: Identifiable, Equatable {
    let folder: URL

    /// Nome da pasta sem o ponto: "claude", "claude-pessoal".
    var id: String { String(folder.lastPathComponent.dropFirst()) }
    var name: String { "Claude Code" }
    /// Diferencia contas com a mesma logo.
    var label: String { id == "claude" ? "padrão" : String(id.dropFirst("claude-".count)) }
    var settingsFile: URL { folder.appendingPathComponent("settings.json").resolvingSymlinksInPath() }
}

/// Uso do plano informado pelo próprio Claude Code à status line. Não lê credenciais nem conversas e não usa a rede.
final class UsageService: ObservableObject {
    /// Contas encontradas neste Mac.
    @Published private(set) var accounts: [UsageAccount] = []
    /// Contas que a pessoa escolheu mostrar.
    @Published private(set) var visible: [UsageAccount] = []
    @Published private(set) var readings: [String: UsageReading] = [:]
    @Published private(set) var errors: [String: String] = [:]
    /// Avisa o notch fechado de que a largura mudou.
    var onVisible: (() -> Void)?

    private let settings: AppSettings
    private let folder = AppPaths.folder("uso")
    private var watcher: DispatchSourceFileSystemObject?
    private var expiry: Timer?
    private var script: String { folder.appendingPathComponent("claude-statusline.sh").path }

    init(settings: AppSettings) { self.settings = settings }

    func start() {
        // Lê antes de mostrar: os anéis já nascem com o valor certo.
        load()
        sync()
        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in self?.load() }
        source.setCancelHandler { Darwin.close(fd) }
        source.resume()
        watcher = source
    }

    func setEnabled(_ account: UsageAccount, _ on: Bool) {
        settings.usageAccounts.removeAll { $0 == account.id }
        if on { settings.usageAccounts.append(account.id) }
        sync()
    }

    /// Deixa o settings.json de cada conta de acordo com as escolhas: liga as marcadas e desfaz as desmarcadas.
    func sync() {
        accounts = Self.discover()
        errors = [:]
        let chosen = Set(settings.usageAccounts)
        for account in accounts {
            do { try apply(account, on: chosen.contains(account.id)) } catch { errors[account.id] = error.localizedDescription }
        }
        visible = accounts.filter { chosen.contains($0.id) }
        onVisible?()
    }

    func eraseReadings() {
        for url in files() { try? FileManager.default.removeItem(at: url) }
        readings = [:]
    }

    /// Janela ainda válida. Depois da renovação o número antigo não vale mais, então volta vazio até chegar um novo.
    func window(_ account: UsageAccount, _ key: KeyPath<UsageReading, UsageWindow?>) -> UsageWindow? {
        readings[account.id]?[keyPath: key].flatMap { $0.resetsAt > Date() ? $0 : nil }
    }

    /// Largura que os anéis ocupam em cada lado da câmera.
    var sideWidth: CGFloat { CGFloat((visible.count + 1) / 2) * NotchSpacing.usageRing }

    private static func discover() -> [UsageAccount] {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let names = (try? FileManager.default.contentsOfDirectory(atPath: home.path)) ?? []
        return names.filter { $0 == ".claude" || $0.hasPrefix(".claude-") }.sorted()
            .map { UsageAccount(folder: home.appendingPathComponent($0, isDirectory: true)) }
            // "projects" só existe em pasta de configuração que o Claude Code já usou.
            .filter { FileManager.default.fileExists(atPath: $0.folder.appendingPathComponent("projects").path) }
    }

    private func apply(_ account: UsageAccount, on: Bool) throws {
        let fm = FileManager.default, file = account.settingsFile
        let exists = fm.fileExists(atPath: file.path)
        let old = exists ? try Data(contentsOf: file) : Data("{}\n".utf8)
        if on {
            try Data(ClaudeStatusLine.script.utf8).write(to: URL(fileURLWithPath: script), options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script)
        }
        guard ClaudeStatusLine.isConnected(old, script: script) != on else { return }
        let new = on ? try ClaudeStatusLine.connect(old, script: script, id: account.id)
                     : try ClaudeStatusLine.disconnect(old, script: script, id: account.id)
        guard new != old else { return }
        let mode = exists ? try fm.attributesOfItem(atPath: file.path)[.posixPermissions] : nil
        if on, exists {
            let backup = account.folder.appendingPathComponent("settings.json.antes-do-orbe")
            try old.write(to: backup, options: .atomic)
            if let mode { try fm.setAttributes([.posixPermissions: mode], ofItemAtPath: backup.path) }
        }
        try new.write(to: file, options: .atomic)
        if let mode { try fm.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path) }
    }

    private func files() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" && !$0.lastPathComponent.hasPrefix(".") }
    }

    private func load() {
        var next = readings
        for url in files() {
            guard let data = try? Data(contentsOf: url), var reading = UsageReading(data) else { continue }
            let id = url.deletingPathExtension().lastPathComponent
            if let old = readings[id] { reading.merge(over: old) }
            next[id] = reading
        }
        if next != readings { readings = next }
        scheduleExpiry()
    }

    /// Redesenha quando a próxima janela renovar, sem ficar consultando o relógio.
    private func scheduleExpiry() {
        expiry?.invalidate()
        let resets = readings.values.flatMap { [$0.fiveHour?.resetsAt, $0.week?.resetsAt] }.compactMap { $0 }
        guard let next = resets.filter({ $0 > Date() }).min() else { return }
        let timer = Timer(fire: next.addingTimeInterval(1), interval: 0, repeats: false) { [weak self] _ in
            self?.objectWillChange.send()
            self?.scheduleExpiry()
        }
        RunLoop.main.add(timer, forMode: .common)
        expiry = timer
    }
}
