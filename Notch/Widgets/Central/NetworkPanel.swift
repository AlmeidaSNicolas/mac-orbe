import SwiftUI

/// Quem está usando a internet, ping e velocidade.
struct NetworkPanel: View {
    @ObservedObject private var network = AppEnvironment.shared.network

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 10) {
                CentralCard { now }
                CentralCard { tests }
            }
            .frame(width: 300)
            CentralCard(padding: 0) { list }
        }
        .onAppear { network.beginViewing() }
        .onDisappear { network.endViewing() }
    }

    private var now: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Uso agora").font(NotchFont.title(0.95)).foregroundStyle(.white)
            HStack(spacing: 14) {
                rate("arrow.down", "Recebendo", network.down, NotchColors.green)
                rate("arrow.up", "Enviando", network.up, NotchColors.orange)
            }
            Spacer(minLength: 2)
            Sparkline(values: scaled, tint: NotchColors.green).frame(height: 30)
                .accessibilityHidden(true)
        }
    }

    private func rate(_ symbol: String, _ title: String, _ value: Double, _ tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 0) {
                Text(SystemService.rate(value)).font(NotchFont.digits(14)).foregroundStyle(.white).contentTransition(.numericText())
                Text(title).font(NotchFont.micro()).foregroundStyle(NotchColors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var scaled: [Double] {
        let top = max(network.history.max() ?? 0, 20_000)
        return network.history.map { $0 / top }
    }

    // MARK: - Testes

    private var tests: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                result("Ping", pingText, pingDetail, pingTint)
                Spacer(minLength: 6)
                testButton(running: network.ping == .running, title: "Testar") { network.runPing() }
            }
            .frame(maxHeight: .infinity)
            Rectangle().fill(NotchColors.separator).frame(height: 1)
            HStack {
                result("Velocidade", speedText, speedDetail, .white)
                Spacer(minLength: 6)
                testButton(running: network.speed == .running, title: "Testar") { network.runSpeed() }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func result(_ title: String, _ value: String?, _ detail: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(title).font(NotchFont.title(0.95)).foregroundStyle(.white)
                if let value { Text(value).font(NotchFont.digits(13)).foregroundStyle(tint) }
            }
            Text(detail).font(NotchFont.micro()).foregroundStyle(NotchColors.textSecondary).lineLimit(2)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func testButton(running: Bool, title: String, action: @escaping () -> Void) -> some View {
        if running {
            ProgressView().controlSize(.small).frame(width: 54, height: 22)
        } else {
            PillButton(title: title, action: action)
        }
    }

    private var pingText: String? {
        if case .done(let p) = network.ping { return String(format: "%.0f ms", p.average) }
        return nil
    }

    private var pingTint: Color {
        guard case .done(let p) = network.ping else { return .white }
        return p.average < 50 && p.loss == 0 && p.jitter <= 20 ? NotchColors.green : (p.average < 120 && p.loss < 5 ? NotchColors.yellow : NotchColors.red)
    }

    private var pingDetail: String {
        switch network.ping {
        case .idle: return "Tempo de resposta da internet"
        case .running: return "Enviando 10 sinais…"
        case .failed(let why): return why
        case .done(let p):
            let quality = p.jitter > 20 ? "Resposta instável" : p.average < 50 ? "Ótimo para chamada e jogo" : (p.average < 120 ? "Bom para chamada" : "Lento para chamada e jogo")
            return p.loss > 0 ? String(format: "%.0f%% dos sinais se perderam", p.loss) : quality + String(format: ", varia %.0f ms", p.jitter)
        }
    }

    private var speedText: String? {
        guard case .done(let s) = network.speed else { return nil }
        return "↓ \(mega(s.down))  ↑ \(mega(s.up))"
    }

    private var speedDetail: String {
        switch network.speed {
        case .idle: return "Leva uns 20 segundos e gasta dados"
        case .running: return "Medindo com o teste do macOS…"
        case .failed(let why): return why
        case .done: return "Em megabits por segundo"
        }
    }

    private func mega(_ v: Double) -> String { String(format: v < 10 ? "%.1f" : "%.0f", locale: .current, v) }

    // MARK: - Aplicativos

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text("Quem está usando a internet").font(NotchFont.title(0.95)).foregroundStyle(.white)
                Spacer()
                Group {
                    Text("Recebe").frame(width: 78, alignment: .trailing)
                    Text("Envia").frame(width: 78, alignment: .trailing)
                    Text("Total").frame(width: 70, alignment: .trailing).help("Desde que esta tela foi aberta")
                }
                .font(NotchFont.micro()).foregroundStyle(NotchColors.textSecondary)
            }
            .frame(height: 22)
            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 4)
            if network.groups.isEmpty {
                CentralNote(symbol: "network", text: network.measuring ? "Ninguém está usando a internet agora." : "Medindo…")
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(network.groups.sorted { ($0.down + $0.up, $0.total) > ($1.down + $1.up, $1.total) }) { g in
                            HStack(spacing: 0) {
                                OwnerIcon(owner: g.owner).padding(.trailing, 9)
                                Text(g.owner.name).font(NotchFont.body()).foregroundStyle(.white).lineLimit(1)
                                Spacer(minLength: 6)
                                value(g.down, NotchColors.green)
                                value(g.up, NotchColors.orange)
                                Text(Self.total(g.total)).font(NotchFont.digits(11, weight: .regular))
                                    .foregroundStyle(NotchColors.textSecondary).frame(width: 70, alignment: .trailing)
                            }
                            .padding(.horizontal, 6)
                            .frame(height: 30)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.horizontal, 6).padding(.bottom, 8)
                }
                .scrollIndicators(.never)
            }
        }
    }

    private func value(_ v: Double, _ tint: Color) -> some View {
        Text(v < 100 ? "0" : (v < 1000 ? "< 1 KB/s" : SystemService.rate(v)))
            .font(NotchFont.digits(11, weight: .medium))
            .foregroundStyle(v < 100 ? NotchColors.textTertiary : tint)
            .frame(width: 78, alignment: .trailing)
    }

    static func total(_ bytes: Double) -> String {
        if bytes >= 1e9 { return String(format: "%.1f GB", locale: .current, bytes / 1e9) }
        if bytes >= 1e6 { return String(format: "%.1f MB", locale: .current, bytes / 1e6) }
        return String(format: "%.0f KB", bytes / 1e3)
    }
}
