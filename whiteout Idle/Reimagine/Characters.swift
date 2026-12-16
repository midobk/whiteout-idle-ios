//
//  Characters.swift
//  whiteout Idle
//
//  Part-based humanoid rig with procedural poses, plus tools and the cast.
//  Characters face +Z; their right hand is on -X.
//

import SceneKit
import UIKit
import simd

struct Outfit {
    var parka = Pal.chiefRed
    var parkaDark = Pal.chiefRedDark
    var trim = Pal.fur
    var pants = Pal.navy
    var boots = Pal.woodDeep
    var mittens = Pal.fur
    var skin = Pal.skin
    var hair = Pal.woodDeep
    var scarf: V4?
    var hat: V4?
    var beard: V4?
    var apron = false
    var hood = true
    var goggles = false
    var scale: Float = 1
}

struct Pose {
    var bob: Float = 0
    var lean: Float = 0
    var twist: Float = 0
    var armLx: Float = 0
    var armLz: Float = 0.1
    var armRx: Float = 0
    var armRz: Float = 0.1
    var legLx: Float = 0
    var legRx: Float = 0
    var headX: Float = 0
    var headY: Float = 0
    var squash: Float = 1

    static func idle(_ t: Float) -> Pose {
        var p = Pose()
        p.bob = sin(t * 2.2) * 0.008
        p.armLx = sin(t * 2.2) * 0.03
        p.armRx = -p.armLx
        p.headX = sin(t * 1.1) * 0.03
        return p
    }

    static func walk(_ ph: Float) -> Pose {
        var p = Pose()
        let s = sin(ph), c = cos(ph)
        p.legLx = s * 0.65
        p.legRx = -s * 0.65
        p.armLx = -s * 0.55
        p.armRx = s * 0.55
        p.bob = abs(c) * 0.035
        p.lean = 0.09
        p.twist = s * 0.08
        return p
    }

    /// Axe swing. 0...0.45 wind-up, 0.45...0.62 strike, then recover.
    static func chop(_ ph: Float) -> Pose {
        var p = Pose()
        let a: Float
        if ph < 0.45 {
            let t = smoothstep(0, 0.45, ph)
            a = mixf(-0.7, -2.75, t)
            p.lean = mixf(0.05, -0.14, t)
        } else if ph < 0.62 {
            let t = (ph - 0.45) / 0.17
            a = mixf(-2.75, -0.45, t * t)
            p.lean = mixf(-0.14, 0.32, t)
        } else {
            let t = smoothstep(0.62, 1, ph)
            a = mixf(-0.45, -0.7, t)
            p.lean = mixf(0.32, 0.05, t)
        }
        p.armRx = a
        p.armLx = a * 0.92
        p.armRz = -0.12
        p.armLz = -0.12
        p.legLx = -0.18
        p.legRx = 0.2
        p.bob = -p.lean * 0.05
        return p
    }

    static func carry(_ ph: Float) -> Pose {
        var p = Pose()
        let s = sin(ph), c = cos(ph)
        p.legLx = s * 0.5
        p.legRx = -s * 0.5
        p.armLx = -2.95
        p.armRx = -2.95
        p.armLz = -0.16
        p.armRz = -0.16
        p.bob = abs(c) * 0.03
        p.lean = 0.05
        return p
    }

    static func cheer(_ t: Float) -> Pose {
        var p = Pose()
        let j = abs(sin(t * 5))
        p.bob = j * 0.12
        p.armLx = -2.7
        p.armRx = -2.7
        p.armLz = 0.45
        p.armRz = 0.45
        p.headX = -0.25
        p.squash = 1 + j * 0.05
        return p
    }

    static func thrust(_ ph: Float) -> Pose {
        var p = Pose()
        let t = ph < 0.4 ? smoothstep(0, 0.4, ph) : 1 - smoothstep(0.4, 1, ph)
        p.armRx = mixf(-1.0, -1.55, t)
        p.armRz = -0.1
        p.armLx = mixf(-0.5, -1.2, t)
        p.armLz = -0.3
        p.twist = mixf(0.25, -0.3, t)
        p.lean = mixf(0.05, 0.22, t)
        p.legLx = -0.35
        p.legRx = 0.4
        return p
    }

    static func shiver(_ t: Float) -> Pose {
        var p = Pose()
        let s = sin(t * 30) * 0.012
        p.armLx = -0.95 + s
        p.armRx = -0.95 - s
        p.armLz = -0.55
        p.armRz = -0.55
        p.lean = 0.16
        p.headX = 0.12
        p.bob = s
        return p
    }

