import AppKit
import SwiftUI

enum TimerMode: String, Codable, CaseIterable, Identifiable {
    case timer, pomodoro, stopwatch
    var id: String { rawValue }
    var title: String {
        switch self {
        case .timer: return "Temporizador"
        case .pomodoro: return "Pomodoro"
        case .stopwatch: return "Cronômetro"
        }
    }
}

/// Temporizador baseado em datas, não em contagem de tiques:
/// o tempo continua certo depois de o Mac dormir e acordar.
final class TimerService: ObservableObject {
    @Published var mode: TimerMode = .timer { didSet { if oldValue != mode { stop() } } }
    @Published private(set) var isRunning = false
    @Published private(set) var isPaused = false
    @Published private(set) var isBreak = false
    @Published private(set) var total: TimeInterval = 25 * 60
    @Published private(set) var focusedToday: TimeInterval = 0
    @Published var focusMinutes = UserDefaults.standard.object(forKey: "pomodoroFocus") as? Int ?? 25 {
        didSet { UserDefaults.standard.set(focusMinutes, forKey: "pomodoroFocus") }
    }
    @Published var breakMinutes = UserDefaults.standard.object(forKey: "pomodoroBreak") as? Int ?? 5 {
        didSet { UserDefaults.standard.set(breakMinutes, forKey: "pomodoroBreak") }
    }
    @Published var goalMinutes = UserDefaults.standard.object(forKey: "focusGoal") as? Int ?? 120 {
        didSet { UserDefaults.standard.set(goalMinutes, forKey: "focusGoal") }
    }

    static let presets = [5, 10, 15, 25, 45, 60]

    private var endDate: Date?
    private var startDate: Date?
    private var pausedRemaining: TimeInterval = 0
    private var pausedElapsed: TimeInterval = 0
    private var finishWork: DispatchWorkItem?
    private var lastTotal: TimeInterval = 25 * 60
    private var segmentStart: Date?
    private let settings: AppSettings
    private let activities: ActivityManager
    private var observers: [NSObjectProtocol] = []

