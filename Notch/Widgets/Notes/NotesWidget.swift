import SwiftUI

struct Note: Codable, Identifiable, Equatable {
    var id = UUID()
    var text = ""
    var pinned = false
    var updated = Date()

    var title: String {
        let first = text.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? ""
        let clean = first.replacingOccurrences(of: "- [ ] ", with: "").replacingOccurrences(of: "- [x] ", with: "")
        return clean.isEmpty ? "Nova nota" : clean
    }
}

final class NotesService: ObservableObject {
    @Published var notes: [Note]
    @Published var selectedID: UUID?
    /// Pedido de foco vindo do atalho global "Criar nota".
    @Published var focusPulse = 0
    private var saveWork: DispatchWorkItem?

    init() {
        notes = JSONStore.load([Note].self, "notes") ?? []
        selectedID = sorted.first?.id
    }

    var sorted: [Note] {
        notes.sorted { ($0.pinned ? 1 : 0, $0.updated) > ($1.pinned ? 1 : 0, $1.updated) }
    }

    var selected: Note? { notes.first { $0.id == selectedID } }

    /// Salvamento automático, com pequeno atraso para não gravar a cada tecla.
    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            JSONStore.save(self.notes, "notes")
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    @discardableResult
    func create() -> Note {
        let n = Note()
        notes.append(n)
        selectedID = n.id
        scheduleSave()
        return n
    }

    func update(_ id: UUID, text: String) {
        guard let i = notes.firstIndex(where: { $0.id == id }), notes[i].text != text else { return }
        notes[i].text = text
        notes[i].updated = Date()
        scheduleSave()
    }

    func togglePin(_ id: UUID) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[i].pinned.toggle()
        scheduleSave()
    }

    func delete(_ id: UUID) {
        notes.removeAll { $0.id == id }
        if selectedID == id { selectedID = sorted.first?.id }
        scheduleSave()
    }

    func deleteAll() {
        notes.removeAll()
        selectedID = nil
        scheduleSave()
    }

    /// Marca ou desmarca a linha de checklist de índice `line`.
    func toggleCheck(_ id: UUID, line: Int) {
        guard let note = notes.first(where: { $0.id == id }) else { return }
        var lines = note.text.components(separatedBy: "\n")
        guard lines.indices.contains(line) else { return }
        if lines[line].hasPrefix("- [ ] ") {
            lines[line] = "- [x] " + lines[line].dropFirst(6)
        } else if lines[line].hasPrefix("- [x] ") {
            lines[line] = "- [ ] " + lines[line].dropFirst(6)
        }
        update(id, text: lines.joined(separator: "\n"))
    }
}

struct NotesWidget: View {
    let size: WidgetSize
    @ObservedObject private var notes = AppEnvironment.shared.notes
    @State private var draft = ""
    @State private var query = ""
    @State private var reading = false
    @FocusState private var editorFocused: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if size != .medium { list.frame(width: size == .full ? 190 : 110) }
            editor
        }
        .onAppear { draft = notes.selected?.text ?? "" }
        .onChange(of: notes.selectedID) { draft = notes.selected?.text ?? ""; reading = false }
        .onChange(of: draft) { if let id = notes.selectedID { notes.update(id, text: draft) } }
        .onChange(of: notes.focusPulse) { reading = false; editorFocused = true }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass").font(.system(size: 9, weight: .semibold)).foregroundStyle(NotchColors.textTertiary)
                TextField("Buscar", text: $query).textFieldStyle(.plain).font(NotchFont.caption())
            }
            .padding(.horizontal, 7).frame(height: 22)
            .background(Capsule().fill(Color.white.opacity(0.08)))
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 2) {
                    ForEach(notes.sorted.filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) }) { note in
                        HStack(spacing: 4) {
                            if note.pinned {
                                Image(systemName: "pin.fill").font(.system(size: 7)).foregroundStyle(NotchColors.yellow)
                            }
                            Text(note.title).font(NotchFont.caption()).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(note.id == notes.selectedID ? .white : NotchColors.textSecondary)
                        .padding(.horizontal, 6).frame(height: 22)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(note.id == notes.selectedID ? 0.12 : 0)))
                        .contentShape(Rectangle())
                        .onTapGesture { notes.selectedID = note.id }
                        .contextMenu {
                            Button(note.pinned ? "Desafixar" : "Fixar") { notes.togglePin(note.id) }
                            Button("Excluir") { notes.delete(note.id) }
                        }
                    }
                }
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                Text(notes.selected == nil ? "Notas" : (notes.selected?.title ?? "Notas"))
                    .font(NotchFont.title()).foregroundStyle(.white).lineLimit(1)
                Spacer(minLength: 0)
                if let note = notes.selected {
                    IconButton(symbol: "checklist", size: 10, diameter: 20, help: "Adicionar item de checklist") {
                        draft += (draft.isEmpty || draft.hasSuffix("\n") ? "" : "\n") + "- [ ] "
                        reading = false
                        editorFocused = true
                    }
                    IconButton(symbol: reading ? "pencil" : "eye", size: 10, diameter: 20,
                               help: reading ? "Editar" : "Ver formatado e marcar itens") { reading.toggle() }
                    IconButton(symbol: note.pinned ? "pin.fill" : "pin", size: 10, diameter: 20,
                               tint: note.pinned ? NotchColors.yellow : .white, help: "Fixar") { notes.togglePin(note.id) }
                    IconButton(symbol: "doc.on.doc", size: 10, diameter: 20, help: "Copiar") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(note.text, forType: .string)
                    }
                    IconButton(symbol: "trash", size: 10, diameter: 20, help: "Excluir nota") { notes.delete(note.id) }
                }
                IconButton(symbol: "square.and.pencil", size: 11, diameter: 20, help: "Nova nota") {
                    notes.create()
                    reading = false
                    editorFocused = true
                }
            }
            if let note = notes.selected {
                if reading {
                    formatted(note)
                } else {
                    TextEditor(text: $draft)
                        .font(NotchFont.body())
                        .scrollContentBackground(.hidden)
                        .scrollIndicators(.never)
                        .focused($editorFocused)
                        .padding(4)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
                }
            } else {
                EmptyState(symbol: "note.text", text: "Escreva uma anotação rápida.", actionTitle: "Nova nota") {
                    notes.create()
                    editorFocused = true
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Visualização com Markdown simples (negrito, itálico, código) e checklist clicável.
    private func formatted(_ note: Note) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(note.text.components(separatedBy: "\n").enumerated()), id: \.offset) { index, line in
                    if line.hasPrefix("- [ ] ") || line.hasPrefix("- [x] ") {
                        let done = line.hasPrefix("- [x] ")
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 11)).foregroundStyle(done ? NotchColors.green : NotchColors.textSecondary)
                            Text(markdown(String(line.dropFirst(6))))
                                .strikethrough(done).foregroundStyle(done ? NotchColors.textSecondary : .white)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { notes.toggleCheck(note.id, line: index); draft = notes.selected?.text ?? draft }
                    } else if line.hasPrefix("# ") {
                        Text(markdown(String(line.dropFirst(2)))).font(NotchFont.title()).foregroundStyle(.white)
                    } else {
                        Text(markdown(line)).foregroundStyle(.white)
                    }
                }
            }
            .font(NotchFont.body())
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
    }

    private func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}
