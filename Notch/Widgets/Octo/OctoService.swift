import Darwin
import Foundation

struct OctoAgent: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let kind: String
    let project: String
    let state: String
    let activity: String

    var needsYou: Bool { state == "paused" }
}

struct OctoSnapshot: Equatable, Sendable {
    var installed = true
    var incompatible = false
    var agents: [OctoAgent] = []

    func count(_ state: String) -> Int { agents.filter { $0.state == state }.count }
}

/// Lê os agentes do Octo (github.com/lucasmarujo/octo) direto neste Mac, sem alterar nada nele.
/// O Octo guarda cada agente em uma pasta e mantém um processo por agente, escutando só em
/// 127.0.0.1. É o mesmo caminho que o comando "octo ls" usa: cumprimentar e ler o estado.
enum OctoReader {
    private static let protocolVersion = 1
    private static let kindHello: UInt8 = 1
    private static let kindStatus: UInt8 = 65

    private struct Record: Decodable {
        struct Worktree: Decodable { let repo: String }
        let name: String
        let kind: String
        let cwd: String
        let worktree: Worktree?
    }

    private struct Runtime: Decodable {
        let port: UInt16
        let token: String
        let `protocol`: Int
    }

    private struct Status: Decodable {
        let state: String
        let activity: String?
    }

    private struct Hello: Encodable {
        let token: String
        let `protocol`: Int
    }

    static func read() -> OctoSnapshot {
        var snapshot = OctoSnapshot()
        let files = FileManager.default
        let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var home = support.appendingPathComponent("Octo")
        if !files.fileExists(atPath: home.path) { home = support.appendingPathComponent("orkai") }
        guard files.fileExists(atPath: home.path) else {
            snapshot.installed = false
            return snapshot
        }
        let folder = home.appendingPathComponent("agents")
        let names = (try? files.contentsOfDirectory(atPath: folder.path)) ?? []
        for id in names.sorted() where Int(id) != nil {
            let dir = folder.appendingPathComponent(id)
            // Quem já saiu não aparece.
            if files.fileExists(atPath: dir.appendingPathComponent("exit.json").path) { continue }
            guard let record: Record = decode(dir.appendingPathComponent("agent.json")),
                  let runtime: Runtime = decode(dir.appendingPathComponent("runtime.json")) else { continue }
            guard runtime.`protocol` == protocolVersion else {
                snapshot.incompatible = true
                continue
            }
            guard let status = status(runtime) else { continue }
            let project = URL(fileURLWithPath: record.worktree?.repo ?? record.cwd).lastPathComponent
            snapshot.agents.append(OctoAgent(id: id, name: record.name, kind: record.kind, project: project,
                                             state: status.state, activity: status.activity ?? ""))
        }
        let order = ["paused": 0, "working": 1, "done": 2, "idle": 3]
        snapshot.agents.sort { (order[$0.state] ?? 4) < (order[$1.state] ?? 4) }
        return snapshot
    }

    private static func decode<T: Decodable>(_ url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// Cada quadro: tamanho (4 bytes, little-endian), tipo (1 byte) e o JSON.
    private static func status(_ runtime: Runtime) -> Status? {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        var timeout = timeval(tv_sec: 1, tv_usec: 0)
        let timeSize = socklen_t(MemoryLayout<timeval>.size)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, timeSize)
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, timeSize)
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = runtime.port.bigEndian
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard connected == 0 else { return nil }

        guard let payload = try? JSONEncoder().encode(Hello(token: runtime.token, `protocol`: protocolVersion)) else { return nil }
        var frame = Data()
        var length = UInt32(payload.count + 1).littleEndian
        withUnsafeBytes(of: &length) { frame.append(contentsOf: $0) }
        frame.append(kindHello)
        frame.append(payload)
        let sent = frame.withUnsafeBytes { send(fd, $0.baseAddress, $0.count, 0) }
        guard sent == frame.count else { return nil }

        // Vem primeiro a apresentação do processo e em seguida o estado.
        for _ in 0..<4 {
            guard let header = receive(fd, count: 4) else { return nil }
            let size = header.reversed().reduce(0) { ($0 << 8) | Int($1) }
            guard size > 0, size <= 1_048_576, let body = receive(fd, count: size) else { return nil }
            if body.first == kindStatus {
                return try? JSONDecoder().decode(Status.self, from: Data(body.dropFirst()))
            }
        }
        return nil
    }

    private static func receive(_ fd: Int32, count: Int) -> [UInt8]? {
        var buffer = [UInt8](repeating: 0, count: count)
        var done = 0
        while done < count {
            let n = buffer.withUnsafeMutableBytes { recv(fd, $0.baseAddress! + done, count - done, 0) }
            guard n > 0 else { return nil }
            done += n
        }
        return buffer
    }
}
