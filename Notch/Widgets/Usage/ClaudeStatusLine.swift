import Foundation

/// Uma janela de uso do plano: quanto já foi gasto e quando renova.
struct UsageWindow: Equatable {
    var used: Double
    var resetsAt: Date
}

/// O que o Claude Code informou por último sobre uma conta.
struct UsageReading: Equatable {
    var fiveHour: UsageWindow?
    var week: UsageWindow?

    init?(_ data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        func window(_ key: String) -> UsageWindow? {
            guard let w = root[key] as? [String: Any], let used = w["used_percentage"] as? Double,
                  let reset = w["resets_at"] as? Double else { return nil }
            return UsageWindow(used: min(100, max(0, used)), resetsAt: Date(timeIntervalSince1970: reset))
        }
        fiveHour = window("five_hour")
        week = window("seven_day")
    }

    /// Uma sessão parada pode repetir um número antigo. Dentro da mesma janela o uso só cresce, então vale o maior.
    mutating func merge(over old: UsageReading) {
        func newest(_ new: UsageWindow?, _ old: UsageWindow?) -> UsageWindow? {
            guard let new, let old else { return new ?? old }
            let gap = new.resetsAt.timeIntervalSince(old.resetsAt)
            if abs(gap) > 60 { return gap > 0 ? new : old }
            return new.used >= old.used ? new : old
        }
        fiveHour = newest(fiveHour, old.fiveHour)
        week = newest(week, old.week)
    }
}

/// Liga e desliga a leitura do uso na status line do Claude Code.
/// Mexe só no campo `statusLine` do settings.json: o resto do arquivo fica byte a byte como estava.
enum ClaudeStatusLine {
    struct Failure: LocalizedError {
        var errorDescription: String? { "O settings.json desta conta não pôde ser lido. Confira o arquivo e tente de novo." }
    }

    /// Guarda só as porcentagens e os horários, depois passa tudo para a status line que a pessoa já usava.
    static let script = """
    #!/bin/sh
    # Criado pelo Mac Orbe. Guarda neste Mac só a porcentagem de uso do plano e o horário de renovação.
    # $1: conta. $2: status line que já existia, que continua rodando.
    payload=$(cat)
    dir=$(dirname "$0")
    tmp="$dir/.$1.$$"
    trap 'rm -f "$tmp"' EXIT
    if printf '%s' "$payload" | /usr/bin/plutil -extract rate_limits json -o "$tmp" - >/dev/null 2>&1; then
      mv -f "$tmp" "$dir/$1.json"
    fi
    if [ -n "$2" ]; then
      printf '%s' "$payload" | /bin/sh -c "$2"
    fi

    """

    static func isConnected(_ data: Data, script: String) -> Bool {
        (try? statusLine(data))?.map { ($0["command"] as? String)?.hasPrefix(quote(script) + " ") == true } ?? false
    }

    static func connect(_ data: Data, script: String, id: String) throws -> Data {
        var line = try statusLine(data) ?? [:]
        let previous = line["command"] as? String
        line["type"] = "command"
        line["command"] = ([script, id] + (previous.map { [$0] } ?? [])).map(quote).joined(separator: " ")
        return try replaceStatusLine(in: data, with: line)
    }

    static func disconnect(_ data: Data, script: String, id: String) throws -> Data {
        guard var line = try statusLine(data), let command = line["command"] as? String else { return data }
        let mine = quote(script) + " " + quote(id)
        guard command.hasPrefix(mine) else { return data }
        let rest = command.dropFirst(mine.count).trimmingCharacters(in: .whitespaces)
        guard rest.count > 2 else { return try replaceStatusLine(in: data, with: nil) }
        line["command"] = rest.dropFirst().dropLast().replacingOccurrences(of: "'\\''", with: "'")
        return try replaceStatusLine(in: data, with: line)
    }

    private static func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    private static func object(_ data: Data) throws -> [String: Any] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure() }
        return root
    }

    private static func statusLine(_ data: Data) throws -> [String: Any]? { try object(data)["statusLine"] as? [String: Any] }

    private static func replaceStatusLine(in data: Data, with value: [String: Any]?) throws -> Data {
        var expected = try object(data)
        expected["statusLine"] = value
        var bytes = [UInt8](data)
        let (open, members) = try scan(bytes)
        let text = try value.map {
            Data("\"statusLine\": ".utf8) + (try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys, .withoutEscapingSlashes]))
        }
        if let i = members.firstIndex(where: { $0.isStatusLine }) {
            if let text {
                bytes.replaceSubrange(members[i].range, with: text)
            } else if i + 1 < members.count {
                bytes.removeSubrange(members[i].range.lowerBound..<members[i + 1].range.lowerBound)
            } else {
                bytes.removeSubrange((i > 0 ? members[i - 1].range.upperBound : members[i].range.lowerBound)..<members[i].range.upperBound)
            }
        } else if let text {
            bytes.insert(contentsOf: Data("\n  ".utf8) + text + Data((members.isEmpty ? "\n" : ",").utf8), at: open + 1)
        }
        // Rede de segurança: se qualquer outra coisa mudou, não grava.
        let out = Data(bytes)
        guard NSDictionary(dictionary: try object(out)).isEqual(to: expected) else { throw Failure() }
        return out
    }

    /// Posição de cada campo do primeiro nível, da aspa da chave até o fim do valor. Espera JSON já validado.
    private static func scan(_ b: [UInt8]) throws -> (open: Int, members: [(isStatusLine: Bool, range: Range<Int>)]) {
        let quote = UInt8(ascii: "\""), space = Set(" \t\r\n".utf8)
        guard let open = b.firstIndex(where: { !space.contains($0) }), b[open] == UInt8(ascii: "{") else { throw Failure() }
        var members: [(isStatusLine: Bool, range: Range<Int>)] = []
        var depth = 0, start: Int?, end = open, inString = false, i = open + 1
        func close() {
            if let s = start { members.append((b[s...].starts(with: Array("\"statusLine\"".utf8)), s..<end)) }
            start = nil
        }
        while i < b.count {
            let c = b[i]
            if inString {
                if c == UInt8(ascii: "\\") { i += 1 } else if c == quote { inString = false }
            } else if depth == 0, c == UInt8(ascii: ",") || c == UInt8(ascii: "}") {
                close()
                if c == UInt8(ascii: "}") { return (open, members) }
                i += 1
                continue
            } else if c == quote {
                inString = true
            } else if c == UInt8(ascii: "{") || c == UInt8(ascii: "[") {
                depth += 1
            } else if c == UInt8(ascii: "}") || c == UInt8(ascii: "]") {
                depth -= 1
            }
            if !space.contains(c) {
                if start == nil { start = i }
                end = i + 1
            }
            i += 1
        }
        throw Failure()
    }
}
