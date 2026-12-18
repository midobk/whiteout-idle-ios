import RealityKit
import UIKit
import simd

@MainActor
final class CampCommerce {
    var piles: [Economy.Till: Entity] = [:]
    var pads: [Economy.Till: Entity] = [:]
    var balances: [Economy.Till: Int] = [:]
    var collector: RKActor?
    var porter: RKActor?
    var nextTill = Economy.Till.lumber
    var cargo = 0
    var nextShift: Float = 0
    var arrival: Float?
    var installment: Float = 0
    var frame: Entity?
    var phase = -1

    /// Where each till's cash pad sits. The lumber pad stands on open snow to
    /// the right of the market, clear of the stall's own deck and of the
    /// lumberjacks' selling spots, so it reads as its own platform.
    static func point(_ till: Economy.Till) -> V2 {
        till == .lumber ? RKGame.Site.lumberTill : RKGame.Site.counterSide
    }

    /// Pads sit square to what they serve: the lumber pad turns with the
    /// market stall, the meal pad with the counter.
    static func yaw(_ till: Economy.Till) -> Float {
        till == .lumber ? RKGame.Site.stallYaw : 0
    }

    /// Width (across the stall) and depth of each pad, and how many bricks
    /// sit side by side in one layer of its pile.
    private static func size(_ till: Economy.Till) -> (width: Float, depth: Float, columns: Int) {
        till == .lumber ? (2.3, 1.3, 3) : (1.62, 1.34, 2)
    }

    /// Top of the pad, where the first layer of bills rests.
    static let padTop: Float = 0.14
    private static let brickHeight: Float = 0.125
    private static let layerPitch: Float = 0.135
    /// Tall enough to read as a fortune, short of hiding the stall.
    private static let maxLayers = 40

    /// The permanent platform: a gold-rimmed green mat with a raised "$",
    /// drawn once the till can receive cash and never removed after that.
    static func pad(_ till: Economy.Till) -> Entity {
        let (w, d, _) = size(till)
        let b = MeshBuilder()
        b.box(w,0.08,d,r:0.05,at:0,0.04,0,color:solid(Pal.gold))
        b.box(w - 0.18,0.05,d - 0.18,r:0.03,at:0,0.085,0,color:solid(Pal.c(0x1E7A4C)))
        // A "$" read from the camera: far (top) bar at -z, near (bottom) at +z.
        let glyph = solid(Pal.c(0xFFD54A))
        let y: Float = 0.12
        b.box(0.44,0.03,0.08,at:0,y,-0.3,color:glyph)      // top bar
        b.box(0.08,0.03,0.34,at:-0.18,y,-0.15,color:glyph) // upper left
        b.box(0.44,0.03,0.08,at:0,y,0,color:glyph)         // middle bar
        b.box(0.08,0.03,0.34,at:0.18,y,0.15,color:glyph)   // lower right
        b.box(0.44,0.03,0.08,at:0,y,0.3,color:glyph)       // bottom bar
        b.box(0.06,0.03,0.86,at:0,y,0,color:glyph)         // stroke
        return b.rkModel() ?? Entity()
    }

