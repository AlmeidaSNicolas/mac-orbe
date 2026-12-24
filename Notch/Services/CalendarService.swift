import AppKit
import EventKit
import SwiftUI

struct CalendarEvent: Identifiable, Equatable {
    let id: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var location: String?
    var color: Color
    var meetingURL: URL?
    var meetingService: String?

    var durationText: String {
        if isAllDay { return "Dia inteiro" }
        let minutes = Int(end.timeIntervalSince(start) / 60)
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }
}

/// Calendário do macOS pelo EventKit. Só pede acesso quando o usuário ativa o widget.
final class CalendarService: ObservableObject {
    @Published private(set) var events: [CalendarEvent] = []
    @Published private(set) var authorized = false
    @Published private(set) var calendars: [EKCalendar] = []

    private let store = EKEventStore()
    private let settings: AppSettings
    private let activities: ActivityManager
    private var observer: NSObjectProtocol?
    private var timer: Timer?
    private var alerted = Set<String>()

    init(settings: AppSettings, activities: ActivityManager) {
        self.settings = settings
        self.activities = activities
    }

    func start() {
        authorized = PermissionManager.calendarStatus == .fullAccess
        guard settings.calendarEnabled, authorized else { return }
        activate()
    }

    /// Chamado pelo botão "Ativar calendário".
    func enable() {
        settings.calendarEnabled = true
        if PermissionManager.calendarStatus == .fullAccess {
            authorized = true
            activate()
            return
        }
        if PermissionManager.calendarStatus != .notDetermined {
            PermissionManager.openSettings(.calendars)
            return
        }
        // O pedido de permissão precisa do aplicativo em primeiro plano para aparecer.
        NSApp.activate(ignoringOtherApps: true)
        store.requestFullAccessToEvents { [weak self] ok, _ in
            DispatchQueue.main.async {
                self?.authorized = ok
                if ok { self?.activate() }
            }
        }
    }

    func disable() {
        settings.calendarEnabled = false
        timer?.invalidate(); timer = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        events = []
        activities.removeLive("meeting")
    }

