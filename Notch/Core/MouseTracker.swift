import AppKit

/// Acompanha o cursor em todo o sistema, só com eventos de mouse (sem teclado).
/// Não precisa de permissão de Acessibilidade.
final class MouseTracker {
    var onMouse: ((CGPoint, NSEvent.EventType) -> Void)?
    var onScroll: ((NSEvent) -> Bool)?
    var onEscape: (() -> Bool)?
    private var monitors: [Any] = []

    func start() {
        guard monitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp, .rightMouseDown]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in
            self?.onMouse?(NSEvent.mouseLocation, e.type)
        }) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in
            self?.onMouse?(NSEvent.mouseLocation, e.type)
            return e
        }) { monitors.append(l) }
        if let s = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] e in
            (self?.onScroll?(e) ?? false) ? nil : e
        }) { monitors.append(s) }
        if let k = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] e in
            if e.keyCode == 53, self?.onEscape?() == true { return nil }
            return e
        }) { monitors.append(k) }
    }

    func stop() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
    }

    deinit { stop() }
}