    /// A market-stall canopy over the stove, the meal crate and the counter,
    /// with a meal sign on top, so the kitchen reads as one big food stand.
    /// Built around `Site.kitchenCanopy`. It is scenery, not an obstacle:
    /// both posts stand inside the stove's and the counter's own footprints.
    static func kitchenCanopy() -> Entity {
        let b = MeshBuilder()
        let width: Float = 4.3, depth: Float = 1.2
        let backY: Float = 2.6, frontY: Float = 2.3, midZ: Float = -0.15
        let tilt = atan((backY - frontY) / depth)
        func roofY(_ z: Float) -> Float { backY - (backY - frontY) * (z - (midZ - depth / 2)) / depth }
        let stripes = 11
        for i in 0..<stripes {
            let x = (Float(i) + 0.5) / Float(stripes) * width - width / 2
            let tone = i % 2 == 0 ? Pal.chiefRed : Pal.apron
            b.box(width / Float(stripes) + 0.01, 0.06, depth, r: 0.02, at: x, (backY + frontY) / 2, midZ,
                  rx: tilt, color: solid(tone))
            // Scalloped valance along the front edge.
            b.box(width / Float(stripes) - 0.03, 0.2, 0.04, r: 0.02, at: x, frontY - 0.1, midZ + depth / 2 + 0.02,
                  color: solid(tone))
        }
        b.box(width + 0.08, 0.1, 0.12, r: 0.04, at: 0, backY + 0.02, midZ - depth / 2, color: solid(Pal.woodDark))
        for post in [V2(-1.9, -0.4), V2(1.8, 0.1)] {
            let h = roofY(post.y)
            b.cyl(radius: 0.07, height: h, at: post.x, h / 2, post.y, color: solid(Pal.woodDark))
        }
        // Round sign above the ridge, facing the camera.
        let signY = backY + 0.62
        b.box(0.08, 0.5, 0.08, r: 0.02, at: 0, backY + 0.2, midZ - depth / 2, color: solid(Pal.woodDark))
        b.cyl(radius: 0.58, height: 0.07, at: 0, signY, midZ - depth / 2 - 0.02, rx: .pi / 2, segments: 24,
              color: solid(Pal.chiefRed))
        b.cyl(radius: 0.49, height: 0.08, at: 0, signY, midZ - depth / 2 + 0.01, rx: .pi / 2, segments: 24,
              color: solid(Pal.apron))
        // A roast drumstick on the sign: brown meat, cream bone, two knobs.
        let face = midZ - depth / 2 + 0.1
        let meat = solid(Pal.c(0x9A4A22)), bone = solid(Pal.c(0xF6EBD2))
        b.sphere(radius: 0.2, at: -0.1, signY + 0.07, face, sx: 1.25, sy: 1, sz: 0.5, color: meat)
        b.cyl(radius: 0.05, height: 0.32, at: 0.15, signY - 0.12, face, rz: 0.85, color: bone)
        b.sphere(radius: 0.07, at: 0.26, signY - 0.27, face, color: bone)
        b.sphere(radius: 0.07, at: 0.33, signY - 0.2, face, color: bone)
        return b.rkModel() ?? Entity()
    }

    /// One brick per $4 waiting. Each layer fills the pad edge to edge, two
    /// rows deep, then the pile keeps growing straight up.
    private static func bricks(_ value: Int, _ till: Economy.Till) -> Int {
        let perLayer = size(till).columns * 2
        return value > 0 ? min(maxLayers * perLayer, 1 + value / 4) : 0
    }

    /// Height of the pile's top above the ground, where landing bills aim.
    static func pileTop(_ value: Int, till: Economy.Till) -> Float {
        let perLayer = size(till).columns * 2
        let layers = (bricks(value, till) + perLayer - 1) / perLayer
        return padTop + Float(layers) * layerPitch + 0.05
    }

    static func bills(_ value: Int, till: Economy.Till) -> Entity {
        let (w, d, columns) = size(till)
        let pitchX = (w - 0.24) / Float(columns), pitchZ = (d - 0.24) / 2
        let b = MeshBuilder()
        for i in 0..<bricks(value, till) {
            let slot = i % (columns * 2), layer = i / (columns * 2)
            let x = (Float(slot % columns) - Float(columns - 1) / 2) * pitchX
            let z = (slot < columns ? -0.5 : 0.5) * pitchZ
            let y = padTop + brickHeight / 2 + Float(layer) * layerPitch
            let yaw = sin(Float(i) * 1.7) * 0.05
            b.box(pitchX - 0.07,brickHeight,pitchZ - 0.07,r:0.024,at:x,y,z,ry:yaw,
                  color:solid(Pal.c(i % 3 == 0 ? 0x21C778 : 0x75E49E)))
            b.box(0.15,brickHeight + 0.01,pitchZ - 0.058,r:0.016,at:x,y,z,ry:yaw,color:solid(Pal.c(0xFFF1A3)))
        }
        return b.rkModel() ?? Entity()
    }

