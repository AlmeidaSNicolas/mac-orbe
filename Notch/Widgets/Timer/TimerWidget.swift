import SwiftUI

struct TimerWidget: View {
    let size: WidgetSize
    @ObservedObject private var timer = AppEnvironment.shared.timer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            if size == .compact {
                compact(ctx.date)
            } else {
                HStack(spacing: 10) {
                    dial(ctx.date, side: size == .small ? 62 : 78)
                    if size == .medium { side }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    if size == .small { controls.offset(y: 2) }
                }
            }
        }
    }

    private var tint: Color { timer.isBreak ? NotchColors.green : NotchColors.orange }

    private func compact(_ date: Date) -> some View {
        VStack(spacing: 6) {
            dial(date, side: 58)
            Text(timer.isActive ? (timer.isPaused ? "Pausado" : timer.mode.title) : "Iniciar")
                .font(NotchFont.micro()).foregroundStyle(NotchColors.textSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { timer.togglePause() }
    }

    private func dial(_ date: Date, side: CGFloat) -> some View {
        ZStack {
            RingGauge(progress: timer.mode == .stopwatch ? (timer.isActive ? 1 : 0) : timer.progress(at: date),
                      tint: tint, lineWidth: 4)
            Text(timer.display(at: date))
                .font(NotchFont.digits(side * 0.24))
                .foregroundStyle(.white)
                .contentTransition(.numericText(countsDown: timer.mode != .stopwatch))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(.horizontal, 6)
        }
        .frame(width: side, height: side)
        .animation(.easeOut(duration: 0.25), value: timer.display(at: date))
        .accessibilityLabel("Tempo \(timer.display(at: date))")
    }

    private var side: some View {
        VStack(alignment: .leading, spacing: 6) {
            Menu {
                ForEach(TimerMode.allCases) { m in
                    Button(m.title) { timer.mode = m }
                }
            } label: {
                HStack(spacing: 3) {
                    Text(timer.isBreak ? "Pausa" : timer.mode.title).font(NotchFont.label())
                    Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
                }
                .foregroundStyle(.white)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .tint(.white)
            .fixedSize()

            if timer.isActive || timer.mode != .timer {
                controls
                if timer.mode == .pomodoro {
                    VStack(alignment: .leading, spacing: 2) {
                        BarGauge(progress: timer.goalProgress, tint: NotchColors.green, height: 3)
                        Text("Meta: \(Int(timer.focusedToday / 60)) de \(timer.goalMinutes) min")
                            .font(NotchFont.micro()).foregroundStyle(NotchColors.textTertiary).lineLimit(1)
                    }
                }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
                    ForEach(TimerService.presets, id: \.self) { m in
                        Button { timer.start(minutes: m) } label: {
                            Text("\(m)")
                                .font(NotchFont.digits(11, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity).frame(height: 24)
                                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.1)))
                        }
                        .buttonStyle(PressableStyle(scale: 0.92))
                        .help("\(m) minutos")
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var controls: some View {
        HStack(spacing: 4) {
            IconButton(symbol: timer.isRunning ? "pause.fill" : "play.fill", size: 11, diameter: 26, tint: tint,
                       active: true, help: timer.isRunning ? "Pausar" : "Iniciar") { timer.togglePause() }
            if timer.isActive {
                IconButton(symbol: "stop.fill", size: 10, diameter: 26, active: true, help: "Finalizar") { timer.stop() }
            }
        }
    }
}
