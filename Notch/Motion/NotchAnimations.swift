import SwiftUI

/// Escolhe a animação certa para cada troca de estado do notch.
enum NotchAnimations {
    static func animation(from: NotchState, to: NotchState, motion m: MotionSettings) -> Animation {
        switch (from, to) {
        case (_, .hovering), (.hovering, .collapsed), (.hovering, .compact):
            return SpringPresets.hover(m)
        case (_, .expanding), (_, .dragging), (.expanding, _):
            return SpringPresets.open(m)
        case (_, .collapsing):
            return .easeOut(duration: m.scaled(MotionTokens.contentOut))
        case (.collapsing, _):
            return SpringPresets.close(m)
        case (_, .temporaryActivity), (.temporaryActivity, _):
            return SpringPresets.activity(m)
        case (.collapsed, .compact), (.compact, .collapsed):
            return SpringPresets.compact(m)
        case (_, .editing), (.editing, _), (.expanded, .pinned), (.pinned, .expanded):
            return SpringPresets.widget(m)
        default:
            return SpringPresets.close(m)
        }
    }
}
