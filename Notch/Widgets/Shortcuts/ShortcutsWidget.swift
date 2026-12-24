import SwiftUI
import UniformTypeIdentifiers

/// Favoritos no estilo do Dock: categorias num controle segmentado e ícones que crescem perto do cursor.
struct ShortcutsWidget: View {
    let size: WidgetSize
    @ObservedObject private var shortcuts = AppEnvironment.shared.shortcuts
    @State private var targeted = false
    @State private var naming = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var forward = true
    @FocusState private var nameFocused: Bool
    @Namespace private var segment

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            header
            if naming {
                HStack {
                    TextField(renaming ? "Novo nome" : "Nome do grupo", text: $newName)
                        .textFieldStyle(.plain).font(NotchFont.body()).focused($nameFocused)
                        .padding(.horizontal, 8).frame(height: 26)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.08)))
                        .onSubmit(commitName)
                    PillButton(title: renaming ? "Renomear" : "Criar", action: commitName)
                    PillButton(title: "Cancelar") { naming = false }
                }
                .frame(maxHeight: .infinity)
            } else if shortcuts.items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "plus.app").foregroundStyle(NotchColors.textTertiary)
                    Text("Arraste aplicativos, pastas ou links para cá.").font(NotchFont.caption()).foregroundStyle(NotchColors.textSecondary)
                    PillButton(title: "Escolher…") { shortcuts.pickAndAdd() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                DockRow(items: shortcuts.items)
                    .id(shortcuts.safeGroup)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(x: forward ? 22 : -22)),
                        removal: .opacity.combined(with: .offset(x: forward ? -22 : 22))))
            }
        }
        .overlay {
            if targeted {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .padding(-6)
            }
        }
        .onDrop(of: [.fileURL, .url], isTargeted: $targeted) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { shortcuts.add(url: url) } }
                }
            }
            return true
        }
    }

    private func select(_ index: Int) {
        guard index != shortcuts.safeGroup else { return }
        forward = index > shortcuts.safeGroup
        withAnimation(.spring(response: MotionTokens.categorySwitch * 1.3, dampingFraction: 0.84)) { shortcuts.currentGroup = index }
    }

    private var header: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 1) {
                    ForEach(Array(shortcuts.groups.enumerated()), id: \.element.id) { index, group in
                        let selected = index == shortcuts.safeGroup
                        Button { select(index) } label: {
                            Text(group.name)
                                .font(NotchFont.label(1.02))
                                .foregroundStyle(selected ? .white : NotchColors.textSecondary)
                                .padding(.horizontal, 9).frame(height: 20)
                                .background {
                                    if selected {
                                        Capsule().fill(Color.white.opacity(0.15))
                                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5))
                                            .matchedGeometryEffect(id: "segment", in: segment)
                                    }
                                }
                                .contentShape(Capsule())
                        }
                        .buttonStyle(PressableStyle(scale: 0.95))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(1.5)
                .background(Capsule().fill(Color.white.opacity(0.05)))
            }
            Spacer(minLength: 0)
            Menu {
                Button("Abrir todos deste grupo") { shortcuts.openAll() }
                Divider()
                Button("Adicionar aplicativo ou pasta…") { shortcuts.pickAndAdd() }
                Menu("Adicionar atalho do app Atalhos") {
                    if shortcuts.availableShortcuts.isEmpty { Text("Nenhum atalho encontrado") }
                    ForEach(shortcuts.availableShortcuts, id: \.self) { name in
                        Button(name) { shortcuts.addShortcut(named: name) }
                    }
                }
                Divider()
                Toggle("Ícones crescem perto do cursor", isOn: Binding(
                    get: { AppEnvironment.shared.settings.dockMagnification },
                    set: { AppEnvironment.shared.settings.dockMagnification = $0 }))
                Divider()
                Button("Novo grupo…") { newName = ""; renaming = false; naming = true; nameFocused = true }
                Button("Renomear este grupo…") {
                    newName = shortcuts.groups.isEmpty ? "" : shortcuts.groups[shortcuts.safeGroup].name
                    renaming = true; naming = true; nameFocused = true
                }
                Button("Remover este grupo") { shortcuts.removeCurrentGroup() }.disabled(shortcuts.groups.count < 2)
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 11, weight: .bold)).foregroundStyle(NotchColors.textSecondary)
                    .frame(width: 22, height: 20)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .onAppear { shortcuts.loadAvailableShortcuts() }
            .accessibilityLabel("Opções dos atalhos")
        }
        .zIndex(0)
    }

    private func commitName() {
        let n = newName.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        if renaming { shortcuts.renameCurrentGroup(to: n) } else { shortcuts.addGroup(named: n) }
        naming = false
    }
}

/// Fileira de ícones com ampliação magnética: o ícone sob o cursor cresce, os vizinhos acompanham
/// em menor grau e se afastam para os lados, seguindo o ponteiro em tempo real.
private struct DockRow: View {
    let items: [ShortcutItem]
    @ObservedObject private var settings = AppEnvironment.shared.settings
    @State private var pointer: CGFloat?

    private let base: CGFloat = 32
    private let gap: CGFloat = 9
    private let boost: CGFloat = 0.42

