import SwiftUI

struct ClipboardWidget: View {
    let size: WidgetSize
    @ObservedObject private var clipboard = AppEnvironment.shared.clipboard
    @ObservedObject private var settings = AppEnvironment.shared.settings
    @State private var query = ""
    @State private var onlyPinned = false

    private var filtered: [ClipItem] {
        clipboard.items.filter { item in
            (!onlyPinned || item.pinned) &&
            (query.isEmpty || (item.text ?? "").localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        if !settings.clipboardEnabled {
            EmptyState(symbol: "doc.on.clipboard",
                       text: "Histórico local do que você copia. Senhas e conteúdo confidencial são ignorados.",
                       actionTitle: "Ativar histórico") { clipboard.setEnabled(true) }
        } else {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: "magnifyingglass").font(.system(size: 9, weight: .semibold)).foregroundStyle(NotchColors.textTertiary)
                        TextField("Buscar", text: $query).textFieldStyle(.plain).font(NotchFont.caption())
                    }
                    .padding(.horizontal, 7).frame(height: 22)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                    IconButton(symbol: onlyPinned ? "star.fill" : "star", size: 10, diameter: 22,
                               tint: onlyPinned ? NotchColors.yellow : .white, help: "Só favoritos") { onlyPinned.toggle() }
                    IconButton(symbol: settings.clipboardPaused ? "play.fill" : "pause.fill", size: 9, diameter: 22,
                               tint: settings.clipboardPaused ? NotchColors.orange : .white,
                               help: settings.clipboardPaused ? "Retomar monitoramento" : "Pausar monitoramento") {
                        settings.clipboardPaused.toggle()
                    }
                    IconButton(symbol: "trash", size: 10, diameter: 22, help: "Limpar histórico (mantém favoritos)") { clipboard.clear() }
                }
                if filtered.isEmpty {
                    EmptyState(symbol: "doc.on.clipboard", text: query.isEmpty ? "Nada copiado ainda." : "Nenhum resultado.")
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 3) {
                            ForEach(filtered) { item in
                                ClipRow(item: item)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct ClipRow: View {
    let item: ClipItem
    @ObservedObject private var clipboard = AppEnvironment.shared.clipboard
    @State private var hovering = false
    @State private var copied = false

    private var symbol: String {
        switch item.kind {
        case .text: return "text.alignleft"
        case .link: return "link"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .image: return "photo"
        case .file: return "doc"
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            if item.kind == .image, let img = clipboard.image(for: item) {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 4))
            } else {
                Image(systemName: copied ? "checkmark" : symbol)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(copied ? NotchColors.green : NotchColors.textSecondary)
                    .frame(width: 22)
            }
            Text(preview)
                .font(item.kind == .code ? NotchFont.mono(10) : NotchFont.caption())
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            if hovering || item.pinned {
                Button { clipboard.togglePin(item) } label: {
                    Image(systemName: item.pinned ? "star.fill" : "star")
                        .font(.system(size: 9)).foregroundStyle(item.pinned ? NotchColors.yellow : NotchColors.textSecondary)
                }.buttonStyle(PressableStyle()).help("Favoritar")
            }
            if hovering {
                Button { clipboard.delete(item) } label: {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(NotchColors.textSecondary)
                }.buttonStyle(PressableStyle()).help("Excluir")
            }
        }
        .padding(.horizontal, 4).frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(hovering ? 0.1 : 0.04)))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            clipboard.copyAgain(item)
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { copied = false }
        }
        .help("Clique para copiar de novo")
        .accessibilityLabel(preview)
    }

    private var preview: String {
        switch item.kind {
        case .image: return "Imagem" + (item.app.map { " · \($0)" } ?? "")
        case .file: return ((item.text ?? "") as NSString).lastPathComponent
        default: return (item.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ⏎ ")
        }
    }
}
