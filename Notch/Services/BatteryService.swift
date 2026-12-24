import AppKit
import SwiftUI
import IOKit.ps
import CoreAudio
import AudioToolbox
import Darwin

struct SystemMetrics: Equatable {
    var cpu: Double = 0
    var memory: Double = 0
    var memoryUsedGB: Double = 0
    var memoryTotalGB: Double = 0
    var diskFreeGB: Double = 0
    var diskTotalGB: Double = 0
    var netDown: Double = 0
    var netUp: Double = 0
    var audioDevice = ""
    var volume: Double?
    var cpuHistory: [Double] = []
}

struct BatteryState: Equatable {
    var hasBattery = false
    var level: Double = 0
    var isCharging = false
    var isPluggedIn = false
    var minutesRemaining: Int?
    var lowPowerMode = false
}

/// Bateria (por eventos do sistema) e métricas do Mac (só enquanto algum widget está visível).
final class SystemService: ObservableObject {
    @Published private(set) var battery = BatteryState()
    @Published private(set) var metrics = SystemMetrics()

    private let settings: AppSettings
    private let activities: ActivityManager
    private var powerSource: CFRunLoopSource?
    private var timer: Timer?
    private var viewers = 0
    private var lastCPU: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)?
    private var lastNet: (down: UInt64, up: UInt64, date: Date)?

    init(settings: AppSettings, activities: ActivityManager) {
        self.settings = settings
        self.activities = activities
    }

    func start() {
        readBattery(announce: false)
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let me = Unmanaged<SystemService>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async { me.readBattery(announce: true) }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            powerSource = source
        }
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.battery.lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }

    // MARK: - Bateria

    private func readBattery(announce: Bool) {
        var state = BatteryState()
        state.lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] {
            for ps in list {
                guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                      (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
                state.hasBattery = true
                let cur = d[kIOPSCurrentCapacityKey] as? Double ?? 0
                let max = d[kIOPSMaxCapacityKey] as? Double ?? 100
                state.level = max > 0 ? cur / max : 0
                state.isCharging = d[kIOPSIsChargingKey] as? Bool ?? false
                state.isPluggedIn = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
                let key = state.isCharging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey
                if let m = d[key] as? Int, m > 0 { state.minutesRemaining = m }
            }
        }
        let old = battery
        if state != old { battery = state }
        guard announce, settings.batteryAlerts, state.hasBattery else { return }
        if state.isPluggedIn, !old.isPluggedIn {
            activities.post(TemporaryActivity(symbol: "bolt.fill", tint: NotchColors.green,
                title: "Carregando", subtitle: "Bateria em \(Int(state.level * 100))%", duration: 3))
        } else if !state.isPluggedIn, old.isPluggedIn {
            activities.post(TemporaryActivity(symbol: "battery.75percent", tint: .white,
                title: "Na bateria", subtitle: "\(Int(state.level * 100))% restantes", duration: 3))
        } else if !state.isPluggedIn, state.level <= 0.2, old.level > 0.2 {
            activities.post(TemporaryActivity(symbol: "battery.25percent", tint: NotchColors.red,
                title: "Bateria fraca", subtitle: "\(Int(state.level * 100))% restantes", duration: 5))
        }
    }

    var batterySymbol: String {
        if battery.isCharging || battery.isPluggedIn { return "battery.100percent.bolt" }
        switch battery.level {
        case ..<0.13: return "battery.0percent"
        case ..<0.38: return "battery.25percent"
        case ..<0.63: return "battery.50percent"
        case ..<0.88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    var batteryTint: Color {
        if battery.isCharging { return NotchColors.green }
        if battery.level <= 0.2 { return NotchColors.red }
        return battery.lowPowerMode ? NotchColors.yellow : .white
    }

    var batteryTimeText: String? {
        guard let m = battery.minutesRemaining else { return nil }
        let text = m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min"
        return battery.isCharging ? "\(text) até carregar" : "\(text) restantes"
    }

    // MARK: - Métricas (sob demanda)

    /// Cada widget visível chama beginViewing ao aparecer e endViewing ao sumir.
    /// Sem nenhum visível, o aplicativo não consulta nada.
    func beginViewing() {
        viewers += 1
        guard timer == nil else { return }
        sample()
        var interval = max(1, settings.refreshInterval)
        if settings.ecoMode || (settings.lowPowerOnBattery && !battery.isPluggedIn && battery.hasBattery) { interval = max(interval, 4) }
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.sample() }
        t.tolerance = interval * 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func endViewing() {
        viewers = max(0, viewers - 1)
        if viewers == 0 {
            timer?.invalidate()
            timer = nil
            lastNet = nil
        }
    }

    private func sample() {
        var m = metrics
        if let cpu = readCPU() {
            m.cpu = cpu
            m.cpuHistory = Array((m.cpuHistory + [cpu]).suffix(30))
        }
        readMemory(&m)
        if let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]) {
            m.diskFreeGB = Double(values.volumeAvailableCapacityForImportantUsage ?? 0) / 1e9
            m.diskTotalGB = Double(values.volumeTotalCapacity ?? 0) / 1e9
        }
        readNetwork(&m)
        readAudio(&m)
        if m != metrics { metrics = m }
    }

    private func readCPU() -> Double? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let now = (user: info.cpu_ticks.0, system: info.cpu_ticks.1, idle: info.cpu_ticks.2, nice: info.cpu_ticks.3)
        defer { lastCPU = now }
        guard let last = lastCPU else { return nil }
        let user = Double(now.user &- last.user), sys = Double(now.system &- last.system)
        let idle = Double(now.idle &- last.idle), nice = Double(now.nice &- last.nice)
        let total = user + sys + idle + nice
        return total > 0 ? (user + sys + nice) / total : 0
    }

    private func readMemory(_ m: inout SystemMetrics) {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }
        let page = Double(vm_kernel_page_size)
        let used = (Double(stats.active_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)) * page
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        m.memoryUsedGB = used / 1e9
        m.memoryTotalGB = total / 1e9
        m.memory = total > 0 ? min(1, used / total) : 0
    }

    private func readNetwork(_ m: inout SystemMetrics) {
        var down: UInt64 = 0, up: UInt64 = 0
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0 else { return }
        defer { freeifaddrs(ifaddr) }
        var ptr = ifaddr
        while let p = ptr {
            let a = p.pointee
            if a.ifa_addr?.pointee.sa_family == UInt8(AF_LINK), let data = a.ifa_data {
                let name = String(cString: a.ifa_name)
                if name.hasPrefix("en") || name.hasPrefix("pdp_ip") || name.hasPrefix("bridge") {
                    let d = data.assumingMemoryBound(to: if_data.self).pointee
                    down += UInt64(d.ifi_ibytes)
                    up += UInt64(d.ifi_obytes)
                }
            }
            ptr = a.ifa_next
        }
        let now = Date()
        if let last = lastNet {
            let dt = now.timeIntervalSince(last.date)
            if dt > 0, down >= last.down, up >= last.up {
                m.netDown = Double(down - last.down) / dt
                m.netUp = Double(up - last.up) / dt
            }
        }
        lastNet = (down, up, now)
    }

    private func readAudio(_ m: inout SystemMetrics) {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID) == noErr else { return }
        var name: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        addr.mSelector = kAudioObjectPropertyName
        if AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &name) == noErr, let name {
            m.audioDevice = name.takeRetainedValue() as String
        }
        var volume = Float32(0)
        size = UInt32(MemoryLayout<Float32>.size)
        addr = AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                                          mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
        if AudioObjectHasProperty(deviceID, &addr), AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &volume) == noErr {
            m.volume = Double(volume)
        } else {
            m.volume = nil
        }
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        if bytesPerSecond >= 1e6 { return String(format: "%.1f MB/s", bytesPerSecond / 1e6) }
        if bytesPerSecond >= 1e3 { return String(format: "%.0f KB/s", bytesPerSecond / 1e3) }
        return "0 KB/s"
    }
}
