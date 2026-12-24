import Foundation

/// Pastas locais do aplicativo. Nada sai do computador.
enum AppPaths {
    static let support: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("Notch", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func folder(_ name: String) -> URL {
        let url = support.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

/// Persistência simples em JSON, com escrita atômica fora da thread principal.
enum JSONStore {
    private static let queue = DispatchQueue(label: "notch.jsonstore", qos: .utility)

    static func load<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        let url = AppPaths.support.appendingPathComponent(name + ".json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    static func save<T: Encodable>(_ value: T, _ name: String) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(value) else { return }
        queue.async {
            let url = AppPaths.support.appendingPathComponent(name + ".json")
            try? data.write(to: url, options: .atomic)
        }
    }

    static func remove(_ name: String) {
        queue.async {
            try? FileManager.default.removeItem(at: AppPaths.support.appendingPathComponent(name + ".json"))
        }
    }
}