    static func warm(_ t: Float) -> Pose {
        var p = Pose()
        p.armLx = -1.25
        p.armRx = -1.25
        p.armLz = -0.12
        p.armRz = -0.12
        p.lean = 0.12
        p.headX = 0.05 + sin(t) * 0.02
        return p
    }

    static var ready: Pose {
        var p = Pose()
        p.armRx = -1.9
        p.armRz = -0.25
        p.armLx = -1.5
        p.armLz = -0.35
        p.lean = 0.1
        p.legLx = -0.3
        p.legRx = 0.35
        p.twist = 0.2
        return p
    }
}

final class Humanoid {
    let root = SCNNode()
    let hips = SCNNode()
    let torso = SCNNode()
    let head = SCNNode()
    let armL = SCNNode(), armR = SCNNode()
    let legL = SCNNode(), legR = SCNNode()
    let handL = SCNNode(), handR = SCNNode()
    /// Attachment point above the head for carried stacks.
    let carry = SCNNode()

    private let hipY: Float = 0.38

    init(_ o: Outfit) {
        root.addChildNode(hips)
        hips.addChildNode(torso)
        hips.addChildNode(legL)
        hips.addChildNode(legR)
        torso.addChildNode(head)
        torso.addChildNode(armL)
        torso.addChildNode(armR)
        armL.addChildNode(handL)
        armR.addChildNode(handR)
        torso.addChildNode(carry)

        // torso
        let tb = MeshBuilder()
        tb.box(0.56, 0.54, 0.42, r: 0.17, at: 0, 0.27, 0, color: ao(o.parka, 0, 0.5, 0.82))
        tb.box(0.6, 0.1, 0.46, r: 0.045, at: 0, 0.06, 0, color: solid(o.trim))
        tb.box(0.5, 0.07, 0.44, r: 0.03, at: 0, 0.33, 0, color: solid(o.parkaDark))
        if o.apron { tb.box(0.36, 0.42, 0.03, r: 0.012, at: 0, 0.22, 0.215, color: solid(Pal.apron)) }
        if let s = o.scarf {
            tb.torus(ring: 0.17, pipe: 0.065, at: 0, 0.54, 0, color: solid(s))
            tb.box(0.12, 0.3, 0.06, r: 0.025, at: 0.1, 0.38, 0.22, rz: 0.15, color: solid(s))
        }
        torso.addChildNode(tb.makeNode(material: Mats.shared.matte))

        // head
        head.position = SCNVector3(0, 0.56, 0)
        let hb = MeshBuilder()
        hb.sphere(radius: 0.235, at: 0, 0.215, 0.035, segments: 18, color: solid(o.skin))
        if o.hood {
            hb.sphere(radius: 0.275, at: 0, 0.235, -0.035, segments: 18, color: solid(o.parka))
            hb.torus(ring: 0.215, pipe: 0.058, at: 0, 0.215, 0.165, rx: .pi / 2, color: solid(o.trim))
            hb.sphere(radius: 0.19, at: 0, 0.36, 0.07, sy: 0.45, segments: 12, color: solid(o.hair))
        } else if let hat = o.hat {
            hb.sphere(radius: 0.262, at: 0, 0.3, 0.0, sy: 0.72, segments: 18, color: solid(hat))
            hb.torus(ring: 0.245, pipe: 0.05, at: 0, 0.25, 0.0, color: solid(o.trim))
            hb.sphere(radius: 0.075, at: 0, 0.5, 0, segments: 10, color: solid(o.trim))
        } else {
            hb.sphere(radius: 0.245, at: 0, 0.26, -0.02, sy: 0.9, segments: 16, color: solid(o.hair))
        }
        for sx: Float in [-1, 1] {
            hb.sphere(radius: 0.03, at: sx * 0.085, 0.235, 0.255, segments: 8, color: solid(Pal.eye))
            hb.sphere(radius: 0.045, at: sx * 0.135, 0.165, 0.215, sy: 0.7, sz: 0.4, segments: 8, color: solid(Pal.blush))
        }
        hb.sphere(radius: 0.03, at: 0, 0.185, 0.272, segments: 8, color: solid(Pal.skinShade))
        if let beard = o.beard {
            hb.sphere(radius: 0.17, at: 0, 0.1, 0.12, sy: 0.8, segments: 12, color: solid(beard))
        }
        if o.goggles {
            hb.box(0.32, 0.075, 0.05, r: 0.02, at: 0, 0.315, 0.235, color: solid(Pal.woodDeep))
            for sx: Float in [-1, 1] {
                hb.cyl(radius: 0.05, height: 0.05, at: sx * 0.08, 0.315, 0.265, rx: .pi / 2, segments: 10, color: solid(Pal.steel))
            }
        }
        head.addChildNode(hb.makeNode(material: Mats.shared.matte))

        // arms (left arm is on +X)
        for (node, hand, sx) in [(armL, handL, Float(1)), (armR, handR, Float(-1))] {
            node.position = SCNVector3(sx * 0.325, 0.44, 0)
            let ab = MeshBuilder()
            ab.capsule(radius: 0.095, height: 0.46, at: 0, -0.2, 0, segments: 10, color: ao(o.parka, -0.45, 0, 0.85))
            ab.torus(ring: 0.085, pipe: 0.035, at: 0, -0.36, 0, color: solid(o.trim))
            ab.sphere(radius: 0.105, at: 0, -0.45, 0, segments: 10, color: solid(o.mittens))
            node.addChildNode(ab.makeNode(material: Mats.shared.matte))
            hand.position = SCNVector3(0, -0.45, 0)
        }

        // legs (pivot at the hips node itself)
        for (node, sx) in [(legL, Float(1)), (legR, Float(-1))] {
            node.position = SCNVector3(sx * 0.135, 0, 0)
            let lb = MeshBuilder()
            lb.capsule(radius: 0.105, height: 0.4, at: 0, -0.17, 0, segments: 10, color: solid(o.pants))
            lb.box(0.22, 0.16, 0.34, r: 0.07, at: 0, -0.3, 0.04, color: solid(o.boots))
            lb.box(0.25, 0.07, 0.3, r: 0.03, at: 0, -0.2, 0.02, color: solid(o.trim))
            node.addChildNode(lb.makeNode(material: Mats.shared.matte))
        }

        carry.position = SCNVector3(0, 0.98, 0.06)
        root.scale = SCNVector3(o.scale, o.scale, o.scale)
        apply(Pose())
    }

