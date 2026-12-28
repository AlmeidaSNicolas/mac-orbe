import SwiftUI

/// Cada pasta de configuração do Claude Code (~/.claude, ~/.claude-pessoal…) tem o próprio limite.
struct UsageAccount: Identifiable, Equatable {
    let folder: URL

    var id: String { String(folder.lastPathComponent.dropFirst()) }
    var name: String { "Claude Code" }
    var label: String { id == "claude" ? "padrão" : String(id.dropFirst("claude-".count)) }
    var settingsFile: URL { folder.appendingPathComponent("settings.json").resolvingSymlinksInPath() }
}

final class UsageService: ObservableObject {
    @Published private(set) var accounts: [UsageAccount] = []
    @Published private(set) var visible: [UsageAccount] = []
    @Published private(set) var readings: [String: UsageReading] = [:]
    @Published private(set) var errors: [String: String] = [:]
    var onVisible: (() -> Void)?

    private let settings: AppSettings
    private let folder = AppPaths.folder("uso")
    private var watcher: DispatchSourceFileSystemObject?
    private var expiry: Timer?
    private var scriptURL: URL { folder.appendingPathComponent("claude-statusline.sh") }

    init(settings: AppSettings) { self.settings = settings }

    func start() {
        // Antes do sync: anel criado vazio pode travar em zero durante o ensaio do painel.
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

    func sync() {
        accounts = Self.discover()
        errors = [:]
        let chosen = accounts.filter { settings.usageAccounts.contains($0.id) }
        let turnedOff = visible.filter { !chosen.contains($0) }
        // O settings.json pode ter chave de API: só abre o das contas ligadas e o das que acabaram de ser desligadas.
        for account in chosen + turnedOff {
            do { try apply(account, on: chosen.contains(account)) } catch { errors[account.id] = Self.message(for: error) }
        }
        visible = chosen
        onVisible?()
    }

    func eraseReadings() {
        for url in files() { try? FileManager.default.removeItem(at: url) }
        readings = [:]
    }

    /// Vazia depois da renovação, porque o número antigo deixa de valer.
    func window(_ account: UsageAccount, _ key: KeyPath<UsageReading, UsageWindow?>) -> UsageWindow? {
        readings[account.id]?[keyPath: key].flatMap { $0.resetsAt > Date() ? $0 : nil }
    }

    var itemWidth: CGFloat { NotchSpacing.usageRing + (settings.usagePercent ? NotchSpacing.usagePercent : 0) }

    var sideWidth: CGFloat { CGFloat((visible.count + 1) / 2) * itemWidth }

    private static func message(for error: Error) -> String {
        error is JSONFieldEditor.Failure ? "O settings.json desta conta não pôde ser lido. Confira o arquivo e tente de novo." : error.localizedDescription
    }

    private static func discover() -> [UsageAccount] {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let names = (try? FileManager.default.contentsOfDirectory(atPath: home.path)) ?? []
        return names.filter { $0 == ".claude" || $0.hasPrefix(".claude-") }.sorted()
            .map { UsageAccount(folder: home.appendingPathComponent($0, isDirectory: true)) }
            // "projects" só existe em pasta de configuração que o Claude Code já usou.
            .filter { FileManager.default.fileExists(atPath: $0.folder.appendingPathComponent("projects").path) }
    }

    private func apply(_ account: UsageAccount, on: Bool) throws {
        let statusLine = ClaudeStatusLine(scriptPath: scriptURL.path, accountID: account.id)
        let file = account.settingsFile
        let exists = FileManager.default.fileExists(atPath: file.path)
        let current = exists ? try Data(contentsOf: file) : Data("{}\n".utf8)

        if on { try installScript() }
        let updated = on ? try statusLine.connect(to: current) : try statusLine.disconnect(from: current)
        guard updated != current else { return }

        let permissions = exists ? try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] : nil
        if on, exists {
            try write(current, to: account.folder.appendingPathComponent("settings.json.antes-do-orbe"), permissions: permissions)
        }
        try write(updated, to: file, permissions: permissions)
    }

    /// O script fica fora do app para a status line continuar funcionando se o Mac Orbe mudar de pasta.
    private func installScript() throws {
        guard let source = Bundle.main.url(forResource: "claude-statusline", withExtension: "sh") else { throw CocoaError(.fileNoSuchFile) }
        try write(Data(contentsOf: source), to: scriptURL, permissions: 0o755)
    }

    private func write(_ data: Data, to url: URL, permissions: Any?) throws {
        try data.write(to: url, options: .atomic)
        if let permissions { try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path) }
    }

    private func files() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" && !$0.lastPathComponent.hasPrefix(".") }
    }

    private func load() {
        var next = readings
        for url in files() {
            guard let data = try? Data(contentsOf: url), let reading = try? UsageReading.decode(data) else { continue }
            let id = url.deletingPathExtension().lastPathComponent
            next[id] = readings[id].map(reading.merged) ?? reading
        }
        if next != readings { readings = next }
        scheduleExpiry()
    }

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
