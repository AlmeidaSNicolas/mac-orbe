import Foundation

/// Preferências de movimento resolvidas (do usuário e do macOS).
struct MotionSettings: Equatable {
    var speed: Double = 1
    var bounce: Double = 0.22
    var intensity: Double = 1
    var reduceMotion = false
    var sideAnimations = true
    var widgetTransitions = true

    init() {}

    init(_ s: AppSettings) {
        #if DEBUG
        // Em testes, a câmera lenta permite gravar as animações quadro a quadro.
        speed = max(0.05, min(2.5, s.motionSpeed))
        #else
        speed = max(0.4, min(2.5, s.motionSpeed))
        #endif
        bounce = max(0, min(0.5, s.motionBounce))
        intensity = max(0, min(1.5, s.motionIntensity))
        reduceMotion = s.shouldReduceMotion
        sideAnimations = s.sideAnimations
        widgetTransitions = s.widgetTransitions
        if s.ecoMode { bounce = min(bounce, 0.1) }
    }

    static var current: MotionSettings { MotionSettings(AppEnvironment.shared.settings) }

    func scaled(_ duration: Double) -> Double { duration / speed }
}
