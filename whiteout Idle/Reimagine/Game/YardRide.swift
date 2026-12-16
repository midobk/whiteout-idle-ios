import RealityKit
import simd

extension YardArt {
    /// Origin on the snow, +Z forward. Clear deck space for the Chief's boots.
    @MainActor static func ride(motor: Bool) -> Entity {
        let mesh = MeshBuilder()
        let rubber = solid(Pal.c(0x18263B))
        let steel = solid(Pal.c(0x7799AF))
        let enamel = solid(Pal.c(0x007C8C))
        let amber = solid(Pal.c(0xFFAD27))
        let ivory = solid(Pal.c(0xFFF1C6))
        let ash = solid(Pal.c(0xE4A35E))
        let walnut = solid(Pal.c(0x85452D))
        let red = solid(Pal.c(0xDE4236))
        let sides: [Float] = [-1, 1]

        for side in sides {
            let x = side * 0.36
            // Steel edges, turned-up tips and a matching pair of braces.
            mesh.box(0.15, 0.05, motor ? 0.68 : 1.7, r: 0.02,
                     at: x, 0.025, motor ? 0.42 : -0.09, color: rubber)
            mesh.box(0.15, 0.06, 0.29, r: 0.026, at: x, 0.11, 0.844,
                     rx: -0.72, color: motor ? amber : red)
            mesh.box(0.12, 0.05, motor ? 0.67 : 1.68, r: 0.014,
                     at: x, 0.065, motor ? 0.42 : -0.09, color: motor ? enamel : ash)
            for z: Float in [0.32, 0.61] {
                mesh.cylBetween(V3(x, 0.07, z), V3(side * 0.23, 0.28, 0.46),
                                radius: 0.035, color: motor ? steel : walnut)
            }
            // Raked handlebars leave the rider's arms free.
            mesh.cylBetween(V3(side * 0.27, 0.22, 0.52), V3(side * 0.27, 0.93, 0.37),
                            radius: 0.034, color: motor ? rubber : walnut)
            mesh.cyl(radius: 0.05, height: 0.21, at: side * 0.345, 0.93, 0.37,
                     rz: .pi / 2, color: motor ? rubber : red)
        }
        mesh.cyl(radius: 0.033, height: 0.69, at: 0, 0.93, 0.37,
                 rz: .pi / 2, color: motor ? steel : ash)

        if motor {
            mesh.box(0.5, 0.2, 1.12, r: 0.09, at: 0, 0.1, -0.36, color: rubber)
            for i in 0..<10 {
                mesh.box(0.53, 0.16, 0.043, r: 0.012, at: 0, 0.098,
                         -0.84 + Float(i) * 0.106, color: solid(Pal.c(0x34465C)))
            }
            mesh.box(0.75, 0.095, 1.52, r: 0.045, at: 0, 0.2125, -0.154, color: enamel)
            mesh.box(0.69, 0.23, 0.58, r: 0.1, at: 0, 0.35, 0.54, color: rubber)
            mesh.box(0.68, 0.28, 0.52, r: 0.11, at: 0, 0.51, 0.55, rx: 0.22, color: amber)
            mesh.box(0.47, 0.26, 0.07, r: 0.032, at: 0, 0.736, 0.555,
                     rx: -0.39, color: solid(Pal.c(0x234664)))
            mesh.box(0.38, 0.112, 0.09, r: 0.04, at: 0, 0.49, 0.796, rx: 0.22, color: ivory)
            for side in sides {
                mesh.box(0.065, 0.031, 0.265, r: 0.014, at: side * 0.125, 0.626, 0.65,
                         rx: 0.22, color: enamel)
                mesh.box(0.112, 0.07, 0.07, r: 0.025, at: side * 0.252, 0.22, -0.9, color: red)
            }
            // Strapped cylindrical survival pack on the rear rack.
            mesh.cyl(radius: 0.138, height: 0.62, at: 0, 0.39, -0.676, rz: .pi / 2, color: amber)
            for side in sides {
                mesh.cyl(radius: 0.145, height: 0.06, at: side * 0.19, 0.39, -0.676,
                         rz: .pi / 2, color: rubber)
            }
        } else {
            for z: Float in [-0.65, 0.04, 0.48] {
                mesh.box(0.8, 0.074, 0.08, r: 0.019, at: 0, 0.161, z, color: walnut)
                for side in sides {
                    mesh.box(0.08, 0.126, 0.08, r: 0.015, at: side * 0.36, 0.127, z, color: ash)
                }
            }
            for i in -2...2 {
                mesh.box(0.126, 0.066, 1.5, r: 0.022, at: Float(i) * 0.14, 0.227, -0.075,
                         color: i == 0 ? red : ash)
            }
            mesh.box(0.63, 0.15, 0.069, r: 0.022, at: 0, 0.693, 0.422, rx: -0.2, color: red)
            for side in sides {
                mesh.cylBetween(V3(side * 0.31, 0.22, 0.17), V3(side * 0.27, 0.68, 0.43),
                                radius: 0.024, color: ivory)
                mesh.cyl(radius: 0.034, height: 0.09, at: side * 0.23, 0.693, 0.422,
                         rx: 1.37, color: amber)
            }
        }
        let root = Entity()
        if let model = mesh.rkModel() { root.addChild(model) }
        return root
    }
}
