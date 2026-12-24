import SwiftUI
import AVFoundation

/// Espelho: a câmera só liga com um clique do usuário e desliga ao fechar o widget.
/// Nada é gravado, guardado nem transmitido.
final class MirrorService: NSObject, ObservableObject {
    @Published private(set) var isActive = false
    @Published private(set) var denied = false
    @Published private(set) var cameras: [AVCaptureDevice] = []
    @Published var selectedID: String? = UserDefaults.standard.string(forKey: "mirrorCamera")
    @Published var mirrored = true
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "notch.mirror")

    func refreshCameras() {
        cameras = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
                                                   mediaType: .video, position: .unspecified).devices
    }

    func start() {
        PermissionManager.requestCamera { [weak self] ok in
            guard let self else { return }
            self.denied = !ok
            guard ok else { return }
            self.refreshCameras()
            let device = self.cameras.first { $0.uniqueID == self.selectedID } ?? AVCaptureDevice.default(for: .video)
            guard let device else { return }
            self.queue.async {
                self.session.beginConfiguration()
                self.session.inputs.forEach(self.session.removeInput)
                self.session.sessionPreset = .medium
                if let input = try? AVCaptureDeviceInput(device: device), self.session.canAddInput(input) {
                    self.session.addInput(input)
                }
                self.session.commitConfiguration()
                self.session.startRunning()
                DispatchQueue.main.async { self.isActive = self.session.isRunning }
            }
        }
    }

    func stop() {
        guard isActive || session.isRunning else { return }
        isActive = false
        queue.async {
            self.session.stopRunning()
            self.session.beginConfiguration()
            self.session.inputs.forEach(self.session.removeInput)
            self.session.commitConfiguration()
        }
    }

    func select(_ device: AVCaptureDevice) {
        selectedID = device.uniqueID
        UserDefaults.standard.set(device.uniqueID, forKey: "mirrorCamera")
        if isActive { start() }
    }
}

private struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    let mirrored: Bool

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer = layer
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        guard let layer = view.layer as? AVCaptureVideoPreviewLayer, let conn = layer.connection else { return }
        if conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring = false
            conn.isVideoMirrored = mirrored
        }
    }
}

struct MirrorWidget: View {
    @Environment(\.panelRevealed) private var revealed
    let size: WidgetSize
    @ObservedObject private var mirror = AppEnvironment.shared.mirror
    @ObservedObject private var manager = AppEnvironment.shared.manager
    @ObservedObject private var layout = AppEnvironment.shared.layout
    let instanceID: UUID

    var body: some View {
        ZStack {
            if mirror.isActive {
                CameraPreview(session: mirror.session, mirrored: mirror.mirrored)
                    .padding(-NotchSpacing.cardPadding)
                    .transition(.opacity)
                VStack {
                    HStack(spacing: 4) {
                        Circle().fill(NotchColors.green).frame(width: 6, height: 6)
                        Text("Câmera ativa").font(NotchFont.micro()).foregroundStyle(.white)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 6).frame(height: 18)
                    .background(Capsule().fill(Color.black.opacity(0.5)))
                    .fixedSize()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Spacer()
                    HStack(spacing: 4) {
                        control("arrow.left.and.right.righttriangle.left.righttriangle.right", "Espelhar") { mirror.mirrored.toggle() }
                        if mirror.cameras.count > 1 {
                            Menu {
                                ForEach(mirror.cameras, id: \.uniqueID) { cam in
                                    Button(cam.localizedName) { mirror.select(cam) }
                                }
                            } label: {
                                Image(systemName: "camera.rotate").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                                    .frame(width: 24, height: 24).background(Circle().fill(Color.black.opacity(0.5)))
                            }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        }
                        control(size == .large ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                                size == .large ? "Reduzir" : "Expandir") {
                            manager.animateLayout { layout.resize(instanceID, to: size == .large ? .small : .large) }
                        }
                        Spacer(minLength: 0)
                        control("xmark", "Desligar câmera") { mirror.stop() }
                    }
                }
            } else if mirror.denied {
                EmptyState(symbol: "video.slash", text: "Câmera bloqueada para o Mac Orbe.",
                           actionTitle: "Abrir Ajustes") { PermissionManager.openSettings(.camera) }
            } else {
                EmptyState(symbol: "web.camera", text: size == .small ? "Espelho" : "Confira sua aparência antes da reunião.",
                           actionTitle: "Ligar câmera") { mirror.start() }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: mirror.isActive)
        .onDisappear { mirror.stop() }
        // O painel continua montado por alguns segundos depois de fechar; a câmera, não.
        .onChange(of: revealed) { _, now in if !now { mirror.stop() } }
    }

    private func control(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 24, height: 24).background(Circle().fill(Color.black.opacity(0.5)))
        }
        .buttonStyle(PressableStyle())
        .help(help)
        .accessibilityLabel(help)
    }
}
