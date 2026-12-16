import Foundation
import simd
typealias V2 = SIMD2<Float>
@main
struct FootworkChecks {
    static func main() {
        let nav = CampNavigation()
        let gap: Float = 1.76
        for radius: Float in [0.48, 0.85] {
            let crowd: [CampNavigation.Obstacle] = [.disk(center: .zero, radius: gap - radius)]
            let joined = nav.avoiding(crowd)
            for i in 0..<72 {
                let a = Float(i) * .pi / 36
                let start = V2(cos(a),sin(a)) * 4
                let near = nav.slide(from: start, by: -2 * start, radius: radius, avoiding: crowd)
                precondition(abs(simd_length(near)-gap) < 0.003)
                precondition(CampNavigation.blocked(start, by: -2 * start, radius: radius, bodies: crowd))
                let end = simd_normalize(near) * 2.09
                precondition(!CampNavigation.blocked(near, by: end-near, radius: radius, bodies: crowd))
                var previous = near
                let path = joined.path(from: near, to: -start, radius: radius)!
                for pt in path {
                    precondition(!CampNavigation.blocked(previous, by: pt-previous, radius: radius, bodies: crowd))
                    precondition(joined.free(pt, radius: radius))
                    previous = pt
                }
                precondition(previous == -start)
            }
        }
        precondition(nav.clear(V2(-3, 0), V2(3,0)))
        print("Passed 144 swept collisions, backsteps, hostile route detours, and terrain cache isolation")
    }
}
