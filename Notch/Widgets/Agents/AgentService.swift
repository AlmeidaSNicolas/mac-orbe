import AppKit
import SwiftUI
import Network

enum AgentStatus: String {
    case running, waiting, processing, done, error

    init(raw: String) {
        switch raw.lowercased() {
        case "running", "working", "executing", "in_progress", "started": self = .running
        case "waiting", "needs_input", "awaiting", "confirm", "permission": self = .waiting
        case "processing", "thinking": self = .processing
        case "done", "completed", "finished", "success", "stopped": self = .done
        case "error", "failed", "failure": self = .error
        default: self = .running
        }
    }

    var title: String {
        switch self {
        case .running: return "Trabalhando"
        case .waiting: return "Aguardando você"
        case .processing: return "Processando"
        case .done: return "Concluído"
        case .error: return "Erro"
        }
    }

    var tint: Color {
        switch self {
        case .running, .processing: return NotchColors.blue
        case .waiting: return NotchColors.orange
        case .done: return NotchColors.green
        case .error: return NotchColors.red
        }
    }

    var symbol: String {
        switch self {
        case .running, .processing: return "sparkles"
        case .waiting: return "hand.raised.fill"
        case .done: return "checkmark.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    var isActive: Bool { self == .running || self == .processing }
}

struct AgentSession: Identifiable, Equatable {
    var id: String
    var source: String
    var status: AgentStatus
    var title: String
    var project: String?
    var progress: Double?
    var path: String?
    var bundleID: String?
    var updated = Date()
    var started = Date()

    var icon: NSImage? { AppIdentity.icon(forSource: source, fallback: bundleID) }
    /// Cor da marca quando a origem é conhecida (laranja do Claude); senão, a cor do estado.
    var accent: Color { source.lowercased().contains("claude") ? NotchColors.claude : status.tint }
    var header: String { [source, project].compactMap { $0 }.joined(separator: " · ") }
}

/// Protocolo local opcional para agentes de IA avisarem o Notch do que estão fazendo.
/// Escuta só em 127.0.0.1 e só mostra o que o agente enviou: nunca lê conversas,
/// credenciais nem inventa progresso.
///
///   POST http://127.0.0.1:47821/event
///   {"source":"Claude Code","status":"running","title":"Implementando interface","project":"Meu projeto","progress":null}
final class AgentService: ObservableObject {
    @Published private(set) var sessions: [AgentSession] = []
    @Published private(set) var listening = false
    @Published private(set) var lastError: String?

    private let settings: AppSettings
    private let activities: ActivityManager
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "notch.agents")
    private var sweep: Timer?

    init(settings: AppSettings, activities: ActivityManager) {
        self.settings = settings
        self.activities = activities
    }

    var port: Int { settings.agentsPort }

    func start() {
        stop()
        guard settings.agentsEnabled, let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: settings.agentsPort)) else { return }
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: nwPort)
        do {
            let l = try NWListener(using: params)
            l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
            l.stateUpdateHandler = { [weak self] state in
                DispatchQueue.main.async {
                    switch state {
                    case .ready: self?.listening = true; self?.lastError = nil
                    case .failed(let e): self?.listening = false; self?.lastError = e.localizedDescription
                    case .cancelled: self?.listening = false
                    default: break
                    }
                }
            }
            l.start(queue: queue)
            listener = l
        } catch {
            lastError = error.localizedDescription
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        listening = false
    }

    // MARK: - Servidor HTTP mínimo

    private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        read(conn, buffer: Data())
    }

    private func read(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, done, error in
            guard let self else { conn.cancel(); return }
            var buf = buffer
            if let data { buf.append(data) }
            if buf.count > 65_536 { self.respond(conn, 413, "{\"ok\":false}"); return }
            if let request = self.parse(buf) {
                self.route(conn, request)
            } else if done || error != nil {
                conn.cancel()
            } else {
                self.read(conn, buffer: buf)
            }
        }
    }

    private func parse(_ data: Data) -> (method: String, path: String, body: Data)? {
        guard let headerEnd = data.range(of: Data("\r\n\r\n".utf8)),
              let head = String(data: data[..<headerEnd.lowerBound], encoding: .utf8) else { return nil }
        let lines = head.components(separatedBy: "\r\n")
        let parts = lines.first?.split(separator: " ") ?? []
        guard parts.count >= 2 else { return nil }
        var length = 0
        for line in lines.dropFirst() where line.lowercased().hasPrefix("content-length:") {
            length = Int(line.dropFirst(15).trimmingCharacters(in: .whitespaces)) ?? 0
        }
        let body = data[headerEnd.upperBound...]
        guard body.count >= length else { return nil }
        return (String(parts[0]), String(parts[1]), Data(body.prefix(length)))
    }

    private func route(_ conn: NWConnection, _ r: (method: String, path: String, body: Data)) {
        if r.method == "GET", r.path == "/health" {
            respond(conn, 200, "{\"ok\":true,\"app\":\"Mac Otto\"}")
        } else if r.method == "GET", r.path.hasPrefix("/debug/") {
            #if DEBUG
            let cmd = String(r.path.dropFirst(7))
            DispatchQueue.main.async {
                let out = AppDelegate.debug(cmd.removingPercentEncoding ?? cmd)
                self.queue.async { self.respond(conn, 200, "{\"ok\":true,\"result\":\"\(out)\"}") }
            }
            #else
            respond(conn, 400, "{\"ok\":false}")
            #endif
        } else if r.method == "POST", r.path == "/event",
                  let json = try? JSONSerialization.jsonObject(with: r.body) as? [String: Any] {
            DispatchQueue.main.async { self.ingest(json) }
            respond(conn, 200, "{\"ok\":true}")
        } else {
            respond(conn, 400, "{\"ok\":false}")
        }
    }

    private func respond(_ conn: NWConnection, _ code: Int, _ body: String) {
        let text = "HTTP/1.1 \(code) \(code == 200 ? "OK" : "Error")\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        conn.send(content: Data(text.utf8), completion: .contentProcessed { _ in conn.cancel() })
    }

    // MARK: - Eventos

    func ingest(_ json: [String: Any]) {
        guard settings.agentsEnabled else { return }
        func text(_ key: String, _ limit: Int = 120) -> String? {
            (json[key] as? String).map { String($0.prefix(limit)) }.flatMap { $0.isEmpty ? nil : $0 }
        }
        let source = text("source", 40) ?? "Agente"
        let project = text("project", 60)
        let rawStatus = (text("status", 30) ?? "running").lowercased()
        let id = text("session", 80) ?? (source + "|" + (project ?? ""))
        // "ended" tira a sessão da lista sem aviso (por exemplo, quando o agente é fechado).
        if ["ended", "closed", "remove"].contains(rawStatus) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { sessions.removeAll { $0.id == id } }
            updateLive()
            return
        }
        let status = AgentStatus(raw: rawStatus)
        var session = AgentSession(id: id, source: source, status: status,
                                   title: text("title") ?? text("message") ?? status.title, project: project)
        if let p = json["progress"] as? Double, p >= 0, p <= 1 { session.progress = p }
        session.path = text("path", 500)
        session.bundleID = text("bundleId", 120) ?? sessions.first(where: { $0.id == id })?.bundleID
        if session.path == nil { session.path = sessions.first(where: { $0.id == id })?.path }

        let previous = sessions.first { $0.id == id }
        if let previous, previous.status.isActive, status.isActive { session.started = previous.started }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            sessions.removeAll { $0.id == id }
            sessions.insert(session, at: 0)
            if sessions.count > 8 { sessions = Array(sessions.prefix(8)) }
        }
        updateLive()
        scheduleSweep()

        guard previous?.status != status || status == .done || status == .error else { return }
        let header = session.header
        switch status {
        case .done, .error, .waiting:
            if status == .done { SoundService.play(.done) }
            activities.post(TemporaryActivity(symbol: status.symbol, tint: status.tint, title: header,
                subtitle: session.title, actionTitle: "Abrir", action: { [weak self] in self?.open(session) },
                duration: status == .waiting ? 8 : 6, icon: session.icon))
        case .running, .processing:
            break
        }
    }

    private func updateLive() {
        if sessions.contains(where: { $0.status.isActive || $0.status == .waiting }) {
            activities.setLive(LiveActivity(id: "agents", priority: 20,
                                            leading: AnyView(AgentCompactLeading()),
                                            trailing: AnyView(AgentCompactTrailing()),
                                            kind: .agents))
        } else {
            activities.removeLive("agents")
        }
    }

    /// Sessões "trabalhando" sem notícia há 30 minutos saem da lista, para não mostrar atividade que não existe mais.
    private func scheduleSweep() {
        sweep?.invalidate()
        guard sessions.contains(where: { $0.status.isActive }) else { return }
        let t = Timer(timeInterval: 300, repeats: true) { [weak self] _ in
            guard let self else { return }
            let cutoff = Date().addingTimeInterval(-1800)
            self.sessions.removeAll { $0.status.isActive && $0.updated < cutoff }
            self.updateLive()
            if !self.sessions.contains(where: { $0.status.isActive }) { self.sweep?.invalidate() }
        }
        t.tolerance = 60
        RunLoop.main.add(t, forMode: .common)
        sweep = t
    }

    func open(_ session: AgentSession) {
        if let id = session.bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        var isDir: ObjCBool = false
        if let path = session.path, FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
    }

    func dismiss(_ session: AgentSession) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { sessions.removeAll { $0.id == session.id } }
        updateLive()
    }

    func clearFinished() {
        withAnimation { sessions.removeAll { !$0.status.isActive && $0.status != .waiting } }
        updateLive()
    }

    var primary: AgentSession? {
        sessions.first { $0.status == .waiting } ?? sessions.first { $0.status.isActive }
    }

    var activeCount: Int { sessions.filter { $0.status.isActive || $0.status == .waiting }.count }
}

