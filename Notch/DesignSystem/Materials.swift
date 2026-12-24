import SwiftUI
import AppKit

/// Desfoque nativo do macOS atrás da janela.
struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.state = .active
        v.material = material
        v.blendingMode = blending
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material
        v.blendingMode = blending
    }
}

/// Fundo do corpo do notch. A faixa junto à câmera é sempre preta,
/// para o painel continuar parecendo parte do hardware.
struct NotchBackground: View {
    let theme: NotchTheme
    let blur: Double
    let notchHeight: CGFloat
    /// Altura do corpo do notch, para o tema "Borda de vidro" saber onde o preto termina.
    var bodyHeight: CGFloat = 0
    /// Cor ambiente (capa da música ou cor de destaque) que tinge a borda de vidro.
    var ambient: Color = .clear

    var body: some View {
        switch theme {
        case .black:
            Color.black
        case .edge:
            // Preto junto à câmera, derretendo em vidro na parte de baixo: o fundo da tela aparece
            // refratado na borda inferior, tingido de leve pela cor do que está tocando.
            let lip = min(96, max(0, bodyHeight - notchHeight - 8))
            ZStack(alignment: .top) {
                if #available(macOS 26.0, *) {
                    Color.clear.glassEffect(.regular.tint(Color.black.opacity(0.38)), in: Rectangle())
                } else {
                    VisualEffectView(material: .hudWindow)
                    Color.black.opacity(0.35)
                }
                VStack(spacing: 0) {
                    Color.black.frame(height: max(0, bodyHeight - lip))
                    LinearGradient(stops: [.init(color: .black, location: 0),
                                           .init(color: .black.opacity(0.72), location: 0.45),
                                           .init(color: .black.opacity(0.18 + (1 - blur) * 0.3), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: lip)
                    Spacer(minLength: 0)
                }
                VStack(spacing: 0) {
                    Color.clear.frame(height: max(0, bodyHeight - lip * 0.7))
                    LinearGradient(colors: [ambient.opacity(0), ambient.opacity(0.34)], startPoint: .top, endPoint: .bottom)
                        .frame(height: lip * 0.7)
                        .blendMode(.plusLighter)
                    Spacer(minLength: 0)
                }
                .allowsHitTesting(false)
            }
        case .translucent:
            ZStack {
                VisualEffectView(material: .hudWindow)
                Color.black.opacity(0.92 - blur * 0.5)
                topFade
            }
        case .glass:
            ZStack {
                if #available(macOS 26.0, *) {
                    Color.clear.glassEffect(.regular.tint(Color.black.opacity(0.75 - blur * 0.4)), in: Rectangle())
                } else {
                    VisualEffectView(material: .underWindowBackground)
                    Color.black.opacity(0.7 - blur * 0.3)
                }
                topFade
            }
        }
    }

    private var topFade: some View {
        VStack(spacing: 0) {
            Color.black.frame(height: notchHeight)
            LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 46)
            Spacer(minLength: 0)
        }
    }
}

/// Fundo dos cartões de widget, de acordo com o tema.
struct CardBackground: ViewModifier {
    let theme: NotchTheme
    var radius: CGFloat = NotchSpacing.cardRadius

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        switch theme {
        case .black:
            content
                .background(shape.fill(LinearGradient(colors: [Color(hex: 0x202022), Color(hex: 0x161617)],
                                                      startPoint: .top, endPoint: .bottom)))
                .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.11), Color.white.opacity(0.025)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
                    .allowsHitTesting(false))
        case .edge:
            // Cartões foscos: grafite sobre o preto e vidro escurecido sobre a borda.
            content
                .background(shape.fill(LinearGradient(colors: [Color.white.opacity(0.115), Color.white.opacity(0.06)],
                                                      startPoint: .top, endPoint: .bottom)))
                .background(shape.fill(Color.black.opacity(0.28)))
                .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.16), Color.white.opacity(0.04)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
                    .allowsHitTesting(false))
        case .translucent:
            content.background(shape.fill(Color.white.opacity(0.09)))
        case .glass:
            if #available(macOS 26.0, *) {
                content.glassEffect(.regular, in: shape)
            } else {
                content.background(.ultraThinMaterial, in: shape)
            }
        }
    }
}

extension View {
    func cardBackground(_ theme: NotchTheme, radius: CGFloat = NotchSpacing.cardRadius) -> some View {
        modifier(CardBackground(theme: theme, radius: radius))
    }
}
