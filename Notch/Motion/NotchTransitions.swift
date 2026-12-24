import SwiftUI

private struct BlurFade: ViewModifier {
    let radius: CGFloat
    let opacity: Double
    let scale: CGFloat
    func body(content: Content) -> some View {
        content.blur(radius: radius).opacity(opacity).scaleEffect(scale, anchor: .top)
    }
}

extension AnyTransition {
    /// Conteúdo do painel: aparece com desfoque e leve aproximação a partir do topo.
    static func notchContent(_ m: MotionSettings) -> AnyTransition {
        if m.reduceMotion { return .opacity }
        let insertion = AnyTransition.modifier(
            active: BlurFade(radius: 0, opacity: 0, scale: 0.97),
            identity: BlurFade(radius: 0, opacity: 1, scale: 1)
        ).animation(.easeOut(duration: m.scaled(MotionTokens.contentIn)))
        let removal = AnyTransition.modifier(
            active: BlurFade(radius: 0, opacity: 0, scale: 0.97),
            identity: BlurFade(radius: 0, opacity: 1, scale: 1)
        ).animation(.easeIn(duration: m.scaled(MotionTokens.contentOut)))
        return .asymmetric(insertion: insertion, removal: removal)
    }

    /// Conteúdo lateral do estado compacto.
    static func notchSide(_ m: MotionSettings) -> AnyTransition {
        if m.reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.6)).animation(.easeOut(duration: m.scaled(0.18)).delay(0.05)),
            removal: .opacity.animation(.easeIn(duration: 0.06))
        )
    }

    /// Troca de página de widgets.
    static func page(forward: Bool, _ m: MotionSettings) -> AnyTransition {
        if m.reduceMotion || !m.widgetTransitions { return .opacity }
        let dx: CGFloat = forward ? 28 : -28
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: dx)),
            removal: .opacity.combined(with: .offset(x: -dx))
        )
    }
}

/// Entrada escalonada dos widgets quando o painel abre.
struct StaggeredEntrance: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.panelRevealed) private var revealed

    func body(content: Content) -> some View {
        let m = MotionSettings.current
        content
            .opacity(shown ? 1 : 0.01)
            .offset(y: shown || m.reduceMotion ? 0 : -10 * m.intensity)
            .scaleEffect(shown || m.reduceMotion ? 1 : 0.95, anchor: .top)
            .onAppear { if revealed { enter(m) } }
            .onChange(of: revealed) { _, now in
                if now { enter(MotionSettings.current) } else {
                    // Volta à posição inicial depois que o painel já sumiu.
                    withAnimation(.linear(duration: 0.01).delay(m.scaled(MotionTokens.contentOut) + 0.05)) { shown = false }
                }
            }
    }

    private func enter(_ m: MotionSettings) {
        withAnimation(.spring(response: m.scaled(MotionTokens.widgetIn + 0.17), dampingFraction: 0.86)
            .delay(m.scaled(Double(min(index, 8)) * MotionTokens.stagger))) { shown = true }
    }
}

private struct PanelRevealedKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    /// Falso enquanto o painel está montado mas escondido.
    var panelRevealed: Bool {
        get { self[PanelRevealedKey.self] }
        set { self[PanelRevealedKey.self] = newValue }
    }
}

extension View {
    func staggeredEntrance(_ index: Int) -> some View { modifier(StaggeredEntrance(index: index)) }
}
