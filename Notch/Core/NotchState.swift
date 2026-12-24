import Foundation

/// Máquina de estados do notch. Só o NotchManager troca de estado.
enum NotchState: String {
    /// Fechado, fundido ao notch físico.
    case collapsed
    /// Fechado, com uma atividade nas laterais (música, temporizador, agente).
    case compact
    /// O cursor chegou perto: pequena reação antes de abrir.
    case hovering
    /// A forma está crescendo; o conteúdo ainda não apareceu.
    case expanding
    /// Painel aberto.
    case expanded
    /// Painel aberto e fixado: não fecha ao tirar o cursor.
    case pinned
    /// Painel aberto no modo de edição de widgets.
    case editing
    /// Um arquivo está sendo arrastado para o notch.
    case dragging
    /// Aviso rápido que volta sozinho ao estado anterior.
    case temporaryActivity
    /// O conteúdo está sumindo antes de a forma encolher.
    case collapsing

    var showsExpandedContent: Bool { self == .expanded || self == .pinned || self == .editing }
    var isOpenFamily: Bool { showsExpandedContent || self == .expanding || self == .collapsing }
    var isClosedFamily: Bool { self == .collapsed || self == .compact || self == .hovering }
}