    private func activate() {
        if observer == nil {
            observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
                self?.reload()
            }
        }
        timer?.invalidate()
        // Uma checagem por minuto basta para os avisos de reunião e é praticamente gratuita.
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 10
        RunLoop.main.add(t, forMode: .common)
        timer = t
        reload()
    }

    func reload() {
        guard authorized, settings.calendarEnabled else { return }
        calendars = store.calendars(for: .event).sorted { $0.title < $1.title }
        let excluded = Set(settings.calendarExcluded)
        let visible = calendars.filter { !excluded.contains($0.calendarIdentifier) }
        guard !visible.isEmpty else { events = []; return }
        let cal = Calendar.current
        let from = cal.startOfDay(for: Date())
        let to = cal.date(byAdding: .day, value: 2, to: from) ?? from.addingTimeInterval(172_800)
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: visible)
        let found = store.events(matching: predicate).sorted { $0.startDate < $1.startDate }
        events = found.map { e in
            let (url, service) = CalendarService.meetingLink(in: e)
            return CalendarEvent(id: (e.eventIdentifier ?? UUID().uuidString) + "\(e.startDate.timeIntervalSince1970)",
                                 title: e.title ?? "Sem título", start: e.startDate, end: e.endDate,
                                 isAllDay: e.isAllDay, location: e.location?.isEmpty == false ? e.location : nil,
                                 color: Color(nsColor: e.calendar.color), meetingURL: url, meetingService: service)
        }
        tick()
    }

    /// Eventos de hoje que ainda não terminaram, seguidos dos de amanhã.
    var upcoming: [CalendarEvent] {
        let now = Date()
        return events.filter { $0.end > now }
    }

    func isTomorrow(_ e: CalendarEvent) -> Bool { Calendar.current.isDateInTomorrow(e.start) }

    /// Próximo compromisso com hora marcada que começa em até 15 minutos (ou começou há menos de 5).
    var soon: CalendarEvent? {
        guard authorized, settings.calendarEnabled, settings.meetingAlerts else { return nil }
        let now = Date()
        return events.first { !$0.isAllDay && $0.end > now && $0.start.timeIntervalSince(now) <= 15 * 60
            && $0.start.timeIntervalSince(now) > -5 * 60 }
    }

    static func countdown(to start: Date) -> String {
        let delta = start.timeIntervalSinceNow
        if delta <= 30 { return "agora" }
        return "em \(max(1, Int((delta / 60).rounded()))) min"
    }

    /// Contagem nas laterais do notch fechado; clicar abre a pauta.
    private func updateCountdown() {
        guard let e = soon else { activities.removeLive("meeting"); return }
        let text = CalendarService.countdown(to: e.start)
        activities.setLive(LiveActivity(id: "meeting", priority: 40,
            leading: AnyView(Image(systemName: e.meetingURL != nil ? "video.fill" : "calendar")
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(NotchColors.green)),
            trailing: AnyView(Text(text).font(NotchFont.digits(10, weight: .semibold)).foregroundStyle(NotchColors.green)
                .lineLimit(1).minimumScaleFactor(0.7)),
            kind: .prompter))
    }

    private func tick() {
        updateCountdown()
        guard settings.meetingAlerts else { return }
        let now = Date()
        for e in events where !e.isAllDay && !alerted.contains(e.id) {
            let delta = e.start.timeIntervalSince(now)
            guard delta > 0, delta <= 5 * 60 + 30 else { continue }
            alerted.insert(e.id)
            let minutes = max(1, Int((delta / 60).rounded()))
            let title = settings.privacyMode ? "Compromisso" : e.title
            activities.post(TemporaryActivity(
                symbol: e.meetingURL != nil ? "video.fill" : "calendar",
                tint: NotchColors.green,
                title: "Reunião em \(minutes) min",
                subtitle: title,
                actionTitle: e.meetingURL != nil ? "Entrar" : nil,
                action: e.meetingURL.map { url in { NSWorkspace.shared.open(url) } },
                secondaryTitle: "Ver pauta",
                secondaryAction: { AppEnvironment.shared.manager.open(showing: .prompter, pin: true) },
                duration: 8))
        }
    }

    static let meetingPatterns: [(String, String)] = [
        ("Google Meet", #"https://meet\.google\.com/[a-z0-9\-?=&%_/]+"#),
        ("Zoom", #"https://[a-z0-9.\-]*zoom\.us/[a-z]/[^\s<>"]+"#),
        ("Microsoft Teams", #"https://teams\.(microsoft|live)\.com/[^\s<>"]+"#),
        ("Webex", #"https://[a-z0-9.\-]*webex\.com/[^\s<>"]+"#),
    ]

    static func meetingLink(in event: EKEvent) -> (URL?, String?) {
        let text = [event.url?.absoluteString, event.location, event.notes].compactMap { $0 }.joined(separator: "\n")
        for (name, pattern) in meetingPatterns {
            if let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]),
               let url = URL(string: String(text[range])) {
                return (url, name)
            }
        }
        return (nil, nil)
    }

    func openCalendarApp(at date: Date? = nil) {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// Cria um evento de uma hora, começando na próxima hora cheia.
    @discardableResult
    func createEvent(title: String) -> Bool {
        guard authorized, let calendar = store.defaultCalendarForNewEvents else { return false }
        let cal = Calendar.current
        let nextHour = cal.nextDate(after: Date(), matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? Date()
        let e = EKEvent(eventStore: store)
        e.title = title
        e.startDate = nextHour
        e.endDate = nextHour.addingTimeInterval(3600)
        e.calendar = calendar
        do { try store.save(e, span: .thisEvent); reload(); return true } catch { return false }
    }

    func setCalendar(_ id: String, visible: Bool) {
        var list = settings.calendarExcluded.filter { $0 != id }
        if !visible { list.append(id) }
        settings.calendarExcluded = list
        reload()
    }
}
