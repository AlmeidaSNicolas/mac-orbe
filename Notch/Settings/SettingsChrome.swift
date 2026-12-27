import SwiftUI

/// Cor e resumo de cada página das configurações.
extension SettingsSection {
    var tint: Color {
        switch self {
        case .general: return Color(hex: 0x8E8E93)
        case .screens: return NotchColors.blue
        case .appearance: return NotchColors.pink
        case .interactions: return NotchColors.orange
        case .animations: return NotchColors.purple
        case .widgets: return NotchColors.green
        case .hotkeys: return Color(hex: 0x636366)
        case .privacy: return Color(hex: 0x5E5CE6)
        case .performance: return NotchColors.red
        case .about: return Color(hex: 0x8E8E93)
        }
    }

    var summary: String {
        switch self {
        case .general: return "Abrir com o Mac, ícones e avisos."
        case .screens: return "Escolha em quais monitores o Orbe aparece."
        case .appearance: return "Tema, cor de destaque e forma do notch."
        case .interactions: return "Como o notch abre, fecha e reage ao cursor."
        case .animations: return "Velocidade e força dos movimentos."
        case .widgets: return "Páginas do painel, música, calendário e avisos do Orbe."
        case .hotkeys: return "Atalhos de teclado que funcionam em qualquer aplicativo."
        case .privacy: return "Permissões do macOS e o que fica guardado no Mac."
        case .performance: return "Bateria e frequência de atualização."
        case .about: return "Versão, licenças e diagnóstico."
        }
    }
}

/// Quadradinho colorido com o símbolo da página, como nos Ajustes do Sistema.
struct SettingsTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 22

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(tint)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.52, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}

/// Linha da barra lateral.
struct SettingsSidebarRow: View {
    let section: SettingsSection

    var body: some View {
        Label {
            Text(section.title)
        } icon: {
            SettingsTile(symbol: section.symbol, tint: section.tint)
        }
        .padding(.vertical, 2)
    }
}

/// Topo da barra lateral: o Orbe, o nome do aplicativo e a versão.
struct SettingsIdentity: View {
    @State private var hovering = false

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String).map { "Versão \($0)" } ?? ""
    }

    var body: some View {
        HStack(spacing: 10) {
            OrbeFigure(width: 30, mood: hovering ? .happy : .idle)
                .frame(width: 34, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("Mac Orbe").font(.system(size: 14, weight: .semibold))
                Text(version).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
    }
}

/// Cabeçalho de cada página: diz onde a pessoa está e o que dá para ajustar ali.
struct SettingsPageHeader: View {
    let section: SettingsSection

    var body: some View {
        HStack(spacing: 12) {
            SettingsTile(symbol: section.symbol, tint: section.tint, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(section.title).font(.system(size: 20, weight: .semibold))
                Text(section.summary).font(.system(size: 12.5)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.top, 4)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
