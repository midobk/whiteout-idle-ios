//
//  AutoplayController.swift
//  whiteout Idle
//
//  A1: a virtual joystick that plays the core loop. DEBUG builds only.
//  GameScene builds an `AutoplayWorld` snapshot every frame. The controller
//  picks a target and returns a joystick vector. All of the decision logic
//  is pure, so it can be unit tested without a scene.
//

#if DEBUG
import CoreGraphics
import Foundation

nonisolated struct AutoplayWorld {
    enum Mode { case camp, expedition, transitioning }

    var mode: Mode = .camp
    var chief: CGPoint = .zero
    var carried = 0
    var capacity = 8
    var hasPlank = false
    var hasRawFood = false
    var hasCookedFood = false
    var chiefHealthFraction: CGFloat = 1
    var money = 0
    var padPosition: CGPoint?
    var padRemaining = 0
    /// True when paying is gated (trial objectives or region not secured).
    var padBlocked = false
    var trees: [CGPoint] = []
    var bears: [CGPoint] = []
    var pickups: [CGPoint] = []
    var hasCookStation = false
    /// The fire only takes raw meat into a free slot; a full fire (cooked pile
    /// capped before SERVE MEALS) must not pin the chief beside it forever.
    var fireHasFreeSlot = true
    var cookedReady = 0
    var hasServeTable = false
    var tableHasRoom = true
    /// Meals on the counter with customers queued and no hired server: the
    /// chief has to stand at the counter for anyone to pay.
    var counterNeedsChief = false
    var firePos: CGPoint = .zero
    var tablePos: CGPoint = .zero
    var sellPos: CGPoint = .zero
    var campRect: CGRect = .zero
    var gateHalfWidth: CGFloat = 110
    var expeditionTarget: CGPoint?
    /// Set once the run is ready to claim: the return arch's position.
    var expeditionExitGate: CGPoint?
}

nonisolated enum AutoplayGoal: Equatable {
    case idle, buy, serve, cook, tend, collectCooked, sell, pickup, hunt, chop, expedition
}

