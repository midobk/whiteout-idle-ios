import RealityKit
import UIKit
import simd

enum YardSite: Hashable {
    case make(WorkshopModel.Good), merchant, garage
    static let layout: [Self] = [
        .make(.wood), .make(.boards), .merchant, .garage, .make(.fuel),
        .make(.berries), .make(.milk), .make(.bread), .make(.food), .make(.fish),
        .make(.ore), .make(.iron), .make(.tools), .make(.furniture), .make(.smoked)
    ]
    var index: Int { Self.layout.firstIndex(of: self)! }
    var point: V2 { WorldLayout.points[index] }
    var stand: V2 { WorldLayout.stands[index] }
    var good: WorkshopModel.Good? { if case .make(let g) = self { return g }; return nil }
    var buildID: String { good?.id ?? (self == .garage ? "garage" : "merchant") }
    var title: String { good?.station.title ?? (self == .garage ? "Garage" : "Merchant") }
    var icon: String { good?.station.icon ?? (self == .garage ? "snowflake" : "shippingbox.fill") }
    var tint: V4 {
        switch self {
        case .merchant: return Pal.roof
        case .garage: return Pal.fire
        case .make(.milk),.make(.berries),.make(.food),.make(.wood),.make(.boards): return Pal.pine
        case .make(.bread),.make(.smoked),.make(.iron),.make(.fuel): return Pal.roof
        default: return Pal.iceDeep
        }
    }
}

@MainActor
final class Yard {
    let root = Entity()
    var riding = false
    private var motor = false
    private var vehicle = Entity()
    private var blade: Entity?
    private var foundations: [YardSite: (Entity, Entity)] = [:]
    private var bins: [YardSite:[Entity]] = [:]
    private var workers: [YardSite:RKActor] = [:]
    private var solids: [CampSolid] = []
    private var nextSync: Float = 0
    private var lastStock: [YardSite:Int] = [:]
    var speed: Float { riding ? (motor ? 2.45 : 1.65) : 1 }
    var obstacles: [CampNavigation.Obstacle] {
        WorldLayout.obstacles
    }
    func build(_ g: RKGame) {
        g.camp.root.addChild(root)
        solids = ValleyScenery.build(in: root)
        for site in YardSite.layout {
            let p = site.point
            let model = YardArt.station(site)
            model.position = V3(p.x,0,p.y)
            root.addChild(model)
            if g.hud.village.workshop.built(site.buildID) {
                solids.append(CampSolid(model))
            } else {
                model.isEnabled = false
                let base = Entity()
                base.position = model.position
                let footing = MeshBuilder()
                footing.box(5.4,0.14,4.8,r:0.06,at:0,0.07,0,color:solid(Pal.woodDark))
                for x: Float in [-2.5,2.5] {
                    for z: Float in [-2.2,2.2] {
                        footing.box(0.21,0.86,0.21,r:0.03,at:x,0.43,z,color:solid(Pal.gold))
                    }
                }
                if let frame = footing.rkModel() { base.addChild(frame) }
                root.addChild(base)
                foundations[site] = (model, base)
            }
            if let part = model.findEntity(named: "blade") { blade = part }
            let platform = MeshBuilder()
            platform.cyl(radius: 0.83,height: 0.04,at: 0,0.065,WorldLayout.apron,segments: 24,color: solid(site.tint))
            platform.cyl(radius: 0.72,height: 0.05,at: 0,0.074,WorldLayout.apron,segments: 24,color: solid(Pal.woodDark))
            for i: Float in [-1,1] {
                platform.box(0.34,0.025,0.09,r: 0.01,at: i*0.13,0.114,WorldLayout.apron,ry: -i*0.6,color: solid(Pal.gold))
            }
            if let pad = platform.rkModel() {
                // Keep the same step under the Chief when the workshop goes up.
                pad.position = model.position
                root.addChild(pad)
            }
            if site.good != nil {
                bins[site] = (0..<4).compactMap { i -> Entity? in
                    guard let box = RKKit.crate(0.42) else { return nil }
                    box.position = V3(2.35,0.21 + 0.42*Float(i),1.95)
                    model.addChild(box)
                    return box
                }
            }
        }
        for z: Float in [-13,-8,5.4,11,14,18] {
            if let lamp = RKKit.lanternPost()?.model { g.camp.place(lamp,13.62,z) }
        }
        setVehicle(g, mounted: false)
    }

    private func setVehicle(_ g: RKGame, mounted: Bool) {
        riding = mounted
        motor = g.hud.village.workshop.hasSnowmobile
        vehicle.removeFromParent()
        guard g.hud.village.workshop.built("garage") else { return }
        vehicle = YardArt.ride(motor: motor)
        g.chief.riding = mounted
        if mounted {
            g.chief.rig.root.addChild(vehicle)
            g.chief.play("idle")
        } else {
            let point = YardSite.garage.point
            vehicle.position = V3(point.x,0.04,point.y+1.5)
            vehicle.orientation = simd_quatf(angle: 1.57, axis: V3(0,1,0))
            root.addChild(vehicle)
        }
        g.hud.yardRiding = mounted
    }

    func toggleRide(_ g: RKGame) {
        guard riding || simd_distance(g.chief.pos,YardSite.garage.stand) < 1.45 else { return }
        g.hud.village.workshop.build("garage")
        _ = g.begin()
        g.stationVisit.usedOnce = .garage
        setVehicle(g,mounted: !riding)
        g.popup(riding ? (motor ? "Snowmobile" : "Kick sled") : "Parked at garage", at: g.chief.pos,lift: 2.4)
    }