    static func fireRing(_ phase: Int) -> Entity? {
        let m = MeshBuilder()
        for i in 0..<(phase * 4) {
            let a = Float(i) * .pi / 6
            m.box(0.31, 0.22, 0.25, r: 0.055, at: 0.60 * sin(a), 0.10, 0.60 * cos(a),
                  ry: a, color: solid(i.isMultiple(of: 3) ? Pal.stoneDark : Pal.stone))
        }
        if phase == 3 {
            for side: Float in [-1, 1] {
                m.cyl(radius: 0.085, height: 0.8, at: side * 0.14, 0.12, 0,
                      rx: .pi / 2, segments: 8, color: solid(Pal.wood))
            }
        }
        return m.rkModel()
    }

    static func scaffold(_ phase: Int) -> Entity? {
        let m = MeshBuilder()
        let wood = solid(Pal.woodDark)
        for side: Float in [-1,1] {
            m.box(2.65,0.22,0.22,at:0,0.14,side*0.92,color:wood)
            m.box(0.22,0.22,1.8,at:side*1.15,0.14,0,color:wood)
            if phase >= 2 {
                for z: Float in [-0.92,0.92] {
                    m.box(0.19,1.65,0.19,at:side*1.15,0.83,z,color:wood)
                }
                for row in 0..<4 {
                    let y = 0.39 + Float(row)*0.29
                    m.box(0.15,0.27,1.8,at:side*1.15,y,0,color:solid(Pal.c(0xD68F4B)))
                    m.box(0.65,0.27,0.15,at:side*0.72,y,0.92,color:solid(Pal.c(0xC17940)))
                }
            }
            if phase >= 3 {
                for row in 0..<5 {
                    m.box(1.74,0.13,0.49,at:side*0.72,1.98,Float(row-2)*0.5,rz:-side*0.49,color:solid(Pal.roof))
                }
                m.box(1.8,0.09,2.53,at:side*0.72,2.07,0,rz:-side*0.49,color:solid(Pal.c(0xDDEFFF)))
            }
        }
        return m.rkModel()
    }
}

extension RKGame {
    func startCommerce() {
        let land = WorkshopModel.Landscape(run: eco.retirements)
        hud.village.workshop.landscape = land
        decorateRegion(land)
        refreshTills()
        refreshScaffold()
    }

    /// A till's platform stays on the ground from the moment something can pay
    /// into it: the lumber till with the first lumberjack, the meal till with
    /// the cookhouse. Only the bills on top come and go.
    private func tillOpen(_ till: Economy.Till) -> Bool {
        if eco.waiting(till) > 0 { return true }
        return till == .lumber ? eco.isBuilt("helper1") : eco.isBuilt("serve")
    }

    func refreshTills() {
        for till in Economy.Till.allCases {
            let open = tillOpen(till)
            let p = CampCommerce.point(till)
            let yaw = CampCommerce.yaw(till)
            if open, commerce.pads[till] == nil {
                let pad = CampCommerce.pad(till)
                camp.place(pad, p.x, p.y, yaw: yaw)
                commerce.pads[till] = pad
            }
            let amount = open ? eco.waiting(till) : -1
            guard commerce.balances[till] != amount else { continue }
            commerce.balances[till] = amount
            commerce.piles.removeValue(forKey: till)?.removeFromParent()
            guard open, amount > 0 else { continue }
            let pile = CampCommerce.bills(amount, till: till)
            camp.place(pile, p.x, p.y, yaw: yaw)
            commerce.piles[till] = pile
        }
    }

    /// Bills arc from a worker's hands onto the top of the till's pile, so
    /// every payout visibly lands on its platform.
    func flyCash(from p: V2, to till: Economy.Till) {
        guard !onTrail else { return }
        let q = CampCommerce.point(till)
        let top = CampCommerce.pileTop(eco.waiting(till), till: till)
        harvestFX.cash(from: V3(p.x, camp.height(p.x, p.y) + 1.2, p.y),
                       to: V3(q.x, camp.height(q.x, q.y) + top, q.y), camp: camp)
    }

