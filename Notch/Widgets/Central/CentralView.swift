import SwiftUI

/// Telas de acesso rápido da barra de cima: som, desempenho e rede.
enum CentralTab: String, CaseIterable, Identifiable {
    case sound, performance, network
    var id: String { rawValue }

    var title: String {
        switch self {
        case .sound: return "Som"
        case .performance: return "Desempenho"
        case .network: return "Rede"
        }
    }

    var symbol: String {
        switch self {
        case .sound: return "speaker.wave.2.fill"
        case .performance: return "cpu"
        case .network: return "network"
        }
    }

    static let width: CGFloat = 920
    static let height: CGFloat = 268
}

struct CentralView: View {
    let tab: CentralTab

    var body: some View {
        Group {
            switch tab {
            case .sound: SoundPanel()
            case .performance: PerformancePanel()
            case .network: NetworkPanel()
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: CentralTab.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tab.title)
    }
}

/// Cartão das telas de acesso rápido, igual ao dos widgets.
struct CentralCard<Content: View>: View {
    @ObservedObject private var settings = AppEnvironment.shared.settings
    var padding: CGFloat = 12
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .cardBackground(settings.effectiveTheme)
            .clipShape(RoundedRectangle(cornerRadius: NotchSpacing.cardRadius, style: .continuous))
    }
}

struct OwnerIcon: View {
    let owner: ProcessOwner
    var size: CGFloat = 22

    var body: some View {
        Group {
            if let icon = owner.icon {
                Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit)
            } else {
                RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                    .fill(Color.white.opacity(0.1))
                    .overlay(Image(systemName: owner.symbol).font(.system(size: size * 0.46, weight: .medium)).foregroundStyle(NotchColors.textSecondary))
                    .padding(1.5)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Controle deslizante de volume. A marca fina mostra onde fica o 100% quando dá para passar dele.
struct LevelSlider: View {
    var value: Double
    var maximum: Double = 1
    var tint: Color = .white
    var dimmed = false
    var label: String
    var onChange: (Double) -> Void
    @State private var dragging = false
    @State private var hovering = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let thumb: CGFloat = 12
            let x = CGFloat(max(0, min(1, value / maximum))) * (w - thumb)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.16)).frame(height: 5)
                Capsule().fill(tint.opacity(dimmed ? 0.35 : 1)).frame(width: x + thumb / 2, height: 5)
                if maximum > 1 {
                    Capsule().fill(Color.white.opacity(0.4)).frame(width: 1.5, height: 10)
                        .offset(x: CGFloat(1 / maximum) * (w - thumb) + thumb / 2 - 0.75)
                }
                Circle().fill(.white.opacity(dimmed ? 0.55 : 1))
                    .frame(width: thumb, height: thumb)
                    .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                    .scaleEffect(dragging ? 1.2 : (hovering ? 1.08 : 1))
                    .offset(x: x)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    dragging = true
                    onChange(max(0, min(1, Double((g.location.x - thumb / 2) / max(1, w - thumb)))) * maximum)
                }
                .onEnded { _ in dragging = false })
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: dragging)
            .animation(.easeOut(duration: 0.12), value: hovering)
        }
        .frame(height: 20)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((value * 100).rounded())) por cento")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(min(maximum, value + 0.05))
            case .decrement: onChange(max(0, value - 0.05))
            @unknown default: break
            }
        }
    }
}

/// Texto curto quando ainda não há o que listar.
struct CentralNote: View {
    let symbol: String
    let text: String
    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(NotchColors.textSecondary)
            Text(text).font(NotchFont.caption()).foregroundStyle(NotchColors.textSecondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension Double {
    var percentText: String { "\(Int((self * 100).rounded()))%" }
}
