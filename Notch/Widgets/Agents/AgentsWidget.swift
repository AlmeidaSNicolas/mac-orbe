import SwiftUI

struct AgentsWidget: View {
    let size: WidgetSize
    @ObservedObject private var agents = AppEnvironment.shared.agents
    @ObservedObject private var settings = AppEnvironment.shared.settings

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Text("Agentes").font(NotchFont.title()).foregroundStyle(.white)
                Circle().fill(agents.listening ? NotchColors.green : NotchColors.textTertiary).frame(width: 5, height: 5)
                    .help(agents.listening ? "Escutando em 127.0.0.1:\(agents.port)" : "Desligado")
                Spacer(minLength: 0)
                if agents.sessions.contains(where: { !$0.status.isActive }) {
                    IconButton(symbol: "xmark", size: 9, diameter: 18, help: "Limpar concluídos") { agents.clearFinished() }
                }
            }
            if !settings.agentsEnabled {
                EmptyState(symbol: "sparkles", text: "Integração desligada.", actionTitle: "Ligar") {
                    settings.agentsEnabled = true
                    agents.start()
                }
            } else if agents.sessions.isEmpty {
                EmptyState(symbol: "sparkles", text: "Nenhum agente enviou atividade ainda.",
                           actionTitle: "Como conectar") { AppEnvironment.shared.showSettings(section: .privacy) }
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(agents.sessions) { s in
                            AgentRow(session: s, compact: size.columns < 6)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                }
            }
        }
    }
}

private struct AgentRow: View {
    let session: AgentSession
    let compact: Bool
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 7) {
            if let icon = session.icon {
                Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit)
                    .frame(width: 22, height: 22)
                    .overlay(alignment: .bottomTrailing) {
                        Circle().fill(session.status.tint).frame(width: 7, height: 7)
                            .overlay(Circle().strokeBorder(Color.black.opacity(0.9), lineWidth: 1.5))
                            .offset(x: 2, y: 1)
                    }
            } else {
                Image(systemName: session.status.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(session.status.tint)
                    .frame(width: 22)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(session.header)
                    .font(NotchFont.label()).foregroundStyle(.white).lineLimit(1)
                Text(session.title)
                    .font(NotchFont.micro()).foregroundStyle(NotchColors.textSecondary).lineLimit(1)
                if let p = session.progress {
                    BarGauge(progress: p, tint: session.status.tint, height: 2.5).padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
            if !compact {
                Text(session.status.title).font(NotchFont.micro()).foregroundStyle(session.status.tint).lineLimit(1)
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(hovering ? 0.1 : 0.05)))
        .onHover { hovering = $0 }
        .onTapGesture { AppEnvironment.shared.agents.open(session) }
        .contextMenu {
            Button("Abrir") { AppEnvironment.shared.agents.open(session) }
            Button("Dispensar") { AppEnvironment.shared.agents.dismiss(session) }
        }
        .accessibilityElement(children: .combine)
    }
}
