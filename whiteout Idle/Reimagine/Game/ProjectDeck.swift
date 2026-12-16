import UIKit
import RealityKit
import simd

/// The one construction site accepting cash. All coordinates, including the
/// lettering and the coin slots, live in camp space and never face the camera.
@MainActor
final class ProjectDeck {
    static let halfWidth: Float = 1.44
    static let surface: Float = 0.14
    static let socketX: Float = 1.28
    let root = Entity()
    let center: V2
    let step: BuildStep
    let top: Float
    private let paint = ModelEntity()
    private var lastPaid = -1

    init(step: BuildStep, center: V2, paid: Int, camp: RKCamp) {
        self.center = center
        self.step = step
        let base = camp.height(center.x, center.y)
        top = base + Self.surface
        root.name = "construction." + step.key
        root.position = V3(center.x, base, center.y)
        if let frame = RKKit.timberDeck() { root.addChild(frame) }
        // The face is part of the ground mesh. It participates in depth testing.
        paint.position.y = Self.surface
        paint.components.set(DynamicLightShadowComponent(castsShadow: false))
        root.addChild(paint)
        update(paid: paid)
        camp.root.addChild(root)
    }

    private func edgeDistance(_ p: V2) -> Float {
        max(abs(p.x - center.x), abs(p.y - center.y)) - Self.halfWidth
    }

    /// Leave room for the footprint. A toe over the rim never spends any cash.
    func standing(at p: V2) -> Bool { edgeDistance(p) <= -0.27 }

    func floor(at p: V2, snow: Float) -> Float {
        let d = edgeDistance(p)
        guard d < 0.49 else { return snow }
        return mixf(max(top + 0.025, snow), snow, smoothstep(0.18, 0.49, d))
    }

    func slot(awayFrom p: V2) -> V3 {
        let side: Float = p.x > center.x ? -1 : 1
        return V3(center.x + side * Self.socketX, top + 0.04, center.y + 0.37)
    }

    func update(paid: Int) {
        guard paid != lastPaid else { return }
        lastPaid = paid
        let price = max(0, step.price - paid)
        let image = Self.boards(title: step.frontierProject?.title ?? step.title,
                                symbol: Self.symbol(step.title), amount: price,
                                fraction: CGFloat(paid) / CGFloat(max(1, step.price)))
        guard let texture = RKTex.texture(image) else { return }
        let material = RKMat.matte(texture: texture)
        if paint.model == nil {
            paint.model = ModelComponent(mesh: .generatePlane(width: 2.34, depth: 2.48), materials: [material])
        } else {
            paint.model?.materials = [material]
        }
    }

    static func symbol(_ title: String) -> String {
        switch title {
        case "FIRE PIT": return "flame.fill"
        case "HUNT BEARS": return "pawprint.fill"
        case "SERVE MEALS": return "fork.knife"
        case "EXPAND CAMP": return "tent.fill"
        case "BIGGER PACK": return "backpack.fill"
        case "GRAND CABIN": return "house.fill"
        case _ where title.hasPrefix("HIRE"): return "person.badge.plus"
        case _ where title.hasPrefix("OPEN FRONTIER"): return "mountain.2.fill"
        default: return "hammer.fill"
        }
    }

    /// Painted boards, baked only when the balance changes. The real timber
    /// frame, straps and snow caps stay in place for the whole project.
    private static func boards(title: String, symbol: String, amount: Int, fraction: CGFloat) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: 384, height: 408)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let c = context.cgContext
            let tones: [UInt32] = [0x95532C, 0x804626, 0x65371F, 0x63351F, 0x764023]
            c.setFillColor(UIColor(hex: 0x3C2119).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            for (i, color) in tones.enumerated() {
                let y = CGFloat(i) * 81
                c.setFillColor(UIColor(hex: color).cgColor)
                c.fill(CGRect(x: 0, y: y, width: 384, height: 78))
                c.setFillColor(UIColor(hex: 0xFFBC73, a: 0.4).cgColor)
                c.fill(CGRect(x: 0, y: y, width: 384, height: 4))
                for j in 0..<6 {
                    let v = y + 9 + CGFloat(j * 12)
                    let x = CGFloat((31*i + j*107) % 245)
                    c.move(to: CGPoint(x: x, y: v))
                    c.addQuadCurve(to: CGPoint(x: x+148, y: v), control: CGPoint(x: x+63, y: v+7))
                    c.setStrokeColor(UIColor.black.withAlphaComponent(0.13).cgColor)
                    c.setLineWidth(2)
                    c.strokePath()
                }
            }
            let cream = UIColor(hex: 0xFFF4CB)
            let gold = UIColor(hex: 0xFFD163)
            c.setShadow(offset: CGSize(width: 0, height: 4), blur: 2, color: UIColor(hex: 0x2E170C).cgColor)
            let config = UIImage.SymbolConfiguration(pointSize: 125, weight: .heavy)
            if let icon = UIImage(systemName: symbol, withConfiguration: config)?.withTintColor(gold, renderingMode: .alwaysOriginal) {
                let scale = min(151 / icon.size.width, 141 / icon.size.height)
                let w = icon.size.width * scale, h = icon.size.height * scale
                icon.draw(in: CGRect(x: 192-w/2, y: 80-h/2, width: w, height: h))
            }
            func stamp(_ line: String, centerY: CGFloat, points: CGFloat, color: UIColor) {
                let font = UIFont.systemFont(ofSize: points, weight: .black)
                let label = NSAttributedString(string: line, attributes: [.font: font, .foregroundColor: color])
                let s = label.size()
                let scale = min(1, 360 / max(1, s.width))
                c.saveGState()
                c.translateBy(x: 192, y: centerY)
                c.scaleBy(x: scale, y: min(1, scale * 1.35))
                label.draw(at: CGPoint(x: -s.width/2, y: -s.height/2))
                c.restoreGState()
            }
            stamp(title, centerY: 200, points: 61, color: cream)
            stamp("$" + amount.formatted(.number), centerY: 304, points: 114, color: .white)
            c.setShadow(offset: .zero, blur: 0, color: nil)
            // Brass tally marks light up from left to right as coins go in.
            for i in 0..<8 {
                let rail = CGRect(x: 12 + 46*i, y: 379, width: 38, height: 17)
                c.setFillColor(UIColor(hex: 0x3B1C10).cgColor)
                c.fill(rail)
                c.setFillColor(gold.cgColor)
                c.fill(CGRect(x: rail.minX, y: rail.minY, width: 38 * min(1,max(0,8*fraction-CGFloat(i))), height: 17))
            }
        }.cgImage
    }
}
