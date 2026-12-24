import Foundation

/// Durações de referência, em segundos. Ponto único para ajustar o ritmo do aplicativo.
enum MotionTokens {
    static let hoverFeedback: Double = 0.10
    static let press: Double = 0.08
    static let cardHover: Double = 0.15
    static let categorySwitch: Double = 0.22
    static let widgetIn: Double = 0.25
    static let compactExpand: Double = 0.18
    static let open: Double = 0.38
    static let close: Double = 0.28
    static let widgetSwitch: Double = 0.22
    static let contentIn: Double = 0.26
    static let contentOut: Double = 0.12
    static let button: Double = 0.10
    static let activity: Double = 0.25
    static let reorder: Double = 0.30
    static let trackChange: Double = 0.30
    /// Tempo que a forma cresce antes de o conteúdo aparecer.
    static let revealLead: Double = 0.07
    /// Atraso entre a entrada de um widget e o seguinte.
    static let stagger: Double = 0.032
    /// Atraso entre a entrada de um ícone do Dock e o seguinte.
    static let iconStagger: Double = 0.018
}