    func apply(_ p: Pose) {
        hips.position.y = hipY + p.bob
        hips.eulerAngles.x = p.lean
        let inv = 1 / sqrt(p.squash)
        hips.scale = SCNVector3(inv, p.squash, inv)
        torso.eulerAngles.y = p.twist
        armL.eulerAngles = SCNVector3(p.armLx, 0, p.armLz)
        armR.eulerAngles = SCNVector3(p.armRx, 0, -p.armRz)
        legL.eulerAngles.x = p.legLx
        legR.eulerAngles.x = p.legRx
        head.eulerAngles = SCNVector3(p.headX, p.headY, 0)
    }
}

// MARK: - Tools

enum Tools {

    static func axe() -> SCNNode {
        let b = MeshBuilder()
        b.cylBetween(V3(0, 0, -0.14), V3(0, 0, 0.62), radius: 0.028, segments: 8, color: solid(Pal.wood))
        b.box(0.05, 0.27, 0.2, r: 0.02, at: 0, 0.02, 0.6, color: solid(Pal.steel))
        b.box(0.03, 0.31, 0.06, r: 0.012, at: 0, 0.02, 0.71, color: solid(Pal.snow))
        return b.makeNode(material: Mats.shared.satin)
    }

    static func spear() -> SCNNode {
        let b = MeshBuilder()
        b.cylBetween(V3(0, 0, -0.75), V3(0, 0, 1.2), radius: 0.022, segments: 8, color: solid(Pal.wood))
        b.cone(top: 0, bottom: 0.055, height: 0.26, at: 0, 0, 1.32, rx: .pi / 2, segments: 6, color: solid(Pal.steel))
        return b.makeNode(material: Mats.shared.satin)
    }

    /// Torch with an additive flame. Returns the stick node and the flame node.
    static func torch() -> (node: SCNNode, flame: SCNNode) {
        let b = MeshBuilder()
        b.cylBetween(V3(0, -0.1, 0), V3(0, 0.5, 0.12), radius: 0.028, segments: 8, color: solid(Pal.woodDark))
        b.cyl(radius: 0.05, height: 0.12, at: 0, 0.52, 0.125, segments: 8, color: solid(Pal.soot))
        let node = b.makeNode(material: Mats.shared.matte)

        let fb = MeshBuilder()
        let mesh = Gen.lathe([V2(0, 0), V2(0.09, 0.04), V2(0.1, 0.12), V2(0.05, 0.26), V2(0, 0.36)], segments: 8, smooth: true)
        fb.raw(mesh) { p, _ in
            let t = clampf(p.y / 0.36, 0, 1)
            return t < 0.5 ? mixc(V4(1.7, 0.95, 0.26, 1), V4(1.4, 0.42, 0.07, 1), t / 0.5)
                           : mixc(V4(1.4, 0.42, 0.07, 1), V4(0.45, 0.05, 0.01, 1), (t - 0.5) / 0.5)
        }
        let flame = fb.makeNode(material: Mats.shared.flame)
        flame.position = SCNVector3(0, 0.56, 0.125)
        node.addChildNode(flame)
        return (node, flame)
    }

