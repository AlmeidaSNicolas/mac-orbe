import Foundation

struct UsageWindow: Equatable, Decodable {
    let usedPercentage: Double
    let resetsAt: Date

    private enum CodingKeys: String, CodingKey {
        case usedPercentage = "used_percentage"
        case resetsAt = "resets_at"
    }

    /// Uma sessão parada pode repetir um número antigo. Na mesma janela o uso só cresce, então vale o maior.
    static func newest(_ new: UsageWindow?, _ previous: UsageWindow?) -> UsageWindow? {
        guard let new, let previous else { return new ?? previous }
        let isSameWindow = abs(new.resetsAt.timeIntervalSince(previous.resetsAt)) <= 60
        if isSameWindow { return new.usedPercentage >= previous.usedPercentage ? new : previous }
        return new.resetsAt > previous.resetsAt ? new : previous
    }
}

struct UsageReading: Equatable, Decodable {
    let fiveHour: UsageWindow?
    let week: UsageWindow?

    private enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case week = "seven_day"
    }

    static func decode(_ data: Data) throws -> UsageReading {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try decoder.decode(UsageReading.self, from: data)
    }

    func merged(with previous: UsageReading) -> UsageReading {
        UsageReading(fiveHour: .newest(fiveHour, previous.fiveHour), week: .newest(week, previous.week))
    }
}
