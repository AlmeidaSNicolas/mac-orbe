import SwiftUI

/// Descreve a forma do notch entre o estado fechado e o aberto.
/// Os valores vêm da tela (ScreenManager) e do conteúdo (LayoutStore), nunca de números fixos.
struct NotchGeometry: Equatable {
    var collapsedWidth: CGFloat
    var collapsedHeight: CGFloat
    var expandedWidth: CGFloat
    var expandedHeight: CGFloat
    var topCornerRadius: CGFloat
    var bottomCornerRadius: CGFloat
    var expansionProgress: CGFloat

    var width: CGFloat { collapsedWidth + (expandedWidth - collapsedWidth) * expansionProgress }
    var height: CGFloat { collapsedHeight + (expandedHeight - collapsedHeight) * expansionProgress }
}

/// Forma vetorial do notch: nasce na borda superior da tela, com curvas côncavas
/// na junção com a barra de menus e cantos inferiores arredondados.
/// Largura, altura e raios são animáveis ao mesmo tempo, então a forma parece
/// crescer a partir da câmera em vez de trocar de retângulo.
struct DynamicNotchShape: Shape {
    var bodyWidth: CGFloat
    var bodyHeight: CGFloat
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    init(bodyWidth: CGFloat, bodyHeight: CGFloat, topRadius: CGFloat, bottomRadius: CGFloat) {
        self.bodyWidth = bodyWidth
        self.bodyHeight = bodyHeight
        self.topRadius = topRadius
        self.bottomRadius = bottomRadius
    }

    init(geometry g: NotchGeometry) {
        self.init(bodyWidth: g.width, bodyHeight: g.height,
                  topRadius: g.topCornerRadius, bottomRadius: g.bottomCornerRadius)
    }

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(bodyWidth, bodyHeight), AnimatablePair(topRadius, bottomRadius)) }
        set {
            bodyWidth = newValue.first.first
            bodyHeight = newValue.first.second
            topRadius = newValue.second.first
            bottomRadius = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let w = max(bodyWidth, 2)
        let h = max(bodyHeight, 2)
        let rt = max(0, min(topRadius, h / 2))
        let rb = max(0, min(bottomRadius, h - rt, w / 2))
        let x0 = rect.midX - w / 2
        let x1 = rect.midX + w / 2
        // Sobe um ponto acima da borda para nunca aparecer fresta com o topo da tela.
        let y0 = rect.minY - 1
        let yTop = rect.minY
        let y1 = rect.minY + h
        // Fator de controle um pouco mais "esticado" que o círculo, para continuidade de curvatura.
        let k: CGFloat = 0.38

        var p = Path()
        p.move(to: CGPoint(x: x0 - rt, y: y0))
        p.addLine(to: CGPoint(x: x0 - rt, y: yTop))
        // Canto côncavo superior esquerdo.
        p.addCurve(to: CGPoint(x: x0, y: yTop + rt),
                   control1: CGPoint(x: x0 - rt * k, y: yTop),
                   control2: CGPoint(x: x0, y: yTop + rt * k))
        p.addLine(to: CGPoint(x: x0, y: y1 - rb))
        // Canto convexo inferior esquerdo.
        p.addCurve(to: CGPoint(x: x0 + rb, y: y1),
                   control1: CGPoint(x: x0, y: y1 - rb * k),
                   control2: CGPoint(x: x0 + rb * k, y: y1))
        p.addLine(to: CGPoint(x: x1 - rb, y: y1))
        // Canto convexo inferior direito.
        p.addCurve(to: CGPoint(x: x1, y: y1 - rb),
                   control1: CGPoint(x: x1 - rb * k, y: y1),
                   control2: CGPoint(x: x1, y: y1 - rb * k))
        p.addLine(to: CGPoint(x: x1, y: yTop + rt))
        // Canto côncavo superior direito.
        p.addCurve(to: CGPoint(x: x1 + rt, y: yTop),
                   control1: CGPoint(x: x1, y: yTop + rt * k),
                   control2: CGPoint(x: x1 + rt * k, y: yTop))
        p.addLine(to: CGPoint(x: x1 + rt, y: y0))
        p.closeSubpath()
        return p
    }
}
