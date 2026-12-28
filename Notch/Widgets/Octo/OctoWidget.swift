import SwiftUI

struct OctoWidget: View {
    let size: WidgetSize
    @State private var snapshot: OctoSnapshot?

    private static let bundle = "dev.marujo.octo"

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            content
        }
        // Só consulta o Octo enquanto o widget está na tela.
        .task {
            while !Task.isCancelled {
                snapshot = await Task.detached(priority: .utility) { OctoReader.read() }.value
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Octo").font(NotchFont.title()).foregroundStyle(.white)
            Spacer(minLength: 0)
            if let snapshot, !snapshot.agents.isEmpty {
                counter(snapshot.count("paused"), NotchColors.yellow, "Esperando você")
                counter(snapshot.count("working"), NotchColors.blue, "Trabalhando")
                counter(snapshot.count("done"), NotchColors.green, "Prontos")
            }
        }
    }

    private func counter(_ value: Int, _ tint: Color, _ help: String) -> some View {
        HStack(spacing: 3) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text("\(value)").font(NotchFont.digits(11)).foregroundStyle(.white)
        }
        .help(help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(help): \(value)")
    }

    @ViewBuilder private var content: some View {
        if let snapshot {
            if !snapshot.installed {
                EmptyState(symbol: "square.stack.3d.up.slash", text: "Não encontrei o Octo neste Mac.")
            } else if snapshot.agents.isEmpty {
                EmptyState(symbol: "square.stack.3d.up",
                           text: snapshot.incompatible ? "Esta versão do Octo ainda não é compatível." : "Nenhum agente aberto no Octo.",
                           actionTitle: "Abrir o Octo") { AppIdentity.open(bundleID: Self.bundle) }
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(snapshot.agents) { agent in
                            row(agent)
                        }
                    }
                }
            }
        } else {
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func row(_ agent: OctoAgent) -> some View {
        Button { AppIdentity.open(bundleID: Self.bundle) } label: {
            HStack(spacing: 7) {
                Circle().fill(tint(agent.state)).frame(width: 7, height: 7)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(agent.project) · \(agent.name)")
                        .font(NotchFont.label()).foregroundStyle(.white).lineLimit(1)
                    Text(agent.activity.isEmpty ? agent.kind : agent.activity)
                        .font(NotchFont.micro()).foregroundStyle(NotchColors.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if size.columns >= 6 {
                    Text(title(agent.state)).font(NotchFont.micro()).foregroundStyle(tint(agent.state)).lineLimit(1)
                }
            }
            .padding(.horizontal, 7).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(agent.needsYou ? 0.12 : 0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }

    private func tint(_ state: String) -> Color {
        switch state {
        case "paused": return NotchColors.yellow
        case "working": return NotchColors.blue
        case "done": return NotchColors.green
        default: return NotchColors.textTertiary
        }
    }

    private func title(_ state: String) -> String {
        switch state {
        case "paused": return "esperando você"
        case "working": return "trabalhando"
        case "done": return "pronto"
        default: return "parado"
        }
    }
}
