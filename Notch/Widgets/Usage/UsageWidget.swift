import SwiftUI

extension UsageWindow {
    var text: String { "\(Int(usedPercentage.rounded()))%" }

    var tint: Color { usedPercentage >= 95 ? NotchColors.red : usedPercentage >= 80 ? NotchColors.yellow : .white }

    var resetText: String {
        let locale = Locale(identifier: "pt_BR")
        if resetsAt.timeIntervalSinceNow < 86_400 {
            return "Renova às \(resetsAt.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(locale)))"
        }
        let day = resetsAt.formatted(.dateTime.weekday(.wide).locale(locale)).replacingOccurrences(of: "-feira", with: "")
        return "Renova \(["sábado", "domingo"].contains(day) ? "no" : "na") \(day)"
    }
}

private struct ClaudeLogo: View {
    private static let image: NSImage = {
        guard let url = Bundle.main.url(forResource: "logo-claude", withExtension: "svg"), let image = NSImage(contentsOf: url) else { return NSImage() }
        // O SwiftUI rasteriza o SVG no tamanho da imagem; pequena, ela sairia borrada.
        image.size = NSSize(width: 128, height: 128)
        return image
    }()
    var body: some View { Image(nsImage: Self.image).resizable().interpolation(.high).aspectRatio(contentMode: .fit) }
}

struct UsageRing: View {
    let account: UsageAccount
    let diameter: CGFloat
    let lineWidth: CGFloat
    @ObservedObject private var usage = AppEnvironment.shared.usage

    var body: some View {
        let w = usage.window(account, \.fiveHour)
        RingGauge(progress: (w?.usedPercentage ?? 0) / 100, tint: w?.tint ?? .clear, lineWidth: lineWidth)
            .padding(lineWidth / 2)
            .overlay { ClaudeLogo().frame(width: diameter * 0.52, height: diameter * 0.52) }
            .frame(width: diameter, height: diameter)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(account.name) \(account.label)")
            .accessibilityValue(w.map { "\($0.text) da janela de 5 horas" } ?? "Sem dados")
    }
}

struct UsageCompactSide: View {
    let leading: Bool
    let height: CGFloat
    @ObservedObject private var usage = AppEnvironment.shared.usage
    @ObservedObject private var settings = AppEnvironment.shared.settings

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(usage.visible.enumerated()).filter { $0.offset.isMultiple(of: 2) == leading }, id: \.element.id) { _, account in
                // O anel fica sempre na ponta de fora e o número, voltado para a câmera.
                HStack(spacing: 0) {
                    if !leading, settings.usagePercent { percent(account) }
                    UsageRing(account: account, diameter: min(24, height - 8), lineWidth: 2)
                        .frame(width: NotchSpacing.usageRing)
                    if leading, settings.usagePercent { percent(account) }
                }
                .frame(width: usage.itemWidth)
            }
        }
        .frame(width: usage.sideWidth, alignment: leading ? .leading : .trailing)
    }

    private func percent(_ account: UsageAccount) -> some View {
        let w = usage.window(account, \.fiveHour)
        return Text(w?.text ?? "–")
            .font(NotchFont.digits(11))
            .foregroundStyle(w?.tint ?? NotchColors.textSecondary)
            .lineLimit(1)
            .frame(width: NotchSpacing.usagePercent, alignment: leading ? .leading : .trailing)
    }
}

struct UsageWidget: View {
    let size: WidgetSize
    @ObservedObject private var usage = AppEnvironment.shared.usage

    var body: some View {
        if usage.visible.isEmpty {
            EmptyState(symbol: WidgetKind.usage.symbol, text: "Nenhuma conta escolhida.", actionTitle: "Escolher") {
                AppEnvironment.shared.showSettings(section: .widgets)
            }
        } else if size == .small {
            small
        } else if usage.visible.count == 1 {
            single(usage.visible[0])
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(usage.visible) { account in
                        if account != usage.visible.first { NotchColors.separator.frame(height: 1) }
                        HStack(spacing: 12) {
                            VStack(spacing: 3) {
                                ClaudeLogo().frame(width: 20, height: 20)
                                Text(account.label).font(NotchFont.micro()).foregroundStyle(NotchColors.textSecondary).lineLimit(1)
                            }
                            .frame(width: 42)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(account.name) \(account.label)")
                            UsageBar(title: "5 horas", window: usage.window(account, \.fiveHour))
                            UsageBar(title: "Semana", window: usage.window(account, \.week))
                        }
                        .frame(height: 55)
                    }
                }
            }
        }
    }

    private func single(_ account: UsageAccount) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                ClaudeLogo().frame(width: 16, height: 16)
                Text(account.name).font(NotchFont.title()).foregroundStyle(.white)
            }
            Spacer(minLength: 4)
            UsageBar(title: "5 horas", window: usage.window(account, \.fiveHour))
            Spacer(minLength: 4)
            UsageBar(title: "Semana", window: usage.window(account, \.week))
        }
    }

    private var small: some View {
        let count = usage.visible.count
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: min(2, count))
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(usage.visible.prefix(4)) { account in
                let w = usage.window(account, \.fiveHour)
                VStack(spacing: count > 2 ? 3 : 5) {
                    UsageRing(account: account, diameter: count == 1 ? 60 : count == 2 ? 48 : 30, lineWidth: count > 2 ? 2.5 : 3.5)
                    Text(w?.text ?? "–").font(NotchFont.digits(count > 2 ? 11.5 : 14)).foregroundStyle(w?.tint ?? NotchColors.textSecondary)
                    if count <= 2 {
                        Text(count == 2 ? account.label : w?.resetText ?? "Sem dados ainda")
                            .font(NotchFont.micro()).foregroundStyle(NotchColors.textSecondary).lineLimit(1)
                    }
                }
                .help("\(account.name) \(account.label)")
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct UsageBar: View {
    let title: String
    let window: UsageWindow?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).foregroundStyle(.white)
                Spacer(minLength: 0)
                Text(window?.text ?? "–").monospacedDigit().foregroundStyle(window?.tint ?? NotchColors.textSecondary)
            }
            .font(NotchFont.label())
            BarGauge(progress: (window?.usedPercentage ?? 0) / 100, tint: window?.tint ?? .clear)
            Text(window?.resetText ?? "Atualiza ao usar o Claude").font(NotchFont.micro()).foregroundStyle(NotchColors.textSecondary).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}
