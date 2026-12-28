import SwiftUI
import AppKit

/// Saída, microfone e o volume de cada aplicativo.
struct SoundPanel: View {
    @ObservedObject private var mixer = AppEnvironment.shared.mixer
    @ObservedObject private var settings = AppEnvironment.shared.settings

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 10) {
                CentralCard { DeviceControl(side: mixer.output, input: false, accent: settings.accent) }
                CentralCard { DeviceControl(side: mixer.input, input: true, accent: settings.accent, listening: mixer.listening) }
            }
            .frame(width: 330)
            CentralCard(padding: 0) { apps }
        }
        .onAppear { mixer.beginViewing() }
        .onDisappear { mixer.endViewing() }
    }

    private var apps: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Volume por aplicativo").font(NotchFont.title(0.95)).foregroundStyle(.white)
                Spacer()
                if !mixer.volumes.isEmpty || !mixer.mutedApps.isEmpty {
                    PillButton(title: "Tudo em 100%") { mixer.resetApps() }
                }
            }
            .frame(height: 22)
            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 4)
            if mixer.apps.isEmpty {
                CentralNote(symbol: "speaker.slash", text: "Abra um aplicativo que toca som\ne ele aparece aqui.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(mixer.apps) { AppVolumeRow(app: $0) }
                    }
                    .padding(.horizontal, 6).padding(.bottom, 8)
                }
                .scrollIndicators(.never)
            }
        }
    }
}

private struct DeviceControl: View {
    let side: AudioMixerService.Side
    let input: Bool
    let accent: Color
    var listening: [ProcessOwner] = []
    private var mixer: AudioMixerService { AppEnvironment.shared.mixer }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(input ? "Microfone" : "Saída de som").font(NotchFont.title(0.95)).foregroundStyle(.white)
                Spacer(minLength: 0)
                if input, !listening.isEmpty {
                    HStack(spacing: 4) {
                        Circle().fill(NotchColors.orange).frame(width: 6, height: 6)
                        Text("Em uso: " + listening.map(\.name).joined(separator: ", "))
                            .font(NotchFont.micro()).foregroundStyle(NotchColors.textSecondary).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 6)
            Menu {
                ForEach(side.devices) { d in
                    Button { mixer.select(d, input: input) } label: {
                        Label(d.name, systemImage: d.id == side.current ? "checkmark" : d.symbol)
                    }
                }
                Divider()
                Button("Ajustes de Som…") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension") { NSWorkspace.shared.open(url) }
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: side.device?.symbol ?? "questionmark").font(.system(size: 12, weight: .medium)).frame(width: 18)
                    Text(side.device?.name ?? (input ? "Nenhum microfone" : "Nenhuma saída")).font(NotchFont.body()).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(NotchColors.textSecondary)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.09)))
                .contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain)
            .accessibilityLabel(input ? "Escolher microfone" : "Escolher saída de som")
            Spacer(minLength: 6)
            if let volume = side.volume {
                HStack(spacing: 8) {
                    IconButton(symbol: symbol(volume), size: 12, tint: side.muted ? NotchColors.red : .white,
                               help: side.muted ? "Ligar" : "Silenciar") { mixer.setMuted(!side.muted, input: input) }
                        .disabled(!side.canMute)
                    LevelSlider(value: volume, tint: accent, dimmed: side.muted, label: input ? "Volume do microfone" : "Volume da saída") {
                        mixer.setVolume($0, input: input)
                    }
                    Text(side.muted ? "Mudo" : volume.percentText).font(NotchFont.digits(11, weight: .medium))
                        .foregroundStyle(side.muted ? NotchColors.red : .white).frame(width: 38, alignment: .trailing)
                }
            } else {
                Text(side.current == 0 ? "Conecte um aparelho para ajustar." : "Este aparelho só ajusta o volume nele mesmo.")
                    .font(NotchFont.caption()).foregroundStyle(NotchColors.textSecondary).frame(height: 24)
            }
        }
    }

    private func symbol(_ v: Double) -> String {
        if input { return side.muted ? "mic.slash.fill" : "mic.fill" }
        if side.muted || v == 0 { return "speaker.slash.fill" }
        return v < 0.34 ? "speaker.wave.1.fill" : (v < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")
    }
}

private struct AppVolumeRow: View {
    let app: AudioMixerService.App
    @ObservedObject private var mixer = AppEnvironment.shared.mixer
    @ObservedObject private var settings = AppEnvironment.shared.settings

    var body: some View {
        let volume = mixer.volume(of: app.id), muted = mixer.isMuted(app.id)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 9) {
                OwnerIcon(owner: app.owner, size: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(app.owner.name).font(NotchFont.body()).foregroundStyle(.white).lineLimit(1)
                    if app.playing { Text("Tocando").font(NotchFont.micro()).foregroundStyle(NotchColors.green) }
                }
                .frame(width: 128, alignment: .leading)
                IconButton(symbol: muted || volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", size: 11,
                           tint: muted ? NotchColors.red : NotchColors.textSecondary,
                           help: muted ? "Ligar o som" : "Silenciar \(app.owner.name)") { mixer.toggleMute(app: app.id) }
                LevelSlider(value: volume, maximum: AudioMixerService.maximum, tint: settings.accent, dimmed: muted,
                            label: "Volume de \(app.owner.name)") { mixer.setVolume($0, app: app.id) }
                Text(muted ? "Mudo" : volume.percentText).font(NotchFont.digits(11, weight: .medium))
                    .foregroundStyle(muted ? NotchColors.red : .white).frame(width: 38, alignment: .trailing)
            }
            .frame(height: 36)
            if mixer.states[app.id] == .noSound {
                HStack(spacing: 6) {
                    Text("O som não chegou ao Orbe. Permita em Gravação de Áudio do Sistema.")
                        .font(NotchFont.micro()).foregroundStyle(NotchColors.yellow).lineLimit(1)
                    Spacer(minLength: 0)
                    PillButton(title: "Abrir Ajustes") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) }
                    }
                    PillButton(title: "Tentar de novo") { mixer.retry(app: app.id) }
                }
                .padding(.leading, 33).padding(.bottom, 4)
            }
        }
        .padding(.horizontal, 6)
        .opacity(app.playing || volume != 1 || muted ? 1 : 0.8)
    }
}