nonisolated final class AutoplayController {
    /// On a physical device the harness never pours money into pads, so a
    /// VC-4 run cannot spend the owner's save (DECISIONS D-003).
    let allowSpending: Bool
    private(set) var goal: AutoplayGoal = .idle
    /// Seconds (scaled frame time) spent per goal; printed as `ap=` in telemetry.
    private(set) var goalSeconds: [AutoplayGoal: Double] = [:]
    /// Seconds spent sidestepping out of a stall.
    private(set) var sidestepSeconds: Double = 0

    var goalSummary: String {
        let parts = goalSeconds.sorted { $0.value > $1.value }
            .map { "\($0.key):\(Int($0.value.rounded()))" }
        return (parts + ["side:\(Int(sidestepSeconds.rounded()))", "now:\(goal)"]).joined(separator: ",")
    }
    private var stuckClock: TimeInterval = 0
    private var stuckAnchor: CGPoint = .zero
    private var sidestepRemaining: TimeInterval = 0
    private var sidestepVector = CGVector(dx: 1, dy: 0)

    init(allowSpending: Bool) {
        self.allowSpending = allowSpending
    }

    /// Returns the joystick vector for this frame.
    func vector(for world: AutoplayWorld, dt: TimeInterval) -> CGVector {
        guard world.mode != .transitioning else { return .zero }
        let (newGoal, target, arrive) = Self.choose(world, allowSpending: allowSpending)
        goal = newGoal
        goalSeconds[newGoal, default: 0] += dt
        guard let target else { return .zero }

        let campSide: Set<AutoplayGoal> = [.buy, .serve, .cook, .tend, .collectCooked, .sell]
        let waypoint = world.mode == .camp
            ? Self.waypoint(from: world.chief, to: target, world: world, campSide: campSide.contains(newGoal))
            : target
        let dx = waypoint.x - world.chief.x
        let dy = waypoint.y - world.chief.y
        let distance = hypot(dx, dy)
        let isFinal = waypoint == target
        if isFinal, distance <= arrive {
            stuckClock = 0
            return .zero
        }

        // Stuck detection: walking but not getting anywhere → sidestep.
        if sidestepRemaining > 0 {
            sidestepRemaining -= dt
            sidestepSeconds += dt
            return sidestepVector
        }
        stuckClock += dt
        if stuckClock >= 1.2 {
            if world.chief.autoplayDistance(to: stuckAnchor) < 10 {
                let flip: CGFloat = Bool.random() ? 1 : -1
                sidestepVector = CGVector(dx: -dy / distance * flip, dy: dx / distance * flip)
                sidestepRemaining = 0.6
            }
            stuckClock = 0
            stuckAnchor = world.chief
        }
        return CGVector(dx: dx / distance, dy: dy / distance)
    }

    /// Goal selection, in priority order. Returns (goal, target, arrive radius).
    static func choose(_ w: AutoplayWorld, allowSpending: Bool) -> (AutoplayGoal, CGPoint?, CGFloat) {
        if w.mode == .expedition {
            // The return arch only fires on a north→south walk through its
            // opening: line up above it, then walk straight down.
            if let gate = w.expeditionExitGate {
                let lineY = gate.y - 22
                let aboveY = lineY + 90
                if abs(w.chief.x - gate.x) < 24, w.chief.y > lineY + 8 {
                    return (.expedition, CGPoint(x: gate.x, y: lineY - 120), 0)   // walk down through
                }
                if w.chief.y < aboveY - 12 {
                    return (.expedition, CGPoint(x: w.chief.x, y: aboveY), 6)     // clear the posts first
                }
                return (.expedition, CGPoint(x: gate.x, y: aboveY), 12)           // line up above
            }
            return (.expedition, w.expeditionTarget, 24)
        }
        if allowSpending, let pad = w.padPosition, !w.padBlocked, w.padRemaining > 0, w.money >= w.padRemaining {
            return (.buy, pad, 14)
        }
        if w.hasCookedFood, w.hasServeTable, w.tableHasRoom {
            return (.serve, w.tablePos, 70)
        }
        if w.hasRawFood, w.hasCookStation, w.fireHasFreeSlot {
            return (.cook, w.firePos, 80)
        }
        if w.counterNeedsChief {
            return (.tend, w.tablePos, 60)
        }
        let hasRoom = w.carried < w.capacity
        if w.cookedReady > 0, hasRoom, w.hasServeTable, w.tableHasRoom, !w.hasPlank {
            return (.collectCooked, w.firePos, 80)
        }
        if !hasRoom, w.hasPlank {
            return (.sell, w.sellPos, 30)
        }
        if hasRoom, let pickup = nearest(w.pickups, to: w.chief) {
            return (.pickup, pickup, 16)
        }
        // A pack full of raw meat (fire full before SERVE MEALS) still earns
        // bear bounties, which is how a player buys their way out.
        if hasRoom || w.hasRawFood, w.chiefHealthFraction > 0.4, !w.hasPlank,
           let bear = nearest(w.bears, to: w.chief) {
            // The chief only strikes from y ≤ campRect.minY − 30, and bears
            // are clamped to that line; aim just below the bear so stopping
            // short near the fence never parks the chief above it (A4 stall).
            let strikeY = w.campRect.width > 0 ? min(bear.y - 30, w.campRect.minY - 60) : bear.y - 30
            return (.hunt, CGPoint(x: bear.x, y: strikeY), 24)
        }
        if hasRoom, let tree = nearest(w.trees, to: w.chief) {
            return (.chop, tree, 52)
        }
        if w.hasPlank {
            return (.sell, w.sellPos, 30)
        }
        return (.idle, nil, 0)
    }

    /// Routes through the camp gate when the chief and the target are on
    /// different sides of the fence (the only gap is the bottom gate).
    /// `campSide`: stations and pads are used from inside the fence even when
    /// they sit on it (the counter is at y -212, the fence at y -210).
    static func waypoint(from chief: CGPoint, to target: CGPoint, world w: AutoplayWorld,
                         campSide: Bool = false) -> CGPoint {
        let rect = w.campRect
        guard rect.width > 0 else { return target }
        let chiefInside = rect.insetBy(dx: -6, dy: -6).contains(chief)
        let targetInside = campSide ? rect.insetBy(dx: -40, dy: -40).contains(target) : rect.contains(target)
        guard chiefInside != targetInside else { return target }
        // Bears never block the chief (no chief-bear collision) and they
        // track the chief's x along the fence, so a side-switching gate
        // oscillated; always cross at the centre.
        let gateX: CGFloat = 0
        let lane = w.gateHalfWidth * 0.55
        let inside = CGPoint(x: gateX, y: rect.minY + 50)
        let outside = CGPoint(x: gateX, y: rect.minY - 50)
        let inLane = abs(chief.x - gateX) < lane
        if chiefInside {
            return inLane && chief.y < rect.minY + 70 ? outside : inside
        }
        return inLane && chief.y > rect.minY - 70 ? inside : outside
    }

    static func nearest(_ points: [CGPoint], to origin: CGPoint) -> CGPoint? {
        points.min { origin.autoplayDistance(to: $0) < origin.autoplayDistance(to: $1) }
    }
}

private extension CGPoint {
    nonisolated func autoplayDistance(to other: CGPoint) -> CGFloat {
        hypot(other.x - x, other.y - y)
    }
}
#endif
