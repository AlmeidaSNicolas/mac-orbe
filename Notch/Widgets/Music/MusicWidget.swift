import SwiftUI

struct MusicWidget: View {
    let size: WidgetSize
    @ObservedObject private var music = AppEnvironment.shared.music
    @ObservedObject private var settings = AppEnvironment.shared.settings

    var body: some View {
        Group {
            if !settings.musicEnabled {
                ConnectRow(symbol: "music.note", title: "Música", subtitle: "Desativada", actionTitle: "Ativar") { settings.musicEnabled = true }
            } else if let np = music.now {
                player(np)
            } else if music.automationDenied {
                ConnectRow(symbol: "lock", title: "Música", subtitle: "Falta permitir a Automação",
                           actionTitle: "Ajustes") { PermissionManager.openSettings(.automation) }
            } else if !settings.musicAutomation, let first = music.runningPlayers.first {
                ConnectRow(icon: AppIdentity.icon(bundleID: first.bundleID), symbol: "music.note", title: first.title,
                           subtitle: "Conecte para ver e controlar", actionTitle: "Conectar") { music.connect() }
            } else {
                let player = music.runningPlayers.first
                ConnectRow(icon: AppIdentity.icon(bundleID: player?.bundleID ?? "com.spotify.client"), symbol: "music.note",
                           title: player?.title ?? "Música", subtitle: "Nada tocando", actionTitle: "Abrir") { music.openPlayer() }
            }
        }
        // Ocupa o cartão inteiro, para o fundo da capa não deixar faixas em cima e embaixo.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(alignment: .center) {
            if music.now != nil {
                ZStack {
                    LinearGradient(colors: [music.tint.opacity(0.95), music.tint.opacity(0.25)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    // A capa "vaza" para o fundo do card e respira devagar enquanto a música toca.
                    if let glow = music.artworkGlow {
                        // Respira devagar enquanto toca; parado, o relógio fica pausado e não gasta nada.
                        let breathing = music.now?.isPlaying == true && !settings.shouldReduceMotion
                        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: !breathing)) { ctx in
                            let wave = breathing ? (sin(ctx.date.timeIntervalSinceReferenceDate * 0.9) + 1) / 2 : 0
                            Color.clear
                                .overlay(Image(nsImage: glow).resizable().interpolation(.high).aspectRatio(contentMode: .fill))
                                .clipped()
                                .opacity(breathing ? 0.5 + wave * 0.3 : 0.38)
                        }
                        .id(glow)
                        .transition(.opacity)
                    }
                    LinearGradient(colors: [.clear, Color.black.opacity(0.35)], startPoint: .top, endPoint: .bottom)
                }
                .padding(-NotchSpacing.cardPadding)
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.6), value: music.tint)
        .onAppear { music.refresh() }
    }

    @ViewBuilder
    private func player(_ np: NowPlaying) -> some View {
        if size == .small {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    ArtworkView(side: 34)
                    VStack(alignment: .leading, spacing: 0) {
                        MarqueeText(text: np.title, font: NotchFont.title(0.95), height: 15)
                        Text(np.artist).font(NotchFont.micro(1.05)).foregroundStyle(Color.white.opacity(0.65)).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                transport(np, compact: true)
            }
        } else {
            VStack(spacing: 5) {
                HStack(alignment: .center, spacing: 10) {
                    ArtworkView(side: 54)
                        .scaleEffect(np.isPlaying ? 1 : 0.92)
                        .animation(.spring(response: 0.4, dampingFraction: 0.65), value: np.isPlaying)
                        .onTapGesture { music.openPlayer() }
                        .help("Abrir \(np.player.title)")
                    VStack(alignment: .leading, spacing: 2) {
                        MarqueeText(text: np.title, font: NotchFont.title(1.05), height: 17)
                            .id(np.title)
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 8)),
                                                    removal: .opacity.combined(with: .offset(y: -8))))
                        Text(np.artist.isEmpty ? np.player.title : np.artist)
                            .font(NotchFont.caption())
                            .foregroundStyle(Color.white.opacity(0.72))
                            .lineLimit(1)
                            .contentTransition(.opacity)
                        HStack(spacing: 5) {
                            PlaybackBars(playing: np.isPlaying, count: 4, height: 10)
                            Text(np.player.title)
                                .font(NotchFont.micro())
                                .foregroundStyle(Color.white.opacity(0.5))
                                .lineLimit(1)
                        }
                        .padding(.top, 1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .clipped()
                    VStack(alignment: .trailing, spacing: 5) {
                        transport(np, compact: size != .full)
                        if size != .medium, let v = np.volume {
                            HStack(spacing: 4) {
                                Image(systemName: v < 0.02 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                    .font(.system(size: 8, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(0.55))
                                    .contentTransition(.symbolEffect(.replace))
                                    .frame(width: 12)
                                MiniSlider(value: v) { music.setVolume($0) }.frame(width: 66)
                            }
                            .help("Volume do player")
                        }
                    }
                    .fixedSize()
                }
                ProgressScrubber(np: np)
            }
        }
    }

    private func transport(_ np: NowPlaying, compact: Bool) -> some View {
        HStack(spacing: compact ? 1 : 3) {
            if !compact, np.shuffle != nil {
                IconButton(symbol: "shuffle", size: 9.5, diameter: 22, tint: np.shuffle == true ? settings.accent : Color.white.opacity(0.55),
                           help: "Aleatório") { music.toggleShuffle() }
            }
            IconButton(symbol: "backward.fill", size: 11.5, diameter: 26, help: "Anterior") { music.previous() }
            Button { music.playPause() } label: {
                Image(systemName: np.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.black)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(.white))
                    .contentShape(Circle())
            }
            .buttonStyle(PressableStyle(scale: 0.86))
            .help(np.isPlaying ? "Pausar" : "Tocar")
            .accessibilityLabel(np.isPlaying ? "Pausar" : "Tocar")
            IconButton(symbol: "forward.fill", size: 11.5, diameter: 26, help: "Próxima") { music.next() }
            if !compact {
                if np.repeating != nil {
                    IconButton(symbol: "repeat", size: 9.5, diameter: 22, tint: np.repeating == true ? settings.accent : Color.white.opacity(0.55),
                               help: "Repetir") { music.toggleRepeat() }
                }
                if let fav = np.favorited {
                    IconButton(symbol: fav ? "star.fill" : "star", size: 9.5, diameter: 22,
                               tint: fav ? NotchColors.yellow : Color.white.opacity(0.55), help: "Favoritar") { music.toggleFavorite() }
                }
            }
        }
    }
}