    private func bank(_ till: Economy.Till) {
        let amount = eco.collect(till)
        guard amount > 0 else { return }
        refreshTills()
        if !onTrail { harvestFX.sale() }
        refreshHud()
    }

    func updateCommerce() {
        if !onTrail {
            for till in Economy.Till.allCases where eco.waiting(till) > 0 {
                if simd_distance(chief.pos,CampCommerce.point(till)) < 1.24 { bank(till) }
            }
        }
        if clock >= commerce.nextShift {
            commerce.nextShift = clock + 0.5
            dispatchStaff()
        }
    }

    private func dispatchStaff() {
        let shop = hud.village.workshop
        if shop.level(.collector) > 0 {
            if commerce.collector == nil {
                commerce.collector = makeActor("chr_villager_a",at:Site.selaStand,speed:4.2)
            }
            if let a = commerce.collector, !a.moving {
                let other: Economy.Till = commerce.nextTill == .meals ? .lumber : .meals
                let till = eco.waiting(commerce.nextTill) > 0 ? commerce.nextTill : other
                let point = CampCommerce.point(till)
                if eco.waiting(till) > 0 {
                    commerce.nextTill = till == .meals ? .lumber : .meals
                    a.walk(to:point) { [weak self, weak a] in
                        guard let self, let a, simd_distance(a.pos,point) < 1.24 else { return }
                        a.play("cheer")
                        self.bank(till)
                    }
                }
            }
        }
        guard shop.level(.porter) > 0, eco.isBuilt("helper1") else { return }
        if commerce.porter == nil {
            commerce.porter = makeActor("chr_runner",at:Site.jackStands[0],speed:4.7)
        }
        guard let a = commerce.porter, !a.moving else { return }
        if commerce.cargo > 0 {
            let destination = YardSite.make(.boards).stand
            a.walk(to:destination) { [weak self, weak a] in
                guard let self, let a, simd_distance(a.pos,destination) < 1.45 else { return }
                let n = shop.deliverOffcuts(self.commerce.cargo)
                self.commerce.cargo = 0
                a.cargo.set()
                if n > 0 { self.popup("+\(n) wood",at:destination,lift:2) }
            }
        } else if shop.offcuts > 0 && shop.stock(.wood) < shop.capacity {
            let source = Site.jackStands[0]
            a.walk(to:source) { [weak self, weak a] in
                guard let self, let a, simd_distance(a.pos,source) < 1.45 else { return }
                self.commerce.cargo = min(shop.offcuts,6)
                a.cargo.set(wood:self.commerce.cargo)
            }
        }
    }

    func refreshScaffold() {
        let step = eco.currentStep
        let ratio = Double(eco.paidIntoCurrentPad) / Double(max(1, step?.price ?? 0))
        let phase = ratio >= 0.72 ? 3 : ratio >= 0.35 ? 2 : ratio > 0 ? 1 : 0
        guard phase != commerce.phase else { return }
        commerce.phase = phase
        commerce.frame?.removeFromParent()
        commerce.frame = nil
        guard phase > 0, let step else { return }

        // A payment location is never a building footprint. Only place walls
        // on a vacant plot, using the same anchors and yaw as syncWorld().
        let plot: (front: V2, yaw: Float)
        switch step.key {
        case "fire":
            commerce.frame = camp.place(CampCommerce.fireRing(phase), Site.fire.x, Site.fire.y)
            return
        case "serve": plot = (Site.cookhouse, 0)
        case "helper1": plot = (Site.mill, Site.millYaw)
        case "hall": plot = (Site.townHall, Site.townHallYaw)
        case "expand": plot = (Site.tentB, -1.15)
        default:
            // The lumber depot improves the existing mill. Other upgrades,
            // hires and unlocks also keep their progress on the timber deck.
            if step.frontierProject == .lumberDepot, clock > 0 {
                harvestFX.assemble(at: Site.mill, camp: camp)
            }
            return
        }
        let site = Site.body(plot.front, plot.yaw, 2.5)
        commerce.frame = camp.place(CampCommerce.scaffold(phase), site.x, site.y, yaw: plot.yaw)
        if clock > 0 { harvestFX.assemble(at: site, camp: camp) }
    }