    init(settings: AppSettings, activities: ActivityManager) {
        self.settings = settings
        self.activities = activities
        loadFocus()
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.reschedule() })
    }

    // MARK: - Leitura

    var isActive: Bool { isRunning || isPaused }

    func remaining(at date: Date = Date()) -> TimeInterval {
        if isPaused { return pausedRemaining }
        guard let endDate else { return total }
        return max(0, endDate.timeIntervalSince(date))
    }

    func elapsed(at date: Date = Date()) -> TimeInterval {
        if isPaused { return pausedElapsed }
        guard let startDate else { return 0 }
        return max(0, date.timeIntervalSince(startDate))
    }

    func progress(at date: Date = Date()) -> Double {
        guard mode != .stopwatch, total > 0 else { return 0 }
        return 1 - remaining(at: date) / total
    }

    func display(at date: Date = Date()) -> String {
        let t = Int((mode == .stopwatch ? elapsed(at: date) : remaining(at: date)).rounded(mode == .stopwatch ? .down : .up))
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60)
                         : String(format: "%02d:%02d", t / 60, t % 60)
    }

    var goalProgress: Double { goalMinutes > 0 ? min(1, focusedToday / Double(goalMinutes * 60)) : 0 }

    // MARK: - Controles

    func start(minutes: Int) {
        mode = mode == .stopwatch ? .timer : mode
        begin(duration: TimeInterval(minutes * 60), isBreak: false)
    }

    func startDefault() {
        switch mode {
        case .stopwatch:
            isRunning = true; isPaused = false
            startDate = Date()
            publishLive()
        case .pomodoro:
            begin(duration: TimeInterval(focusMinutes * 60), isBreak: false)
        case .timer:
            begin(duration: lastTotal, isBreak: false)
        }
    }

    func startBreak() {
        mode = .pomodoro
        begin(duration: TimeInterval(breakMinutes * 60), isBreak: true)
    }

    private func begin(duration: TimeInterval, isBreak: Bool) {
        accountFocus()
        total = duration
        lastTotal = isBreak ? lastTotal : duration
        self.isBreak = isBreak
        endDate = Date().addingTimeInterval(duration)
        segmentStart = isBreak ? nil : Date()
        isRunning = true
        isPaused = false
        reschedule()
        publishLive()
    }

    func togglePause() {
        guard isActive else { startDefault(); return }
        if isPaused {
            if mode == .stopwatch {
                startDate = Date().addingTimeInterval(-pausedElapsed)
            } else {
                endDate = Date().addingTimeInterval(pausedRemaining)
                segmentStart = isBreak ? nil : Date()
            }
            isPaused = false
            isRunning = true
            reschedule()
        } else {
            pausedRemaining = remaining()
            pausedElapsed = elapsed()
            accountFocus()
            isPaused = true
            isRunning = false
            finishWork?.cancel()
        }
        publishLive()
    }

    func stop() {
        accountFocus()
        finishWork?.cancel()
        isRunning = false
        isPaused = false
        isBreak = false
        endDate = nil
        startDate = nil
        total = lastTotal
        activities.removeLive("timer")
    }

    private func reschedule() {
        finishWork?.cancel()
        guard isRunning, mode != .stopwatch, let endDate else { return }
        let delay = endDate.timeIntervalSinceNow
        if delay <= 0 { finish(); return }
        let work = DispatchWorkItem { [weak self] in self?.finish() }
        finishWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func finish() {
        guard isRunning else { return }
        accountFocus()
        let wasBreak = isBreak
        let wasPomodoro = mode == .pomodoro
        isRunning = false
        isPaused = false
        endDate = nil
        isBreak = false
        activities.removeLive("timer")
        if settings.timerSound { NSSound(named: "Glass")?.play() }
        if wasPomodoro, !wasBreak {
            activities.post(TemporaryActivity(symbol: "checkmark.circle.fill", tint: NotchColors.green,
                title: "Foco concluído", subtitle: "Hora de uma pausa de \(breakMinutes) min",
                actionTitle: "Iniciar pausa", action: { [weak self] in self?.startBreak() },
                secondaryTitle: "Finalizar", secondaryAction: {}, duration: 10))
        } else {
            activities.post(TemporaryActivity(symbol: "bell.fill", tint: NotchColors.orange,
                title: wasBreak ? "Pausa terminada" : "Tempo esgotado",
                subtitle: wasBreak ? "Pronto para outro ciclo?" : nil,
                actionTitle: "Repetir", action: { [weak self] in self?.startDefault() },
                secondaryTitle: "Finalizar", secondaryAction: {}, duration: 10))
        }
    }

    private func publishLive() {
        guard isActive else { activities.removeLive("timer"); return }
        activities.setLive(LiveActivity(id: "timer", priority: 30,
                                        leading: AnyView(TimerCompactLeading()),
                                        trailing: AnyView(TimerCompactTrailing()),
                                        kind: .timer))
    }

    // MARK: - Meta de concentração

    private var todayKey: String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        return "focus-" + f.string(from: Date())
    }

    private func loadFocus() { focusedToday = UserDefaults.standard.double(forKey: todayKey) }

    private func accountFocus() {
        guard let s = segmentStart else { return }
        segmentStart = nil
        let limit = endDate.map { min($0, Date()) } ?? Date()
        let add = max(0, limit.timeIntervalSince(s))
        focusedToday = UserDefaults.standard.double(forKey: todayKey) + add
        UserDefaults.standard.set(focusedToday, forKey: todayKey)
    }
}

struct TimerCompactLeading: View {
    @ObservedObject private var timer = AppEnvironment.shared.timer
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            Text(timer.display(at: ctx.date))
                .font(NotchFont.digits(11.5))
                .foregroundStyle(timer.isPaused ? NotchColors.textSecondary : NotchColors.orange)
                .contentTransition(.numericText(countsDown: true))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 4)
        }
    }
}

struct TimerCompactTrailing: View {
    @ObservedObject private var timer = AppEnvironment.shared.timer
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            Group {
                if timer.mode == .stopwatch {
                    Image(systemName: "stopwatch.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(NotchColors.orange)
                } else {
                    RingGauge(progress: timer.progress(at: ctx.date), tint: timer.isBreak ? NotchColors.green : NotchColors.orange, lineWidth: 2.5)
                        .frame(width: 14, height: 14)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 8)
        }
    }
}
