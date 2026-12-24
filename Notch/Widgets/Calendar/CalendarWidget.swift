import SwiftUI

struct CalendarWidget: View {
    let size: WidgetSize
    @ObservedObject private var calendar = AppEnvironment.shared.calendar
    @ObservedObject private var settings = AppEnvironment.shared.settings
    @State private var creating = false
    @State private var newTitle = ""
    @FocusState private var titleFocused: Bool

    var body: some View {
        if !settings.calendarEnabled || !calendar.authorized {
            // A data de hoje não depende de permissão; os compromissos sim.
            HStack(spacing: 10) {
                VStack(spacing: -1) {
                    Text(Date().formatted(.dateTime.weekday(.abbreviated)).uppercased().replacingOccurrences(of: ".", with: ""))
                        .font(.system(size: 8.5, weight: .bold)).foregroundStyle(NotchColors.red)
                    Text(Date().formatted(.dateTime.day()))
                        .font(NotchFont.digits(17, weight: .semibold)).foregroundStyle(.white)
                }
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.08)))
                if size == .large || size == .wide || size == .full {
                    VStack(alignment: .leading, spacing: 1) {
                        Text({ let t = Date().formatted(.dateTime.weekday(.wide).day().month(.wide)); return t.prefix(1).uppercased() + t.dropFirst() }())
                            .font(NotchFont.title(0.95)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                        Text("Conecte para ver compromissos")
                            .font(NotchFont.caption(0.95)).foregroundStyle(NotchColors.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 4)
                    PillButton(title: "Conectar") { calendar.enable() }
                } else {
                    // Cartão estreito: o botão desce para o texto não ser cortado.
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Calendário").font(NotchFont.title(0.95)).foregroundStyle(.white).lineLimit(1)
                        PillButton(title: "Conectar") { calendar.enable() }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .top, spacing: 12) {
                if size == .large {
                    MonthGrid().frame(width: 128)
                }
                VStack(alignment: .leading, spacing: 5) {
                    header
                    if creating {
                        createField
                    } else {
                        eventList
                    }
                    Spacer(minLength: 0)
                }
            }
            .onAppear { calendar.reload() }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(Date().formatted(.dateTime.weekday(.wide)).capitalized)
                .font(NotchFont.title())
                .foregroundStyle(NotchColors.red)
                .lineLimit(1)
            if size != .large {
                Text(Date().formatted(.dateTime.day().month(.abbreviated)))
                    .font(NotchFont.caption())
                    .foregroundStyle(NotchColors.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if size != .small {
                IconButton(symbol: creating ? "xmark" : "plus", size: 10, diameter: 20, help: "Novo evento") {
                    creating.toggle()
                    titleFocused = creating
                }
                IconButton(symbol: "arrow.up.forward.app", size: 10, diameter: 20, help: "Abrir Calendário") {
                    calendar.openCalendarApp()
                }
            }
        }
    }

    private var createField: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Título do evento", text: $newTitle)
                .textFieldStyle(.plain)
                .font(NotchFont.body())
                .focused($titleFocused)
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.08)))
                .onSubmit(create)
            HStack {
                Text("Uma hora, na próxima hora cheia").font(NotchFont.micro()).foregroundStyle(NotchColors.textTertiary)
                Spacer(minLength: 0)
                PillButton(title: "Criar", tint: settings.accent, action: create)
            }
        }
    }

    private func create() {
        let t = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        if calendar.createEvent(title: t) {
            newTitle = ""
            creating = false
        }
    }

    @ViewBuilder
    private var eventList: some View {
        let list = Array(calendar.upcoming.prefix(size == .small ? 2 : 3))
        if list.isEmpty {
            Text("Sem compromissos hoje nem amanhã.")
                .font(NotchFont.caption())
                .foregroundStyle(NotchColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            ForEach(list) { e in
                EventRow(event: e, compact: size == .small, tomorrow: calendar.isTomorrow(e), hideDetails: settings.privacyMode)
            }
        }
    }
}

