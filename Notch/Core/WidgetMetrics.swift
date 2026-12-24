import CoreGraphics

/// Altura de cada widget conforme o que ele tem para mostrar agora.
/// Um widget desconectado ocupa uma faixa baixa em vez de um cartão grande e vazio.
enum WidgetMetrics {
    /// Definido quando o aplicativo inicia; antes disso valem as alturas padrão.
    static weak var env: AppEnvironment?

    static let tall: CGFloat = 132
    static let media: CGFloat = 98
    static let appCard: CGFloat = 80
    static let dock: CGFloat = 86
    static let slim: CGFloat = 56
    static let editingMinimum: CGFloat = 96

    static func height(_ kind: WidgetKind) -> CGFloat {
        guard let env else { return tall }
        switch kind {
        case .music:
            return env.settings.musicEnabled && env.music.now != nil ? media : slim
        case .calendar:
            return env.settings.calendarEnabled && env.calendar.authorized ? tall : slim
        case .claude, .chatgpt, .whatsapp, .discord:
            return appCard
        case .shortcuts:
            return dock
        case .prompter:
            return 172
        default:
            return tall
        }
    }

    static func height(row: [WidgetInstance]) -> CGFloat {
        let h = row.map { height($0.kind) }.max() ?? tall
        if env?.manager.state == .editing { return max(h, editingMinimum) }
        return h
    }
}