    func tick(_ g: RKGame, dt: Float) {
        let p = g.chief.pos
        let inYard = p.x > 13.6
        if riding && !inYard { setVehicle(g,mounted: false) }
        if g.hud.inYard != inYard { g.hud.inYard = inYard }
        root.isEnabled = p.x > -2
        guard root.isEnabled else { return }
        let model = g.hud.village.workshop
        if g.clock >= nextSync {
            nextSync = g.clock + 0.25
            model.advance()
            for (site, pair) in foundations {
                guard model.built(site.buildID) else { continue }
                pair.1.removeFromParent()
                pair.0.isEnabled = true
                solids.append(CampSolid(pair.0))
                foundations[site] = nil
                if site == .garage { setVehicle(g, mounted: riding) }
                if simd_distance(p, site.point) < 12 {
                    g.harvestFX.assemble(at: site.point, camp: g.camp)
                    g.popup(site.title + " built", at: site.point, lift: 3.5)
                }
            }
            if motor != model.hasSnowmobile { setVehicle(g,mounted: riding) }
            for site in YardSite.layout {
                guard let good = site.good else { continue }
                let linked = model.linked(good)
                if linked && workers[site] == nil {
                    let spot = site.stand + V2(-1.5,-0.2)
                    if let actor = RKActor("chr_villager_b",at: spot,facing: site.point,height: { _,_ in 0 },navigation: g.navigation) {
                        actor.rig.root.scale = V3(repeating: 0.88)
                        root.addChild(actor.rig.root)
                        actor.play("idle")
                        workers[site] = actor
                    }
                } else if !linked { workers.removeValue(forKey: site)?.rig.root.removeFromParent() }
                let count = model.stock(good)
                if let previous = lastStock[site], count > previous, linked { workers[site]?.play("cheer") }
                lastStock[site] = count
                for (i, box) in (bins[site] ?? []).enumerated() { box.isEnabled = count > i*3 }
            }
        }
        guard p.x > 6 else { return }
        for actor in workers.values { actor.update(dt) }
        if model.linked(.boards) || model.remaining(.boards,now: Date()) > 0 {
            blade?.orientation = simd_quatf(angle: g.clock*7,axis: V3(0,0,1))
        }
        for solid in solids {
            let offset = solid.entity.position - g.chief.rig.root.position
            let nearby = simd_length_squared(offset) < 32*32
            if solid.entity.isEnabled != nearby { solid.entity.isEnabled = nearby }
            guard nearby else { continue }
            solid.revealChief(at: g.chief.rig.root.position + V3(0,1,0),camera: g.stage.camera.position,dt: dt)
        }
    }
}

extension RKGame {
    func routeYard(_ site: YardSite) {
        guard !onTrail, hud.clash == nil else { return }
        hud.sheet = nil
        hud.dialogue = nil
        let token = begin()
        hud.yardTarget = site
        markDestination(site.stand)
        if !chief.walk(to: site.stand, then: { [weak self] in
            guard let self, self.chief.token == token else { return }
            self.clearDestination()
            self.chief.face(site.point)
            self.hud.yardTarget = nil
            self.useSite(site)
        }) {
            clearDestination()
            hud.yardTarget = nil
            say("Oren","The lane is blocked. Try the next entrance.")
        }
    }

    func useSite(_ site: YardSite) {
        guard simd_distance(chief.pos,site.stand) < 1.45 else { return }
        let model = hud.village.workshop
        model.build(site.buildID)
        hud.nearSite = site
        switch site {
        case .make(let good):
            model.advance()
            guard model.canMake(good), model.remaining(good,now: Date()) == 0 else { return }
            model.craft(good)
            if good == .fish { hud.village.board.record(.fish,good.station.yield) }
            if !yard.riding { chief.play("swing") }
            harvestFX.assemble(at: site.point,camp: camp)
            popup("+\(good.station.yield) \(good.name)",at: site.stand,lift: 3.05)
        case .merchant:
            let order = hud.yardOrder
            let trades = model.trades
            model.sell(order)
            if model.trades != trades {
                stationVisit.usedOnce = .merchant
                harvestFX.sale()
            }
        case .garage: yard.toggleRide(self)
        }
    }

    func refreshYard() {
        let here = chief.pos
        hud.mapPosition = here
        if let goal = hud.yardTarget {
            let d = Int(ceil(simd_distance(goal.stand,here)))
            if hud.trailDistance != d { hud.trailDistance = d }
        }
        let area = here.y < -9 ? (here.x < 43 ? "Pine Hollow" : "Copper Ridge")
            : here.y > 16 ? (here.x > 54 ? "Mirror Lake" : "Berry Meadows") : "Market Valley"
        if area != hud.valleyArea { hud.valleyArea = area }
        let nearest = YardSite.layout.first { simd_distance(here,$0.stand) < 1.4 }
        if hud.nearSite != nearest { hud.nearSite = nearest }
        if here.x < 8 || onTrail {
            if !hud.siteTags.isEmpty { hud.siteTags = [] }
            return
        }
        var tags: [YardTag] = []
        for site in YardSite.layout.sorted(by: { simd_distance($0.point,here) < simd_distance($1.point,here) }) {
            let p = site.point
            guard simd_distance(p,here) < 14,
                  let q = project(V3(p.x,4.75,p.y),size: viewSize),
                  q.x > 52, q.x < viewSize.width-52, q.y > 120, q.y < viewSize.height-180,
                  !tags.contains(where: { abs($0.point.x-q.x)<109 && abs($0.point.y-q.y)<36 }) else { continue }
            tags.append(YardTag(site: site, point: q))
            if tags.count == 5 { break }
        }
        if hud.siteTags != tags { hud.siteTags = tags }
    }
}
