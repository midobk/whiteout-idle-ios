//
//  Bear.swift
//  whiteout Idle
//
//  Chunky polar bear, part-based so it can rear, prowl and swipe.
//  Faces +Z.
//

import SceneKit
import UIKit
import simd

final class Bear {
    let root = SCNNode()
    /// Pivot at the hips: rotate it to rear up.
    let rear = SCNNode()
    let head = SCNNode()
    private var frontLegs: [SCNNode] = []
    private var backLegs: [SCNNode] = []

    init(storm: Bool = false, size: Float = 1) {
        let fur = storm ? Pal.c(0xB8C7D6) : Pal.bear
        let shade = storm ? Pal.c(0x7F93A8) : Pal.bearShade
        let furFn: ColorFn = { p, n in
            let low = smoothstep(0.75, 0.1, p.y)
            let belly = smoothstep(0.0, -0.7, n.y)
            return mixc(fur, shade, clampf(low * 0.45 + belly * 0.5, 0, 1))
        }

        // body
        let bb = MeshBuilder()
        bb.sphere(radius: 0.6, at: 0, 0.1, 0.62, sx: 1.0, sy: 0.92, sz: 1.6, segments: 18, color: furFn)
        bb.sphere(radius: 0.5, at: 0, 0.28, 0.95, sx: 1.05, sy: 0.9, sz: 1.0, segments: 16, color: furFn)
        bb.sphere(radius: 0.57, at: 0, 0.08, 0.0, segments: 16, color: furFn)
        bb.sphere(radius: 0.12, at: 0, 0.2, -0.55, segments: 8, color: solid(fur))
        if storm {
            for i in 0..<6 {
                let z = -0.2 + Float(i) * 0.24
                bb.cone(top: 0, bottom: 0.11, height: 0.44,
                        at: 0, 0.74 - abs(Float(i) - 2.5) * 0.03, z, rx: -0.35, segments: 5, color: solid(Pal.ice))
            }
        }
        rear.addChildNode(bb.makeNode(material: Mats.shared.matte))
        rear.position = SCNVector3(0, 0.74, -0.5)
        root.addChildNode(rear)

        // head
        head.position = SCNVector3(0, 0.3, 1.5)
        let hb = MeshBuilder()
        hb.sphere(radius: 0.36, at: 0, 0, 0, sx: 1.0, sy: 0.9, sz: 1.05, segments: 16, color: furFn)
        hb.box(0.27, 0.22, 0.36, r: 0.1, at: 0, -0.07, 0.33, color: solid(fur))
        hb.sphere(radius: 0.075, at: 0, -0.02, 0.52, segments: 8, color: solid(Pal.eye))
        for sx: Float in [-1, 1] {
            hb.sphere(radius: 0.1, at: sx * 0.24, 0.27, -0.06, segments: 8, color: solid(fur))
        }
        head.addChildNode(hb.makeNode(material: Mats.shared.matte))

        if storm {
            let eb = MeshBuilder()
            for sx: Float in [-1, 1] {
                eb.sphere(radius: 0.045, at: sx * 0.16, 0.07, 0.3, segments: 8, color: solid(V4(1, 1, 1, 1)))
            }
            head.addChildNode(eb.makeNode(material: Mats.shared.rune))
        } else {
            let dark = MeshBuilder()
            for sx: Float in [-1, 1] {
                dark.sphere(radius: 0.042, at: sx * 0.16, 0.07, 0.3, segments: 8, color: solid(Pal.eye))
            }
            head.addChildNode(dark.makeNode(material: Mats.shared.matte))
        }
        rear.addChildNode(head)

        // legs
        func leg(at pos: V3, parent: SCNNode) -> SCNNode {
            let n = SCNNode()
            n.position = SCNVector3(pos.x, pos.y, pos.z)
            let lb = MeshBuilder()
            lb.capsule(radius: 0.19, height: 0.78, at: 0, -0.26, 0, segments: 12, color: furFn)
            lb.sphere(radius: 0.22, at: 0, -0.56, 0.06, sy: 0.5, sz: 1.25, segments: 12,
                      color: solid(mixc(fur, shade, 0.3)))
            n.addChildNode(lb.makeNode(material: Mats.shared.matte))
            parent.addChildNode(n)
            return n
        }
        frontLegs = [leg(at: V3(0.3, -0.1, 1.05), parent: rear), leg(at: V3(-0.3, -0.1, 1.05), parent: rear)]
        backLegs = [leg(at: V3(0.32, 0.66, -0.55), parent: root), leg(at: V3(-0.32, 0.66, -0.55), parent: root)]

        root.scale = SCNVector3(size, size, size)
        pose(rearAmount: 0)
    }

    /// - Parameters:
    ///   - rearAmount: 0 standing ... 1 fully reared.
    ///   - headPitch: positive looks down.
    ///   - stride: leg swing in radians.
    func pose(rearAmount: Float, headPitch: Float = 0, stride: Float = 0) {
        rear.eulerAngles.x = -rearAmount
        head.eulerAngles.x = headPitch
        frontLegs[0].eulerAngles.x = -rearAmount * 0.9 + stride
        frontLegs[1].eulerAngles.x = -rearAmount * 0.9 - stride
        backLegs[0].eulerAngles.x = -stride
        backLegs[1].eulerAngles.x = stride
    }
}