    private func decorateRegion(_ land: WorkshopModel.Landscape) {
        guard land != .frostwood else { return }
        let tint: UInt32 = land == .amber ? 0xFFE3B6 : land == .glacier ? 0xA6EAFF : 0xE6C4ED
        camp.terrain.tintSnow(UIColor(hex: tint))
        // Use the existing forest footprints, keeping every trail and crossing open.
        let trees = camp.solids.map(\.entity).filter { $0.name == "region-pine" }
        for (i, tree) in trees.enumerated() {
            let b = MeshBuilder()
            switch land {
            case .amber:
                b.cyl(radius:0.17,height:2.7,at:0,1.35,0,color:solid(Pal.woodDark))
                for j in 0..<3 {
                    b.cone(top:0.05,bottom:1.46-Float(j)*0.29,height:2.35,at:0,2.4+Float(j)*0.98,0,
                           segments:9,color:solid(Pal.c(j == 2 ? 0xFFCF57 : i % 3 == 0 ? 0xBE4D28 : 0xEC842D)))
                }
            case .glacier:
                for j in -1...1 {
                    let h: Float = j == 0 ? 4.3 : 2.3
                    b.cone(top:0.15,bottom:0.76,height:h,at:Float(j)*0.83,h/2,0,rz:-Float(j)*0.27,
                           segments:5,color:solid(Pal.c(j == 0 ? 0x58CBE4 : 0xA9F8FF)))
                }
            case .lantern:
                b.cone(top:0.56,bottom:1.06,height:1.5,at:0,0.75,0,segments:6,color:solid(Pal.c(0x493949)))
                b.cyl(radius:0.12,height:2,at:0,2,0,color:solid(Pal.woodDark))
                b.box(0.65,0.9,0.65,at:0,3,0,color:solid(Pal.c(0xFF8121)))
                b.cone(top:0.09,bottom:0.7,height:0.5,at:0,3.66,0,segments:4,color:solid(Pal.roof))
            case .frostwood: break
            }
            guard let detail = b.rkModel() else { continue }
            tree.children.removeAll()
            if let model = tree as? ModelEntity { model.model = nil }
            tree.addChild(detail)
        }
    }
}

#if DEBUG && targetEnvironment(simulator)
extension RKGame {
    /// Run on the isolated simulator save with -testCamp -newCamp -stage 4 -commerceProbe.
    func runCommerceProbe() {
        let file = URL.documentsDirectory.appending(path: "commerce-check.txt")
        let shop = hud.village.workshop
        eco.grantCash(220)
        eco.depositLumber(9)
        eco.recordCampMealServed(cash: 5, inventory: inventorySnapshot, leaveAtCounter: true)
        refreshTills()
        let now = Date()
        shop.gather(wood: 18, ore: 5)
        for i in 0...2 {
            shop.craft(.boards, now: now.addingTimeInterval(Double(i)*6))
            shop.craft(.fuel, now: now.addingTimeInterval(Double(i)*6))
        }
        shop.craft(.iron)
        shop.upgrade(.collector)
        shop.upgrade(.porter)
        shop.leaveOffcuts(6)
        if let deck = camp.deck { orderGo(deck.center) }
        var report = ""
        every(1) { [weak self] in
            guard let self else { return }
            report += "step=\(self.eco.step) paid=\(self.eco.paidIntoCurrentPad) cash=\(self.eco.money) meals=\(self.eco.waiting(.meals)) lumber=\(self.eco.waiting(.lumber)) wood=\(shop.stock(.wood)) cargo=\(self.commerce.cargo) porter=\(String(describing:self.commerce.porter?.pos))\n"
            try? report.write(to:file,atomically:true,encoding:.utf8)
        } until: { [weak self] in (self?.clock ?? 60) > 55 }
    }
}
#endif
