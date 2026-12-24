// Gera o ícone do Mac Orbe. Uso: swift Scripts/gerar-icone.swift pasta.iconset && iconutil -c icns pasta.iconset
import AppKit
let out = CommandLine.arguments[1]
func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let g = NSGraphicsContext.current!.cgContext, s = CGFloat(px)
    let tile = CGRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
    g.addPath(CGPath(roundedRect: tile, cornerWidth: s * 0.18, cornerHeight: s * 0.18, transform: nil)); g.clip()
    g.setFillColor(CGColor(red: 1, green: 0.77, blue: 0.16, alpha: 1)); g.fill(tile)
    // Orbe: topo reto, base redonda, pés e os dois olhos.
    let w = s * 0.5, h = w * 0.82, x = s * 0.5 - w / 2, y = s * 0.31, r1 = w * 0.15, r2 = w * 0.44
    g.setFillColor(CGColor(gray: 0.03, alpha: 1))
    for k in [-1.0, 1.0] { let c = s * 0.5 + CGFloat(k) * w * 0.17; g.addPath(CGPath(roundedRect: CGRect(x: c - w * 0.1, y: y - w * 0.09, width: w * 0.2, height: w * 0.16), cornerWidth: w * 0.075, cornerHeight: w * 0.075, transform: nil)); g.fillPath() }
    let p = CGMutablePath(); p.move(to: CGPoint(x: x + r1, y: y + h))
    p.addArc(tangent1End: CGPoint(x: x + w, y: y + h), tangent2End: CGPoint(x: x + w, y: y), radius: r1)
    p.addArc(tangent1End: CGPoint(x: x + w, y: y), tangent2End: CGPoint(x: x, y: y), radius: r2)
    p.addArc(tangent1End: CGPoint(x: x, y: y), tangent2End: CGPoint(x: x, y: y + h), radius: r2)
    p.addArc(tangent1End: CGPoint(x: x, y: y + h), tangent2End: CGPoint(x: x + w, y: y + h), radius: r1); p.closeSubpath(); g.addPath(p); g.fillPath()
    for k in [-1.0, 1.0] {
        let e = w * 0.18, c = CGPoint(x: s * 0.5 + CGFloat(k) * e * 1.17, y: y + h * 0.57), q = e * 0.52
        g.setFillColor(CGColor(gray: 1, alpha: 1)); g.fillEllipse(in: CGRect(x: c.x - e, y: c.y - e, width: 2 * e, height: 2 * e))
        g.setFillColor(CGColor(gray: 0, alpha: 1)); g.fillEllipse(in: CGRect(x: c.x - q, y: c.y - q + e * 0.18, width: 2 * q, height: 2 * q))
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (pt, sc) in [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)] {
    try! draw(pt * sc).write(to: URL(fileURLWithPath: "\(out)/icon_\(pt)x\(pt)\(sc == 2 ? "@2x" : "").png"))
}
