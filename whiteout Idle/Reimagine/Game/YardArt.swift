import RealityKit
import simd

/// Fronts face +Z. Each station batches its
/// static props into one vertex-coloured mesh, with separate moving parts.
@MainActor
enum YardArt {
    static func station(_ site: YardSite) -> Entity {
        let root = Entity()
        let m = MeshBuilder()
        let tint: V4
        switch site {
        case .make(.bread): tint = Pal.c(0xC74560)
        case .make(.food): tint = Pal.lumberTeal
        case .make(.smoked): tint = Pal.c(0x815447)
        case .make(.iron): tint = Pal.c(0x994120)
        case .make(.furniture): tint = Pal.c(0x506899)
        case .make(.tools): tint = Pal.c(0x23586B)
        default: tint = site.tint
        }
        func box(_ x: Float,_ y: Float,_ z: Float,_ w: Float,_ h: Float,_ d: Float,_ c: V4) {
            // Straight boards use twelve triangles. Save bevels for silhouettes.
            let a = w/2, b = h/2
            let timber = Gen.prism(points: [V2(-a,-b),V2(a,-b),V2(a,b),V2(-a,b)], depth: d)
            m.raw(timber,at: x,y,z,color: ao(c,y-b,y+b,0.81))
        }
        func post(_ x: Float,_ z: Float,_ height: Float) {
            box(x,height/2,z,0.13,height,0.13,Pal.woodDeep)
            box(x,height,z,0.17,0.09,0.17,Pal.snow)
        }
        func logs(_ split: Bool, x origin: Float, z: Float) {
            for i in 0..<6 {
                let y: Float = i < 3 ? 0.22 : (i < 5 ? 0.59 : 0.96)
                let x: Float = origin + (i < 3 ? Float(i-1)*0.43 : (i < 5 ? Float(i-3)*0.43-0.215 : 0))
                m.cyl(radius: 0.212,height: 1.42,at: x,y,z,rx: 1.57,color: solid(Pal.woodDark))
                m.cyl(radius: 0.172,height: 0.03,at: x,y,z+0.72,rx: 1.57,color: solid(split ? Pal.gold : Pal.woodLight))
                box(x,y,z+0.74,0.024,0.2,0.02,Pal.woodDark)
            }
        }
        func wheel(_ x: Float,_ y: Float,_ z: Float) {
            let blade = MeshBuilder()
            blade.cyl(radius: 0.42,height: 0.08,at: 0,0,0,rx: 1.57,segments: 24,color: solid(Pal.steel))
            for i in 0..<12 {
                let angle = Float(i)*Float.pi/6
                blade.box(0.12,0.16,0.09,r: 0.01,at: sin(angle)*0.43,cos(angle)*0.43,0,rz: -angle+0.4,color: solid(Pal.snowShade))
            }
            blade.cyl(radius: 0.13,height: 0.12,at: 0,0,0,rx: 1.57,color: solid(Pal.fire))
            if let part = blade.rkModel() {
                part.name = "blade"
                part.position = V3(x,y,z)
                root.addChild(part)
            }
        }
        func workshop() {
            let garage = site == .garage
            let hearth = site == .make(.iron) || site == .make(.smoked)
            let cafe = site == .make(.food) || site == .make(.bread) || site == .merchant
            let front: Float = garage ? 0.6 : 1.35
            let center = (front-2.1)/2, depth = front+2.1
            let eave: Float = hearth ? 3.12 : 2.85
            let wall = hearth || garage ? Pal.steelDark : (cafe ? Pal.wood : Pal.woodDark)
            box(0,0.12,center,5.12,0.34,depth+0.12,Pal.stoneDark)
            let course = (eave-0.26)/9
            for i in 0..<9 {
                let color = i.isMultiple(of: 2) ? wall : mixc(wall,tint,0.24)
                m.box(5,course+0.01,depth,r: 0.035,at: 0,0.26+(Float(i)+0.5)*course,center,color: solid(color))
            }
            for side: Float in [-1,1] {
                for z: Float in [-2.04,front-0.06] {
                    box(side*2.43,eave/2,z,0.23,eave,0.23,Pal.woodDeep)
                }
                // Leaded windows on the side walls with deep snow-covered sills.
                let x = side*2.53
                box(x,1.59,center,0.1,1.32,1.49,Pal.woodDeep)
                box(x+side*0.055,1.59,center,0.04,1.12,1.29,Pal.ember)
                box(x+side*0.09,1.59,center,0.06,1.2,0.08,Pal.woodDeep)
                box(x+side*0.09,1.59,center,0.06,0.08,1.36,Pal.woodDeep)
                box(x,0.93,center,0.29,0.09,1.62,Pal.snowShade)
                box(0,eave-0.09,center+side*depth/2,5.18,0.19,0.18,Pal.woodDeep)
            }
            // Alternate the ridge direction, pitch and exposed painted fascia.
            let cross = garage || site == .make(.boards) || site == .make(.food) || site == .make(.tools)
            let run: Float = cross ? depth/2 : 2.5
            let rise: Float = hearth ? 1.68 : (cafe ? 1.46 : 1.14)
            let angle = atan2(rise,run)
            let length = (run+0.32)/cos(angle)
            let span: Float = cross ? 5.7 : depth+0.62
            let gable = Gen.prism(points: [V2(-run,0),V2(run,0),V2(0,rise)],depth: span-0.62)
            m.raw(gable,at: 0,eave,center,ry: cross ? .pi/2 : 0,color: solid(tint))
            for sign: Float in [-1,1] {
                let offset = sign*(run+0.32)/2
                let y = eave+rise+0.07-length*sin(angle)/2
                let x: Float = cross ? 0 : offset
                let z: Float = cross ? center+offset : center
                let pitch: Float = cross ? sign*angle : 0
                let roll: Float = cross ? 0 : -sign*angle
                m.box(cross ? span : length,0.23,cross ? length : span,r: 0.035,
                      at: x,y,z,rx: pitch,rz: roll,color: solid(tint))
                m.box(cross ? span-0.08 : length-0.14,0.19,cross ? length-0.14 : span-0.08,r: 0.085,
                      at: x*0.94,y+0.25,center+(z-center)*0.94,rx: pitch,rz: roll,color: solid(Pal.snow))
            }
            if !cross {
                for ring in 0...1 {
                    m.cyl(radius: ring == 0 ? 0.42 : 0.31,height: 0.09,at: 0,eave+0.52,front+Float(ring)*0.06,
                          rx: .pi/2,segments: 14,color: solid(ring == 0 ? Pal.woodDeep : Pal.ember))
                }
                box(0,eave+0.52,front+0.11,0.06,0.7,0.05,Pal.woodDeep)
                box(0,eave+0.52,front+0.11,0.7,0.06,0.05,Pal.woodDeep)
            }
            if hearth || site == .make(.food) || site == .make(.bread) {
                let top: Float = hearth ? 5.1 : 4.64
                box(-1.46,(top+2.8)/2,-0.88,0.58,top-2.8,0.57,Pal.stoneDark)
                box(-1.46,top,-0.88,0.76,0.18,0.76,Pal.navy)
                box(-1.46,top+0.1,-0.88,0.48,0.08,0.48,Pal.soot)
                if hearth {
                    let smoke = RKKit.chimneySmoke()
                    smoke.position = V3(-1.46,top+0.16,-0.88)
                    root.addChild(smoke)
                }
            }
            if garage {
                box(0,1.32,0.69,4.12,2.64,0.24,Pal.navy)
                for i in 0..<8 {
                    box(0,0.18+Float(i)*0.305,0.82,3.84,0.28,0.08,Pal.steelDark)
                }
                for i in -2...2 { box(Float(i)*0.74,1.99,0.88,0.61,0.21,0.05,Pal.ice) }
                for side: Float in [-1,1] {
                    box(side*2.04,1.26,0.84,0.19,2.52,0.24,tint)
                    for i in 0...2 { box(side*2.04,0.27+Float(i)*0.4,0.97,0.19,0.17,0.04,Pal.navy) }
                    box(side*1.36,0.023,1.58,0.09,0.04,1.18,Pal.gold)
                }
                return
            }
            // Door and serving window. Keep the right-hand corner free for inventory.
            box(-1.74,1.24,1.42,1.18,2.4,0.16,Pal.woodDeep)
            box(-1.74,1.23,1.52,0.98,2.2,0.09,tint)
            box(-1.74,1.78,1.58,0.66,0.65,0.06,Pal.ember)
            box(-1.74,1.78,1.62,0.07,0.65,0.04,Pal.woodDeep)
            box(-1.74,1.78,1.62,0.68,0.07,0.04,Pal.woodDeep)
            box(-1.74,0.08,1.81,1.29,0.16,0.72,Pal.woodDark)
            m.sphere(radius: 0.077,at: -1.4,1.08,1.61,segments: 8,color: solid(Pal.gold))
            box(0.45,1.66,1.39,3.05,1.68,0.15,Pal.woodDeep)
            for i in -2...2 {
                let x = 0.45+Float(i)*0.56
                box(x,1.71,1.48,0.49,1.28,0.045,hearth ? Pal.fire : Pal.ember)
                box(x,1.57,1.52,0.49,0.08,0.04,Pal.woodDark)
            }
            if cafe {
                for i in -4...4 {
                    let x = 0.45+Float(i)*0.355
                    let stripe = i.isMultiple(of: 2) ? tint : Pal.fur
                    m.box(0.357,0.07,0.86,r: 0.02,at: x,2.48,1.8,rx: 0.29,color: solid(stripe))
                    box(x,2.29,2.2,0.355,0.15,0.07,stripe)
                }
            }
            box(0.45,0.45,1.8,2.84,0.9,0.64,tint)
            for i in -3...3 { box(0.45+Float(i)*0.4,0.46,2.13,0.36,0.66,0.04,Pal.woodDark) }
            m.box(3.02,0.14,0.8,r: 0.034,at: 0.45,0.93,1.8,color: solid(Pal.woodLight))
        }
        func pen() {
            for side: Float in [-1,1] {
                for z: Float in [-1.74,0,1.56] { post(side*2.34,z,1.23) }
                for y: Float in [0.41,0.89] {
                    box(side*2.34,y,-0.09,0.13,0.17,3.34,Pal.wood)
                    box(0,y,side > 0 ? 1.56 : -1.74,4.68,0.17,0.12,Pal.wood)
                }
            }
            post(0,-1.74,1.23)
            for x: Float in [-0.79,0.38] {
                for z: Float in [-0.46,0.13] {
                    box(x,0.51,z,0.15,1.01,0.15,Pal.woodDeep)
                    box(x,0.1,z,0.17,0.19,0.17,Pal.soot)
                }
            }
            m.sphere(radius: 0.61,at: -0.23,1.13,-0.16,sx: 1.66,sz: 0.81,color: solid(Pal.woodDark))
            m.sphere(radius: 0.39,at: 0.52,1.48,-0.12,sy: 1.65,color: solid(Pal.wood))
            m.sphere(radius: 0.41,at: 0.61,1.92,0.02,color: solid(Pal.woodDark))
            m.sphere(radius: 0.25,at: 0.61,1.78,0.37,sz: 1.28,color: solid(Pal.woodLight))
            m.sphere(radius: 0.12,at: 0.61,1.86,0.63,color: solid(Pal.navy))
            for d: Float in [-1,1] {
                m.sphere(radius: 0.059,at: 0.61+d*0.2,2,0.37,color: solid(Pal.navy))
                m.sphere(radius: 0.13,at: 0.61+d*0.43,2.07,-0.04,sx: 1.64,color: solid(Pal.wood))
                let top = V3(0.61+d*0.53,2.93,-0.09)
                m.cylBetween(V3(0.61+d*0.14,2.16,0),top,radius: 0.059,color: solid(Pal.woodDeep))
                m.cylBetween(top-V3(d*0.13,0.29,0),top+V3(d*0.24,-0.08,0),radius: 0.046,color: solid(Pal.woodDeep))
            }
            for x: Float in [-1.83,-1.23] {
                m.cyl(radius: 0.24,height: 0.61,at: x,0.32,1.89,color: solid(Pal.steel))
                m.cyl(radius: 0.19,height: 0.14,at: x,0.68,1.89,color: solid(Pal.snowShade))
                m.cyl(radius: 0.22,height: 0.06,at: x,0.77,1.89,color: solid(Pal.lumberTeal))
            }
        }

        switch site {
        case .make(.wood):
            for (i,p) in [V3(-1.51,0.86,-0.76),V3(0,1.12,-0.66),V3(1.55,0.74,-0.89),V3(-1.85,0.5,0.97)].enumerated() {
                if let pine = RKKit.pine(variant: i%3) {
                    pine.position = V3(p.x,0,p.z)
                    pine.scale = V3(repeating: p.y)
                    root.addChild(pine)
                }
            }
            logs(false,x: -0.43,z: 1.35)
            m.cyl(radius: 0.43,height: 0.52,at: 1.07,0.24,1.39,color: solid(Pal.woodDark))
            m.cyl(radius: 0.37,height: 0.04,at: 1.07,0.51,1.39,color: solid(Pal.woodLight))
        case .make(.fuel):
            for i in -1...1 { logs(true,x: Float(i)*1.44,z: -0.87) }
            for x: Float in [-2.22,2.22] {
                post(x,-1.58,1.92)
                post(x,-0.08,1.57)
            }
            m.box(4.87,0.19,2.1,at: 0,1.73,-0.83,rx: 0.22,color: solid(Pal.roofDark))
            m.box(4.82,0.14,2,at: 0,1.88,-0.84,rx: 0.22,color: solid(Pal.snow))
            logs(true,x: -1.1,z: 1.14)
            logs(true,x: 0.33,z: 1.27)
        case .make(.berries):
            for i in -1...1 {
                let x = Float(i)*1.62
                box(x,0.15,-0.08,1.44,0.35,3.44,Pal.woodDark)
                for side: Float in [-1,1] { box(x+side*0.67,0.36,-0.08,0.11,0.15,3.48,Pal.woodLight) }
                for j in -1...1 {
                    let z = Float(j)*1.09-0.08
                    let y: Float = 0.52+0.08*Float((i+j+2)%3)
                    m.sphere(radius: 0.66,at: x,y,z,sy: 0.91,segments: 10,color: solid(j == i ? Pal.pine : Pal.pineLight))
                    m.sphere(radius: 0.41,at: x,y+0.5,z-0.06,sy: 0.28,segments: 8,color: solid(Pal.snow))
                    for k in -2...2 {
                        let a = Float(k)*0.76
                        m.sphere(radius: 0.137,at: x+sin(a)*0.54,y+0.31,z+cos(a)*0.55,segments: 7,color: solid(Pal.chiefRed))
                    }
                }
            }
        case .make(.ore):
            for i in -2...2 {
                let x = Float(i)*0.87
                let height: Float = 3.3-abs(x)*0.98
                m.raw(Gen.icosphere(subdiv: 1),at: x,0.05,-0.69,ry: x,sx: 0.94,sy: height,sz: 1.38,color: snowTop(Pal.steelDark))
                if abs(i) == 2 {
                    for j in -1...1 {
                        m.box(0.23,1.15,0.25,at: x+Float(j)*0.23,0.66,0.69,rz: Float(j)*(-0.39),color: solid(Pal.fire))
                    }
                }
            }
            box(0,1,0.68,1.91,2.01,0.23,Pal.soot)
            for d: Float in [-1,1] {
                box(d,1.04,0.84,0.26,2.1,0.36,Pal.woodDark)
                box(d*0.47,0.12,1.48,0.09,0.08,1.42,Pal.steel)
            }
            for i in 0..<5 { box(0,0.04,0.91+Float(i)*0.29,1.39,0.12,0.16,Pal.woodDark) }
            box(0,2.08,0.86,2.54,0.28,0.4,Pal.wood)
            box(0,2.24,0.86,2.5,0.08,0.37,Pal.snow)
            box(-0.98,1.55,1.08,0.23,0.36,0.2,Pal.ember)
        case .make(.fish):
            m.cyl(radius: 2.16,height: 0.13,at: 0,0.036,0,segments: 20,color: solid(Pal.ice))
            m.cyl(radius: 1.52,height: 0.05,at: 0.14,0.1,0.08,segments: 16,color: solid(Pal.iceDeep))
            for i in 0..<8 { box(-1.65,0.18,Float(i)*0.41-1.43,1.3,0.13,0.39,Pal.wood) }
            for z: Float in [-1.45,1.45] { post(-2.16,z,0.81) }
            m.cylBetween(V3(-1.83,0.26,0),V3(0.51,2.43,0),radius: 0.058,color: solid(Pal.woodDeep))
            m.cylBetween(V3(0.51,2.43,0),V3(0.51,0.15,0),radius: 0.017,color: solid(Pal.navy))
            m.sphere(radius: 0.18,at: 0.51,0.24,0,color: solid(Pal.chiefRed))
            m.cyl(radius: 0.32,height: 0.56,at: -1.61,0.52,0.93,color: solid(Pal.steel))
        case .make(.milk): pen()
        default: workshop()
        }

        switch site {
        case .merchant:
            for i in -1...1 {
                let x = 0.44+Float(i)*0.81
                box(x,1.31,1.86,0.69,0.62,0.56,i == 0 ? Pal.roof : Pal.pine)
                box(x,1.32,1.86,0.11,0.65,0.59,Pal.gold)
                box(x,1.34,1.86,0.71,0.11,0.59,Pal.gold)
            }
        case .make(.boards):
            wheel(-0.32,1.26,1.9)
            for i in 0...3 { box(1.12,1.07+Float(i)*0.14,1.85,1.24,0.13,0.55,Pal.wood) }
        case .make(.tools):
            box(0.12,1.18,1.84,0.62,0.36,0.43,Pal.steelDark)
            box(0.12,1.46,1.84,1.21,0.22,0.53,Pal.navy)
            m.box(0.1,1.03,0.1,at: 0.99,1.48,1.93,rz: -0.67,color: solid(Pal.woodDeep))
            box(1.28,1.87,1.93,0.55,0.23,0.23,Pal.steel)
        case .make(.furniture):
            for x: Float in [0.04,0.79] {
                for z: Float in [1.61,2.09] { box(x,1.22,z,0.11,0.44,0.11,Pal.woodDeep) }
                box(x,1.83,1.61,0.11,0.86,0.11,Pal.woodDeep)
            }
            box(0.41,1.48,1.85,0.92,0.13,0.68,Pal.wood)
            for y: Float in [1.8,2.1] { box(0.41,y,1.61,0.77,0.21,0.11,Pal.wood) }
        case .make(.bread):
            for i in -1...1 {
                let x = 0.43+Float(i)*0.8
                m.sphere(radius: 0.31,at: x,1.15,1.87,sx: 1.1,sy: 0.79,segments: 10,color: solid(Pal.scarf))
                for j in -1...1 { box(x+Float(j)*0.14,1.35,1.87,0.052,0.07,0.26,Pal.woodLight) }
            }
        case .make(.smoked):
            for x: Float in [-0.86,1.73] { box(x,1.63,1.83,0.09,1.26,0.1,Pal.woodDeep) }
            box(0.44,2.23,1.83,2.78,0.11,0.12,Pal.woodDark)
            for i in -2...2 {
                let x = 0.44+Float(i)*0.49
                m.cone(top: 0.18,bottom: 0.04,height: 0.24,at: x,2.12,1.83,segments: 6,color: solid(Pal.roofDark))
                m.sphere(radius: 0.179,at: x,1.64,1.83,sy: 2.28,segments: 9,color: solid(Pal.fire))
                m.sphere(radius: 0.04,at: x,1.42,1.97,segments: 6,color: solid(Pal.navy))
            }
        case .make(.iron),.make(.food):
            let foundry = site == .make(.iron)
            m.cyl(radius: 0.37,height: 0.53,at: 0.21,1.26,1.87,color: solid(Pal.navy))
            m.cyl(radius: 0.33,height: 0.065,at: 0.21,1.53,1.87,color: solid(foundry ? Pal.fire : Pal.pineLight))
            box(0.21,0.48,2.16,0.94,0.47,0.09,Pal.navy)
            box(0.21,0.48,2.21,0.67,0.29,0.04,Pal.ember)
            for i in -1...1 { box(0.21+Float(i)*0.18,0.48,2.24,0.06,0.34,0.04,Pal.navy) }
            if foundry {
                for i in 0...2 { box(1.23,1.08+Float(i)*0.17,1.86,0.81,0.16,0.39,Pal.steel) }
            } else {
                m.cylBetween(V3(0.33,1.54,1.87),V3(0.8,2.05,1.9),radius: 0.05,color: solid(Pal.woodDark))
                for i in 0...2 { m.cone(top: 0.27,bottom: 0.14,height: 0.18,at: 1.28,1.09+Float(i)*0.108,1.85,color: solid(Pal.fur)) }
            }
        default: break
        }
        if let mesh = m.rkModel() { root.addChild(mesh) }
        return root
    }
}