struct AgentCompactLeading: View {
    @ObservedObject private var agents = AppEnvironment.shared.agents
    var body: some View {
        let s = agents.primary
        HStack(spacing: 5) {
            if let icon = s?.icon {
                Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit)
                    .frame(width: 19, height: 19)
                    .overlay(alignment: .bottomTrailing) {
                        if s?.status == .waiting {
                            Circle().fill(NotchColors.orange).frame(width: 7, height: 7)
                                .overlay(Circle().strokeBorder(Color.black, lineWidth: 1.5))
                                .offset(x: 2, y: 1)
                        }
                    }
            } else {
                Image(systemName: s?.status.symbol ?? "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(s?.status.tint ?? NotchColors.blue)
            }
            if agents.activeCount > 1 {
                Text("\(agents.activeCount)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(NotchColors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 6)
        .accessibilityLabel(s.map { "\($0.header): \($0.title)" } ?? "Agente")
    }
}

struct AgentCompactTrailing: View {
    @ObservedObject private var agents = AppEnvironment.shared.agents
    var body: some View {
        let s = agents.primary
        Group {
            if let p = s?.progress {
                RingGauge(progress: p, tint: NotchColors.blue, lineWidth: 2.5).frame(width: 14, height: 14)
            } else if s?.status == .waiting {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NotchColors.orange)
            } else {
                // Indicador de estado, não de progresso. Dois quadros por segundo para gastar quase nada.
                TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                    let step = Int(ctx.date.timeIntervalSinceReferenceDate * 2) % 3
                    HStack(spacing: 3) {
                        ForEach(0..<3, id: \.self) { i in
                            Circle().fill((i == step ? (s?.accent ?? .white) : Color.white.opacity(0.3))).frame(width: 3.5, height: 3.5)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 8)
    }
}
