import RealityKit
import simd

/// Snow tracks use the same polylines as the paper map. Keeping these meshes
/// separate lets us reuse the bundled camp texture on the first cold launch.
@MainActor
enum ValleyScenery {
    static func build(in root: Entity) -> [CampSolid] {
        let snow = MeshBuilder()
        var rng = SplitMix(seed: 20129)
        func jitter(_ range: Float) -> Float { Float.random(in: -range...range, using: &rng) }
        func disk(_ p: V2, _ rx: Float, _ rz: Float, _ y: Float, _ tint: V4, rough: Float = 0) {
            var points = [V3(p.x,y,p.y)]
            var faces: [UInt32] = []
            let count: UInt32 = 32
            for i in 0..<count {
                let a = Float(i)*2*Float.pi/Float(count)
                let r = 1 + jitter(rough)
                points.append(V3(p.x+cos(a)*rx*r,y,p.y+sin(a)*rz*r))
                faces += [0,(i+1)%count+1,i+1]
            }
            snow.addRaw(positions: points,normals: Array(repeating: V3(0,1,0),count: points.count),
                        indices: faces,color: solid(tint))
        }
        let track = Pal.c(0xC3CADA)
        for (index,trail) in WorldLayout.trails.enumerated() {
            let y = 0.012 + Float(index)*0.0006
            for (a,b) in zip(trail,trail.dropFirst()) {
                let forward = simd_normalize(b-a)
                let side = V2(-forward.y,forward.x)
                let count = max(1,Int(simd_distance(a,b)*1.6))
                for i in 0...count {
                    let fraction = Float(i)/Float(count)
                    let p = a + (b-a)*fraction + side * (0.25*sin(fraction*Float.pi))
                    let width = 1.18 + jitter(0.08)
                    disk(p,width,width,y,track,rough:0.06)
                    let step = p + side * (i.isMultiple(of: 2) ? 0.22 : -0.22)
                    snow.box(0.125,0.01,0.26,r:0.004,at:step.x,0.024,step.y,
                             ry:atan2(forward.x,forward.y),color:solid(Pal.c(0xABBACD)))
                    if i.isMultiple(of: 3) {
                        let q = p + side * (i.isMultiple(of: 2) ? 1.33 : -1.33)
                        snow.sphere(radius:0.17,at:q.x,-0.028,q.y,sx:1.8,sy:0.6,segments:7,color:solid(Pal.snow))
                    }
                }
            }
        }
        for p in WorldLayout.stands { disk(p,2.55,1.65,0.022,track,rough:0.08) }
        let lake = V2(63.5,24)
        disk(lake,7.66,7.1,0.028,Pal.snowBlue,rough:0.06)
        disk(lake,7.16,6.6,0.032,Pal.ice,rough:0.05)
        disk(lake,5.68,5.24,0.036,Pal.c(0x6FB2D3),rough:0.06)
        for _ in 0..<28 {
            let p = lake + V2(jitter(5),jitter(4))
            snow.box(0.64+jitter(0.54),0.01,0.056,r:0.003,at:p.x,0.045,p.y,ry:0.26,color:solid(Pal.ice))
        }
        var foliage: [CampSolid] = []
        for (i,p) in WorldLayout.trees.enumerated() {
            guard let tree = RKKit.pine(variant:i%6) else { continue }
            tree.position = V3(p.x,-0.07,p.y)
            tree.scale = V3(repeating: 0.97+jitter(0.29))
            tree.orientation = simd_quatf(angle:jitter(3),axis:V3(0,1,0))
            root.addChild(tree)
            foliage.append(CampSolid(tree,trunk:0.26))
            let q = p + V2(0.42,0.27)
            snow.sphere(radius:0.72,at:q.x,-0.08,q.y,sx:1.22,sy:0.43,segments:9,color:solid(Pal.snow))
            for _ in 0..<4 {
                let t = q + V2(jitter(1),jitter(1))
                snow.raw(Gen.icosphere(subdiv:0),at:t.x,0.07,t.y,ry:jitter(3),
                         sx:0.2,sy:0.17,sz:0.23,color:solid(i%3 == 0 ? Pal.steel : Pal.pineLight))
            }
        }
        // Serrated ore outcrops beyond the back fence, clear of the road.
        for i in 0..<19 {
            let x = 17 + Float(i)*3.1, h: Float = 5 + jitter(2.5)
            let z: Float = -47 + jitter(1.4)
            snow.cone(top:0.68,bottom:4.35,height:h,at:x,h/2-0.2,z,segments:7,color:ao(Pal.steelDark,0,h))
            snow.cone(top:0.5,bottom:2.36,height:h*0.47,at:x,h*0.775,z,segments:7,color:solid(Pal.snow))
        }
        if let ground = snow.rkModel() { root.addChild(ground) }
        return foliage
    }
}
