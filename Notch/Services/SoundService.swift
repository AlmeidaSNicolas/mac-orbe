import AppKit

/// Sons curtos gerados no próprio aplicativo (nenhum arquivo de áudio de terceiros).
enum NotchSound: CaseIterable {
    case open, close, done

    /// Trechos de senoide: (frequência inicial, frequência final, duração em segundos).
    fileprivate var notes: [(Double, Double, Double)] {
        switch self {
        case .open: return [(430, 640, 0.085)]
        case .close: return [(560, 380, 0.075)]
        case .done: return [(659, 659, 0.09), (880, 880, 0.2)]
        }
    }
}

enum SoundService {
    private static let queue = DispatchQueue(label: "notch.sons", qos: .userInteractive)
    private static var cache: [NotchSound: NSSound] = [:]

    /// Gera os sons antes do primeiro uso, para a abertura não esperar por eles.
    static func prepare() {
        for s in NotchSound.allCases where cache[s] == nil { cache[s] = NSSound(data: wav(s.notes)) }
    }

    static func play(_ sound: NotchSound) {
        let settings = AppEnvironment.shared.settings
        guard settings.soundsEnabled else { return }
        if cache[sound] == nil { cache[sound] = NSSound(data: wav(sound.notes)) }
        guard let s = cache[sound] else { return }
        let volume = Float(max(0.02, min(1, settings.soundsVolume)))
        // Acordar a saída de áudio leva dezenas de milissegundos: fora da thread que desenha a animação.
        queue.async {
            if s.isPlaying { s.stop() }
            s.volume = volume
            s.play()
        }
    }

    /// Monta um WAV mono de 16 bits na memória.
    private static func wav(_ notes: [(Double, Double, Double)]) -> Data {
        let rate = 44_100.0
        var samples: [Int16] = []
        for (f0, f1, dur) in notes {
            let n = Int(dur * rate)
            var phase = 0.0
            for i in 0..<n {
                let t = Double(i) / Double(n)
                let f = f0 + (f1 - f0) * t
                phase += 2 * .pi * f / rate
                // Ataque curto e queda exponencial, para soar como um toque e não um bipe.
                let env = min(1, Double(i) / (0.006 * rate)) * exp(-4.2 * t)
                let v = (sin(phase) + 0.25 * sin(phase * 2)) * env * 0.5
                samples.append(Int16(max(-1, min(1, v)) * 32_000))
            }
        }
        var d = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36) + bytes)
        d.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(UInt32(rate)); put(UInt32(rate) * 2); put(UInt16(2)); put(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); put(bytes)
        for s in samples { put(s) }
        return d
    }
}
