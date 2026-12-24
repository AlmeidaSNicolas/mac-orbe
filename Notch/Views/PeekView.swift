import SwiftUI

/// Posição do cursor dentro da janela do notch, para o brilho da borda.
/// Fica separada do NotchManager para que mover o mouse não redesenhe o painel inteiro.
final class PointerGlow: ObservableObject {
    @Published var point: CGPoint?
    /// Último ponto conhecido, para o brilho sumir no lugar em vez de pular.
    private(set) var last = CGPoint.zero

    func set(_ p: CGPoint?) {
        if let p { last = p }
        if p != point { point = p }
    }
}

/// Reflexo na borda do painel que acompanha o cursor.
struct PointerGlowOverlay: View {
    @ObservedObject var glow: PointerGlow
    let shape: DynamicNotchShape

    var body: some View {
        let c = NotchManager.canvas
        let p = glow.point ?? glow.last
        let center = UnitPoint(x: p.x / c.width, y: p.y / c.height)
        ZStack {
            shape.fill(RadialGradient(colors: [Color.white.opacity(0.055), .clear], center: center, startRadius: 0, endRadius: 190))
            shape.stroke(RadialGradient(colors: [Color.white.opacity(0.8), Color.white.opacity(0.18), .clear],
                                        center: center, startRadius: 0, endRadius: 170), lineWidth: 1.3)
        }
        .blendMode(.plusLighter)
        .opacity(glow.point == nil ? 0 : 1)
        .animation(.easeOut(duration: 0.25), value: glow.point == nil)
        .allowsHitTesting(false)
    }
}

/// O que a prévia mostra quando o cursor encosta no notch.
enum PeekContent {
    case agent(AgentSession)
    case meeting(CalendarEvent)
    case music(NowPlaying)

    static var current: PeekContent? {
        let env = AppEnvironment.shared
        if env.settings.agentsEnabled, let s = env.agents.primary, s.status.isActive || s.status == .waiting { return .agent(s) }
        if let e = env.calendar.soon { return .meeting(e) }
        if env.settings.musicEnabled, let np = env.music.now { return .music(np) }
        if env.settings.agentsEnabled, let s = env.agents.primary { return .agent(s) }
        return nil
    }
}

/// Prévia: o notch cresce um pouco e mostra o que está acontecendo, antes de abrir o painel.
struct PeekView: View {
    @ObservedObject private var manager = AppEnvironment.shared.manager
    @ObservedObject private var music = AppEnvironment.shared.music
    @ObservedObject private var agents = AppEnvironment.shared.agents
    @ObservedObject private var settings = AppEnvironment.shared.settings

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: manager.metrics.notchHeight)
            HStack(spacing: 9) {
                switch PeekContent.current {
                case .agent(let s):
                    if let icon = s.icon {
                        Image(nsImage: icon).resizable().frame(width: 26, height: 26)
                    } else {
                        Image(systemName: "sparkles").font(.system(size: 14, weight: .semibold)).foregroundStyle(s.accent).frame(width: 26)
                    }
                    line(s.header, s.title.isEmpty ? s.status.title : s.title)
                    PulseDot(color: s.status.isActive ? s.accent : s.status.tint)
                case .meeting(let e):
                    Image(systemName: e.meetingURL != nil ? "video.fill" : "calendar")
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(NotchColors.green).frame(width: 26)
                    line(settings.privacyMode ? "Compromisso" : e.title, CalendarService.countdown(to: e.start))
                case .music(let np):
                    ArtworkView(side: 28)
                    line(np.title, np.artist.isEmpty ? np.player.title : np.artist)
                    PlaybackBars(playing: np.isPlaying, count: 4, height: 11)
                case nil:
                    EmptyView()
                }
            }
            .padding(.horizontal, 14)
            .frame(maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }

    private func line(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(NotchFont.title(0.92)).foregroundStyle(.white).lineLimit(1)
            Text(subtitle).font(NotchFont.micro(1.08)).foregroundStyle(Color.white.opacity(0.62)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
