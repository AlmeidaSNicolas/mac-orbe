import SwiftUI

/// Pauta de reunião: o que você precisa falar, em letra grande, logo abaixo da câmera.
/// Usa as mesmas notas do widget Notas; aqui elas aparecem para leitura rápida.
struct PrompterWidget: View {
    @Environment(\.panelRevealed) private var revealed
    let size: WidgetSize
    @ObservedObject private var notes = AppEnvironment.shared.notes
    @AppStorage("prompterFontSize") private var fontSize = 17.0
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool
    @AppStorage("prompterSpeed") private var speed = 22.0
    @State private var position = ScrollPosition(edge: .top)
    @State private var offsetY: CGFloat = 0
    @State private var maxY: CGFloat = 0
    @State private var autoY: Double = 0
    @State private var rolling = false
    @State private var ticker: Timer?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            list.frame(width: 148)
            Rectangle().fill(NotchColors.separator).frame(width: 1)
            VStack(alignment: .leading, spacing: 4) {
                toolbar
                if let note = notes.selected {
                    if editing {
                        editor(note)
                    } else {
                        reader(note)
                    }
                } else {
                    EmptyState(symbol: "text.bubble", text: "Escreva aqui o que você precisa falar na reunião.",
                               actionTitle: "Nova pauta") { newNote() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .onChange(of: notes.selectedID) { _, _ in
            stopRolling()
            if editing, let n = notes.selected { draft = n.text }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Pautas").font(NotchFont.title(0.95)).foregroundStyle(.white)
                Spacer(minLength: 0)
                IconButton(symbol: "plus", size: 10, diameter: 20, help: "Nova pauta") { newNote() }
            }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 3) {
                    ForEach(notes.sorted) { note in
                        let selected = note.id == notes.selectedID
                        Button {
                            commit()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { notes.selectedID = note.id }
                        } label: {
                            HStack(spacing: 5) {
                                if note.pinned {
                                    Image(systemName: "pin.fill").font(.system(size: 7)).foregroundStyle(NotchColors.orange)
                                }
                                Text(note.title)
                                    .font(NotchFont.caption())
                                    .foregroundStyle(selected ? .white : NotchColors.textSecondary)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8).frame(height: 24)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(selected ? 0.13 : 0)))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableStyle(scale: 0.97))
                        .contextMenu {
                            Button(note.pinned ? "Desafixar" : "Fixar no topo") { notes.togglePin(note.id) }
                            Button("Apagar", role: .destructive) { notes.delete(note.id) }
                        }
                    }
                }
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 2) {
            Text(editing ? "Editando" : "Para ler na reunião")
                .font(NotchFont.micro(1.05))
                .foregroundStyle(NotchColors.textTertiary)
                .contentTransition(.opacity)
            Spacer(minLength: 0)
            if notes.selected != nil, !editing {
                if rolling {
                    IconButton(symbol: "tortoise.fill", size: 9, diameter: 22, help: "Rolar mais devagar") { speed = max(8, speed - 6) }
                    IconButton(symbol: "hare.fill", size: 9, diameter: 22, help: "Rolar mais rápido") { speed = min(70, speed + 6) }
                }
                IconButton(symbol: rolling ? "pause.fill" : "play.fill", size: 10, diameter: 22,
                           tint: rolling ? NotchColors.green : .white, active: rolling,
                           help: rolling ? "Pausar a rolagem" : "Rolar o texto sozinho") { toggleRolling() }
            }
            if notes.selected != nil {
                IconButton(symbol: "textformat.size.smaller", size: 10, diameter: 22, help: "Letra menor") {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) { fontSize = max(13, fontSize - 2) }
                }
                IconButton(symbol: "textformat.size.larger", size: 10, diameter: 22, help: "Letra maior") {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) { fontSize = min(28, fontSize + 2) }
                }
                IconButton(symbol: editing ? "checkmark" : "pencil", size: 10, diameter: 22,
                           tint: editing ? NotchColors.green : .white, active: editing,
                           help: editing ? "Concluir edição" : "Editar") { toggleEditing() }
            }
        }
    }

    private func reader(_ note: Note) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            Text(note.text.isEmpty ? "Pauta vazia. Clique no lápis para escrever." : note.text)
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(note.text.isEmpty ? NotchColors.textTertiary : .white)
                .lineSpacing(fontSize * 0.28)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
                .textSelection(.enabled)
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: [CGFloat].self) { g in
            [g.contentOffset.y, max(0, g.contentSize.height - g.containerSize.height)]
        } action: { _, v in
            offsetY = v[0]
            maxY = v[1]
        }
        .onDisappear { stopRolling() }
        .onChange(of: revealed) { _, now in if !now { stopRolling() } }
        // As bordas de cima e de baixo somem aos poucos, como num teleprompter.
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.1),
                                     .init(color: .black, location: 0.86), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .id(note.id)
        .transition(.opacity.combined(with: .offset(y: 6)))
        .onTapGesture(count: 2) { toggleEditing() }
        .accessibilityLabel("Pauta: \(note.text)")
    }

    private func editor(_ note: Note) -> some View {
        TextEditor(text: $draft)
            .font(.system(size: min(fontSize, 16), weight: .regular))
            .scrollContentBackground(.hidden)
            .focused($focused)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.07)))
            .onChange(of: draft) { _, text in notes.update(note.id, text: text) }
    }

    private func toggleRolling() {
        if rolling { stopRolling(); return }
        guard maxY > 2 else { return }
        // No fim do texto, recomeça do topo.
        autoY = offsetY >= maxY - 2 ? 0 : Double(offsetY)
        rolling = true
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { _ in
            // Se a pessoa rolou com a mão, continua de onde ela parou.
            if abs(Double(offsetY) - autoY) > 24 { autoY = Double(offsetY) }
            autoY += speed / 30
            if autoY >= Double(maxY) {
                position.scrollTo(y: maxY)
                stopRolling()
            } else {
                position.scrollTo(y: autoY)
            }
        }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func stopRolling() {
        ticker?.invalidate()
        ticker = nil
        rolling = false
    }

    private func newNote() {
        commit()
        notes.create()
        draft = ""
        startEditing()
    }

    private func toggleEditing() {
        if editing { commit(); withAnimation(.easeOut(duration: 0.15)) { editing = false } } else { startEditing() }
    }

    private func startEditing() {
        stopRolling()
        draft = notes.selected?.text ?? ""
        withAnimation(.easeOut(duration: 0.15)) { editing = true }
        // O painel precisa ser a janela ativa para receber o teclado.
        AppEnvironment.shared.manager.panel?.makeKey()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { focused = true }
    }

    private func commit() {
        if editing, let n = notes.selected { notes.update(n.id, text: draft) }
    }
}
