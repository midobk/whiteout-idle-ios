import Foundation
import simd

// A visit begins only after the Chief has stopped. Crossing a work area while
// steering, following a route or paying for a building never starts another job.
struct StationVisit {
    enum Spot: Equatable {
        case pine(Int), market, kitchen, counter, workshop(YardSite)
    }

    var spot: Spot?
    var nextAction: Float = 0
    var usedOnce: YardSite?

    mutating func stop() {
        spot = nil
        nextAction = 0
    }
}

extension RKGame {
    private func workSpot(at p: V2) -> StationVisit.Spot? {
        if p.x > 13.6 {
            return YardSite.layout.first { simd_distance($0.stand, p) < 1.4 }.map { .workshop($0) }
        }
        if simd_distance(p, Site.stall) < 1.95 ||
            Site.stallStands.contains(where: { simd_distance(p, $0) < 1.05 }) {
            return .market
        }
        if eco.isBuilt("serve") {
            let stove = min(simd_distance(p, Site.cookStand), simd_distance(p, Site.cookstation))
            let counter = min(simd_distance(p, Site.counter), simd_distance(p, Site.serveStand),
                              simd_distance(p, Site.counterSide))
            if stove < 1.55 && stove < counter { return .kitchen }
            if counter < 1.75 { return .counter }
        }
        if let i = trees.indices.min(by: { simd_distance_squared(p, trees[$0].pos) < simd_distance_squared(p, trees[$1].pos) }),
           simd_distance(p, trees[i].pos) < 1.8 {
            return .pine(i)
        }
        return nil
    }

    func workWhereStanding() {
        let p = chief.pos
        if let last = stationVisit.usedOnce, simd_distance(p, last.stand) > 1.7 { stationVisit.usedOnce = nil }
        guard !driving, !hud.stick.active, !chief.moving, !onTrail, !bot,
              hud.clash == nil, trackingBear == nil, journey?.busy != true,
              !selling, !cooking, !waitingForPines, chopping == nil, chiefMeals == 0,
              camp.deck?.standing(at: p) != true,
              !bears.contains(where: { $0.fighter === chief }), !isBusy(chief) else {
            stationVisit.stop()
            return
        }
        guard let spot = workSpot(at: p) else { stationVisit.stop(); return }
        if stationVisit.spot != spot {
            stationVisit.spot = spot
            stationVisit.nextAction = clock + 0.28
            return
        }
        guard clock >= stationVisit.nextAction else { return }
        stationVisit.nextAction = clock + 0.2

        switch spot {
        case .market:
            guard planks > 0 else { return }
            chief.face(Site.stall)
            sellPlanks()
            refreshHud()
        case .pine(let index):
            let tree = trees[index]
            guard tree.ready, packRoom > 0 else { return }
            orderChop(tree, inPlace: true)
        case .kitchen:
            guard meat + larder > 0, oven < eco.cookedPileCapacity else { return }
            orderCook(inPlace: true)
        case .counter:
            // Draw from the adjacent kitchen, respecting food already reserved
            // by a runner. Customers and payment still use the normal queue.
            let servedByStaff = eco.isBuilt("server")
            let batch = min(oven, counterRoom, packRoom)
            if batch > 0 {
                oven -= batch
                counterMeals += batch
                chief.face(Site.counter)
                chief.play("swing")
            }
            if !servedByStaff, serveHead(byChief: true) {
                chief.face(Site.counter)
                chief.play("swing")
                stationVisit.nextAction = clock + max(0.45, Float(eco.serviceInterval))
            }
        case .workshop(let site):
            guard stationVisit.usedOnce != site else { return }
            let shop = hud.village.workshop
            shop.build(site.buildID)
            if site == .merchant {
                let order = hud.yardOrder
                guard shop.ready(order.quote.cargo), order != .freight || shop.hasSnowmobile else { return }
            }
            if let good = site.good {
                guard shop.canMake(good), shop.remaining(good, now: Date()) == 0 else { return }
            }
            chief.face(site.point)
            useSite(site)
        }
    }
}
