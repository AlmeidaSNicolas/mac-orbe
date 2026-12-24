import SwiftUI

/// Molas físicas usadas no aplicativo. Todas são interrompíveis:
/// uma nova interação parte da posição e da velocidade atuais.
enum SpringPresets {
    static let button = Animation.spring(response: 0.18, dampingFraction: 0.7)

    static func open(_ m: MotionSettings) -> Animation {
        if m.reduceMotion { return .easeOut(duration: 0.16) }
        return .spring(response: m.scaled(MotionTokens.open), dampingFraction: 1 - m.bounce)
    }

    /// Abertura em dois tempos: a largura dispara na frente e a altura "escorre" logo atrás,
    /// para o painel parecer um líquido saindo do notch e não um retângulo crescendo.
    static func openWidth(_ m: MotionSettings) -> Animation {
        if m.reduceMotion { return .easeOut(duration: 0.16) }
        return .spring(response: m.scaled(0.44), dampingFraction: min(1, 0.95 - m.bounce * 0.5))
    }

    static func openHeight(_ m: MotionSettings) -> Animation {
        if m.reduceMotion { return .easeOut(duration: 0.16) }
        return .spring(response: m.scaled(0.50), dampingFraction: min(1, 0.95 - m.bounce * 0.5))
    }

    /// Fechamento: a altura recolhe primeiro e a largura fecha em seguida.
    static func closeWidth(_ m: MotionSettings) -> Animation {
        if m.reduceMotion { return .easeOut(duration: 0.14) }
        return .spring(response: m.scaled(0.40), dampingFraction: 1)
    }

    static func closeHeight(_ m: MotionSettings) -> Animation {
        if m.reduceMotion { return .easeOut(duration: 0.14) }
        return .spring(response: m.scaled(0.34), dampingFraction: 1)
    }

    static func close(_ m: MotionSettings) -> Animation {
        if m.reduceMotion { return .easeOut(duration: 0.14) }
        return .spring(response: m.scaled(MotionTokens.close), dampingFraction: min(1, 1.02 - m.bounce * 0.45))
    }

    static func hover(_ m: MotionSettings) -> Animation {
        if m.reduceMotion { return .easeOut(duration: 0.08) }
        return .spring(response: m.scaled(MotionTokens.hoverFeedback * 1.8), dampingFraction: 0.72)
    }

    static func compact(_ m: MotionSettings) -> Animation {
        if m.reduceMotion || !m.sideAnimations { return .easeOut(duration: 0.12) }
        return .spring(response: m.scaled(MotionTokens.compactExpand * 1.7), dampingFraction: 1 - m.bounce * 0.9)
    }

    static func activity(_ m: MotionSettings) -> Animation {
        if m.reduceMotion { return .easeOut(duration: 0.16) }
        return .spring(response: m.scaled(MotionTokens.activity), dampingFraction: 1 - m.bounce)
    }

    static func widget(_ m: MotionSettings) -> Animation {
        if m.reduceMotion || !m.widgetTransitions { return .easeOut(duration: 0.12) }
        return .spring(response: m.scaled(MotionTokens.widgetSwitch), dampingFraction: 0.86)
    }

    static func reorder(_ m: MotionSettings) -> Animation {
        if m.reduceMotion { return .easeOut(duration: 0.12) }
        return .spring(response: m.scaled(MotionTokens.reorder), dampingFraction: 0.8)
    }
}