private struct EventRow: View {
    let event: CalendarEvent
    let compact: Bool
    let tomorrow: Bool
    let hideDetails: Bool
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 6) {
            Capsule().fill(event.color).frame(width: 3, height: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(hideDetails ? "Compromisso" : event.title)
                    .font(NotchFont.body().weight(.medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(subtitle)
                    .font(NotchFont.micro())
                    .foregroundStyle(NotchColors.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if !compact, let url = event.meetingURL, isSoon {
                PillButton(title: "Entrar", symbol: "video.fill", tint: NotchColors.green) { NSWorkspace.shared.open(url) }
            }
        }
        .padding(.vertical, 1)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(hovering ? 0.06 : 0)).padding(.horizontal, -4))
        .onHover { hovering = $0 }
        .onTapGesture { AppEnvironment.shared.calendar.openCalendarApp(at: event.start) }
        .accessibilityElement(children: .combine)
    }

    private var isSoon: Bool { event.start.timeIntervalSinceNow < 15 * 60 && event.end > Date() }

    private var subtitle: String {
        var parts: [String] = []
        if tomorrow { parts.append("Amanhã") }
        if event.isAllDay {
            parts.append("Dia inteiro")
        } else {
            parts.append(event.start.formatted(date: .omitted, time: .shortened))
            parts.append(event.durationText)
            let delta = event.start.timeIntervalSinceNow
            if delta > 0, delta < 3600 * 3, !tomorrow {
                let m = Int(delta / 60)
                parts.append(m < 60 ? "em \(max(1, m)) min" : "em \(m / 60) h \(m % 60) min")
            } else if delta <= 0 {
                parts.append("agora")
            }
        }
        if !hideDetails, !compact, let loc = event.location, event.meetingURL == nil { parts.append(loc) }
        return parts.joined(separator: " · ")
    }
}

/// Calendário mensal compacto.
private struct MonthGrid: View {
    private let cal = Calendar.current

    var body: some View {
        let today = Date()
        let comps = cal.dateComponents([.year, .month], from: today)
        let first = cal.date(from: comps) ?? today
        let days = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let offset = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let todayDay = cal.component(.day, from: today)
        let symbols = rotatedSymbols()
        let cells = offset + days
        let rows = Int((Double(cells) / 7).rounded(.up))

        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(todayDay)").font(NotchFont.digits(20, weight: .semibold)).foregroundStyle(.white)
                Text(today.formatted(.dateTime.month(.wide)).capitalized)
                    .font(NotchFont.caption()).foregroundStyle(NotchColors.textSecondary).lineLimit(1)
            }
            Grid(horizontalSpacing: 0, verticalSpacing: 1) {
                GridRow {
                    ForEach(0..<7, id: \.self) { i in
                        Text(symbols[i]).font(.system(size: 7.5, weight: .semibold))
                            .foregroundStyle(NotchColors.textTertiary).frame(maxWidth: .infinity)
                    }
                }
                ForEach(0..<rows, id: \.self) { r in
                    GridRow {
                        ForEach(0..<7, id: \.self) { c in
                            let day = r * 7 + c - offset + 1
                            if day >= 1 && day <= days {
                                Text("\(day)")
                                    .font(.system(size: 8.5, weight: day == todayDay ? .bold : .regular).monospacedDigit())
                                    .foregroundStyle(day == todayDay ? .white : NotchColors.textSecondary)
                                    .frame(width: 14, height: 11.5)
                                    .background(Circle().fill(day == todayDay ? NotchColors.red : .clear).frame(width: 14, height: 14))
                                    .frame(maxWidth: .infinity)
                            } else {
                                Color.clear.frame(height: 11.5)
                            }
                        }
                    }
                }
            }
        }
        .accessibilityLabel("Calendário do mês")
    }

    private func rotatedSymbols() -> [String] {
        let s = cal.veryShortStandaloneWeekdaySymbols
        let shift = cal.firstWeekday - 1
        return Array(s[shift...] + s[..<shift])
    }
}