    var body: some View {
        GeometryReader { geo in
            let slot = min(base + gap, geo.size.width / CGFloat(max(1, items.count)))
            let icon = min(base, slot - 4)
            let start = (geo.size.width - slot * CGFloat(items.count)) / 2
            let magnify = settings.dockMagnification && !settings.shouldReduceMotion
            let scales: [CGFloat] = items.indices.map { i in
                guard magnify, let x = pointer else { return 1 }
                let d = (x - (start + slot * (CGFloat(i) + 0.5))) / (slot * 1.25)
                return 1 + boost * exp(-d * d)
            }
            let extras = scales.map { icon * ($0 - 1) }
            // Quanto de largura extra existe à esquerda do cursor: mantém fixo o ícone que está sob ele.
            let anchor: CGFloat = pointer.map { x in
                extras.enumerated().reduce(0) { sum, e in
                    sum + e.element * min(1, max(0, (x - (start + slot * CGFloat(e.offset))) / slot))
                }
            } ?? 0
            let hovered: Int? = pointer.flatMap { x in
                let i = Int(((x - start) / slot).rounded(.down))
                return items.indices.contains(i) ? i : nil
            }

            ZStack(alignment: .bottomLeading) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                    let before = extras.prefix(i).reduce(0, +)
                    DockIcon(item: item, side: icon, scale: scales[i], hovered: hovered == i, order: abs(i - items.count / 2))
                        .frame(width: slot)
                        .offset(x: start + slot * CGFloat(i) + before + extras[i] / 2 - anchor)
                        .zIndex(hovered == i ? 2 : 1)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottomLeading)
            .contentShape(Rectangle())
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case .active(let p): pointer = p.x
                case .ended: pointer = nil
                }
            }
            .animation(.interactiveSpring(response: 0.17, dampingFraction: 0.8), value: pointer)
        }
    }
}

private struct DockIcon: View {
    let item: ShortcutItem
    let side: CGFloat
    let scale: CGFloat
    let hovered: Bool
    let order: Int
    @ObservedObject private var shortcuts = AppEnvironment.shared.shortcuts
    @ObservedObject private var badges = AppEnvironment.shared.badges
    @State private var launches = 0
    @State private var shown = false

    var body: some View {
        let running = shortcuts.isRunning(item)
        Button {
            launches += 1
            shortcuts.open(item)
        } label: {
            VStack(spacing: 2) {
                Group {
                    if item.kind == .link || item.kind == .shortcut {
                        RoundedRectangle(cornerRadius: side * 0.24, style: .continuous)
                            .fill((item.kind == .link ? NotchColors.blue : NotchColors.orange).opacity(0.25))
                            .overlay(Image(systemName: item.kind == .link ? "link" : "bolt.fill")
                                .font(.system(size: side * 0.4, weight: .semibold))
                                .foregroundStyle(item.kind == .link ? NotchColors.blue : NotchColors.orange))
                            .padding(side * 0.08)
                    } else {
                        Image(nsImage: shortcuts.icon(for: item)).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    }
                }
                .frame(width: side, height: side)
                .overlay(alignment: .topTrailing) {
                    if item.kind == .app, let badge = badges.badge(forPath: item.target) {
                        Text(badge)
                            .font(.system(size: 8.5, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 3.5).frame(minWidth: 14, minHeight: 14)
                            .background(Capsule().fill(NotchColors.red))
                            .overlay(Capsule().strokeBorder(Color.black.opacity(0.85), lineWidth: 1.2))
                            .offset(x: 4, y: -3)
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    }
                }
                .scaleEffect(scale, anchor: .bottom)
                .keyframeAnimator(initialValue: CGFloat(0), trigger: launches) { view, y in
                    view.offset(y: y)
                } keyframes: { _ in
                    SpringKeyframe(-13, duration: 0.16, spring: .snappy)
                    SpringKeyframe(0, duration: 0.2, spring: .bouncy)
                    SpringKeyframe(-6, duration: 0.14, spring: .snappy)
                    SpringKeyframe(0, duration: 0.24, spring: .bouncy)
                }
                Circle()
                    .fill(Color.white.opacity(0.75))
                    .frame(width: 3, height: 3)
                    .opacity(running ? 1 : 0)
                    .scaleEffect(running ? 1 : 0.2)
                    .animation(.spring(response: 0.35, dampingFraction: 0.6), value: running)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.9))
        .overlay(alignment: .top) {
            if hovered {
                Text(item.name)
                    .font(NotchFont.micro(1.05))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 7).frame(height: 17)
                    .background(Capsule().fill(Color(hex: 0x3A3A3C)).shadow(color: .black.opacity(0.5), radius: 5, y: 2))
                    .offset(y: -(side * (scale - 1)) - 20)
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .bottom)))
            }
        }
        .animation(.easeOut(duration: MotionTokens.hoverFeedback), value: hovered)
        .opacity(shown ? 1 : 0)
        .scaleEffect(shown ? 1 : 0.6, anchor: .bottom)
        .onAppear {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.68).delay(0.06 + Double(order) * MotionTokens.iconStagger)) { shown = true }
        }
        .contextMenu {
            Button("Abrir") { shortcuts.open(item) }
            if item.kind == .app || item.kind == .folder {
                Button("Mostrar no Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.target)]) }
            }
            Divider()
            Button("Mover para a esquerda") { shortcuts.move(item, by: -1) }
            Button("Mover para a direita") { shortcuts.move(item, by: 1) }
            Menu("Mover para a categoria") {
                ForEach(Array(shortcuts.groups.enumerated()), id: \.element.id) { index, group in
                    if index != shortcuts.safeGroup { Button(group.name) { shortcuts.move(item, toGroup: index) } }
                }
            }
            Divider()
            Button("Remover atalho") { shortcuts.remove(item) }
        }
        .accessibilityLabel(badges.badge(forPath: item.target).map { "\(item.name), \($0) notificações" } ?? item.name)
        .accessibilityHint(running ? "Aberto" : "")
    }
}