    static func plankStack(_ n: Int = 4) -> SCNNode {
        let b = MeshBuilder()
        for i in 0..<n {
            let tone = i % 2 == 0 ? Pal.woodLight : Pal.wood
            b.box(0.3, 0.085, 0.95, r: 0.03, at: 0, 0.05 + Float(i) * 0.09, 0,
                  ry: Float(i % 2 == 0 ? 0.05 : -0.06), color: solid(tone))
        }
        return b.makeNode(material: Mats.shared.matte)
    }

    static func tray() -> SCNNode {
        let b = MeshBuilder()
        b.box(0.62, 0.05, 0.42, r: 0.02, at: 0, 0, 0, color: solid(Pal.woodLight))
        b.cyl(radius: 0.13, height: 0.07, at: -0.14, 0.06, 0, segments: 12, color: solid(Pal.apron))
        b.sphere(radius: 0.1, at: 0.14, 0.08, 0.02, sy: 0.7, segments: 10, color: solid(mixc(Pal.woodDark, Pal.fire, 0.45)))
        return b.makeNode(material: Mats.shared.matte)
    }

    static func mug() -> SCNNode {
        let b = MeshBuilder()
        b.cyl(radius: 0.07, height: 0.15, at: 0, 0, 0, segments: 10, color: solid(Pal.woodLight))
        return b.makeNode(material: Mats.shared.matte)
    }
}

// MARK: - Cast

enum Cast {
    static let chief = Outfit(parka: Pal.chiefRed, parkaDark: Pal.chiefRedDark, scale: 1.14)

    static let lumberjack = Outfit(parka: Pal.lumberTeal, parkaDark: mixc(Pal.lumberTeal, Pal.navy, 0.5),
                                   pants: Pal.woodDark, mittens: Pal.woodLight, scarf: Pal.scarf,
                                   hat: Pal.scarf, hood: false, scale: 1.06)

    static let hunter = Outfit(parka: Pal.hunterOlive, parkaDark: mixc(Pal.hunterOlive, Pal.navy, 0.5),
                               trim: Pal.furDark, pants: Pal.woodDeep, mittens: Pal.furDark,
                               hat: Pal.furDark, beard: Pal.woodDark, hood: false, scale: 1.1)

    static let server = Outfit(parka: Pal.serverBlue, parkaDark: mixc(Pal.serverBlue, Pal.navy, 0.5),
                               pants: Pal.navy, mittens: Pal.apron, hat: Pal.apron, apron: true,
                               hood: false, scale: 1.0)

    static let runner = Outfit(parka: Pal.villagerA, parkaDark: mixc(Pal.villagerA, Pal.navy, 0.5),
                               scarf: Pal.scarf, scale: 1.0)

    static let villagerA = Outfit(parka: Pal.villagerA, parkaDark: mixc(Pal.villagerA, Pal.navy, 0.5),
                                  pants: Pal.woodDark, scale: 0.98)

    static let villagerB = Outfit(parka: Pal.villagerB, parkaDark: mixc(Pal.villagerB, Pal.woodDeep, 0.5),
                                  pants: Pal.navy, hat: Pal.woodDark, hood: false, scale: 1.0)

    /// Maren: cook and elder.
    static let maren = Outfit(parka: Pal.villagerB, parkaDark: mixc(Pal.villagerB, Pal.woodDeep, 0.5),
                              trim: Pal.apron, pants: Pal.woodDark, mittens: Pal.apron,
                              hair: Pal.snow, scarf: Pal.chiefRed, apron: true, hood: false, scale: 0.94)

    /// Sela: cartographer.
    static let sela = Outfit(parka: Pal.lumberTeal, parkaDark: mixc(Pal.lumberTeal, Pal.navy, 0.5),
                             pants: Pal.woodDark, mittens: Pal.woodLight, hair: Pal.wood,
                             scarf: Pal.apron, hood: false, goggles: true, scale: 1.0)
}
