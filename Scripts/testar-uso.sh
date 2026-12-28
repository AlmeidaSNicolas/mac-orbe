#!/bin/bash
# Confere a leitura do uso e a edição do settings.json do Claude Code, só com arquivos temporários.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

func check(_ ok: Bool, _ what: String) { if !ok { print("FALHOU: \(what)"); exit(1) } }
let dir = CommandLine.arguments[1] + "/pasta com espaço"
try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
let script = dir + "/claude-statusline.sh"
try FileManager.default.copyItem(atPath: "Notch/Resources/claude-statusline.sh", toPath: script)
let statusLine = ClaudeStatusLine(scriptPath: script, accountID: "claude-x")
try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script)

func command(_ d: Data) -> String? {
    ((try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["statusLine"] as? [String: Any])?["command"] as? String
}
func run(_ command: String, _ input: String) throws -> String {
    let p = Process(), i = Pipe(), o = Pipe()
    p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.arguments = ["-c", command]
    p.standardInput = i; p.standardOutput = o
    try p.run()
    i.fileHandleForWriting.write(Data(input.utf8)); try i.fileHandleForWriting.close()
    let out = o.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    check(p.terminationStatus == 0, "saída do script")
    return String(decoding: out, as: UTF8.self)
}

// Ligar e desligar devolve o arquivo ao que era, em qualquer posição do campo.
let line = #""statusLine": {"command":"printf 'it'\\''s \"%s\"' \"$(cat | wc -c | tr -d ' ')\"","padding":0,"type":"command"}"#
let samples = ["{}\n", "{\n  \"z\": [1, {\"statusLine\": 2}],\n  \"a\": \"},\\\"\"\n}\n",
               "{\n  \(line),\n  \"b\": 1.50\n}", "{\n  \"b\": 1.50,\n  \(line)\n}", "{ \(line) }", "{\r\n  \(line),\r\n  \"b\": 1\r\n}"]
for text in samples {
    let old = Data(text.utf8)
    let on = try statusLine.connect(to: old)
    check(statusLine.isConnected(in: on) && !statusLine.isConnected(in: old), "ligado: \(text)")
    let off = try statusLine.disconnect(from: on)
    if command(old) != nil { check(off == old, "volta idêntica: \(text)") }
    let same = NSDictionary(dictionary: try JSONSerialization.jsonObject(with: off) as! [String: Any])
        .isEqual(to: try JSONSerialization.jsonObject(with: old) as! [String: Any])
    check(same, "volta equivalente: \(text)")
}
for bad in ["", "[]", "{\"a\": 1", "// nota\n{}"] {
    check((try? statusLine.connect(to: Data(bad.utf8))) == nil, "recusa: \(bad)")
}

// O script guarda só o uso e a status line anterior recebe a entrada inteira.
let payload = #"{"cwd":"/segredo","rate_limits":{"five_hour":{"used_percentage":42.4,"resets_at":2000000000},"seven_day":{"used_percentage":7,"resets_at":2000500000}}}"#
let on = try statusLine.connect(to: Data(samples[2].utf8))
let direct = try run(command(Data(samples[2].utf8))!, payload)
check(try run(command(on)!, payload) == direct && direct.contains("it's"), "status line anterior")
let saved = try Data(contentsOf: URL(fileURLWithPath: dir + "/claude-x.json"))
check(!String(decoding: saved, as: UTF8.self).contains("segredo"), "só o uso é guardado")
_ = try run(command(try statusLine.connect(to: Data("{}".utf8)))!, #"{"cwd":"/"}"#)
check(try Data(contentsOf: URL(fileURLWithPath: dir + "/claude-x.json")) == saved, "sem rate_limits mantém o último")
check(try FileManager.default.contentsOfDirectory(atPath: dir).count == 2, "sem sobras temporárias")

// Leitura: número antigo não substitui o novo; janela nova substitui.
func reading(_ used: Double, _ reset: Int) throws -> UsageReading {
    try .decode(Data("{\"five_hour\":{\"used_percentage\":\(used),\"resets_at\":\(reset)}}".utf8))
}
let decoded = try UsageReading.decode(saved)
check(decoded.fiveHour?.usedPercentage == 42.4 && decoded.week?.usedPercentage == 7, "leitura")
let stale = try reading(10, 2_000_000_000).merged(with: reading(42, 2_000_000_000))
check(stale.fiveHour?.usedPercentage == 42, "número antigo")
let fresh = try reading(1, 2_000_018_000).merged(with: reading(42, 2_000_000_000))
check(fresh.fiveHour?.usedPercentage == 1, "janela nova")
print("Tudo certo.")
SWIFT
swiftc -o "$TMP/teste" Notch/Widgets/Usage/{ClaudeStatusLine,JSONFieldEditor,UsageReading}.swift "$TMP/main.swift"
"$TMP/teste" "$TMP"