struct ArtworkView: View {
    let side: CGFloat
    @ObservedObject private var music = AppEnvironment.shared.music

    var body: some View {
        ZStack {
            if let art = music.artwork {
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                    .id(art)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.12)),
                                            removal: .opacity.combined(with: .scale(scale: 0.9))))
            } else {
                Color.white.opacity(0.08)
                Image(systemName: "music.note")
                    .font(.system(size: side * 0.34, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.5))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: side * 0.16, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.4), radius: 7, y: 4)
        .accessibilityLabel("Capa do álbum")
    }
}

/// Barra de progresso com tempos; arrastar muda a posição.
private struct ProgressScrubber: View {
    let np: NowPlaying
    @State private var dragValue: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let pos = np.currentPosition(at: ctx.date)
            let fraction = dragValue ?? (np.duration > 0 ? pos / np.duration : 0)
            HStack(spacing: 7) {
                Text(format(np.duration > 0 ? (dragValue ?? fraction) * np.duration : pos))
                    .frame(minWidth: 26, alignment: .leading)
                MiniSlider(value: fraction, onChange: { dragValue = $0 }) { v in
                    dragValue = nil
                    AppEnvironment.shared.music.seek(to: v * np.duration)
                }
                Text(np.duration > 0 ? format(np.duration) : "--:--")
                    .frame(minWidth: 26, alignment: .trailing)
            }
            .font(NotchFont.digits(9, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.6))
        }
    }

    private func format(_ s: Double) -> String {
        guard s.isFinite, s >= 0 else { return "0:00" }
        let t = Int(s)
        return String(format: "%d:%02d", t / 60, t % 60)
    }
}

/// Controle deslizante fino, no estilo dos controles de mídia do sistema.
struct MiniSlider: View {
    var value: Double
    var onChange: ((Double) -> Void)? = nil
    var onCommit: (Double) -> Void
    @State private var active = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.2))
                Capsule().fill(Color.white.opacity(active ? 1 : 0.85))
                    .frame(width: max(0, geo.size.width * max(0, min(1, value))))
            }
            .frame(height: active ? 6 : 4)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    active = true
                    onChange?(max(0, min(1, g.location.x / geo.size.width)))
                    if onChange == nil { onCommit(max(0, min(1, g.location.x / geo.size.width))) }
                }
                .onEnded { g in
                    active = false
                    onCommit(max(0, min(1, g.location.x / geo.size.width)))
                })
            .animation(.easeOut(duration: 0.12), value: active)
        }
        .frame(height: 12)
        .accessibilityValue("\(Int(value * 100)) por cento")
    }
}
