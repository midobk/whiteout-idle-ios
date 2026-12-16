import Foundation
import simd

/// Metres in the same X/Z plane as Frostwood. The map, terrain, navigation and
/// building interactions all use these survey points in YardSite.layout order.
enum WorldLayout {
    static let points: [V2] = [
        V2(23,-24), V2(25,-6), V2(37,4), V2(23,11), V2(37,-16),
        V2(28,26), V2(46,30), V2(40,17), V2(51,8), V2(64,25),
        V2(58,-35), V2(62,-19), V2(50,-10), V2(40,-31), V2(64,7)
    ]
    static let apron: Float = 3.65
    static let stands = points.map { $0 + V2(0,apron) }
    static let rails: [(V2,V2)] = [
        (V2(13.6,-42),V2(13.6,-13)),(V2(13.6,-8),V2(13.6,5.4)),
        (V2(13.6,11),V2(13.6,14)),(V2(13.6,18),V2(13.6,38)),
        (V2(13.6,-42),V2(72,-42)),(V2(72,-42),V2(72,38)),(V2(72,38),V2(13.6,38))
    ]
    static let trails: [[V2]] = {
        let planner = CampNavigation()
        planner.replace(obstacles)
        return trailGuides.map { guide in
            var line = [guide[0]]
            for waypoint in guide.dropFirst() {
                if let path = planner.path(from: line.last!,to: waypoint,radius: 0.92) {
                    line.append(contentsOf: path)
                }
            }
            return line
        }
    }()
    private static let trailGuides: [[V2]] = {
        let s = stands
        return [
            [V2(13.6,8), V2(19,7), V2(24,6), V2(31,8), s[2], V2(44,9), s[8], V2(58,13),s[14]],
            [V2(13.6,-10),V2(19,-10),V2(21,-4),s[1],V2(26,1),V2(24,6)],
            [V2(13.6,16),s[3],V2(31,17),s[7],V2(45,17),s[8]],
            [V2(19,7),V2(18,12),s[3],V2(21,22),s[5],V2(36,31),s[6],V2(54,32),s[9],V2(60,21),V2(58,13)],
            [s[5], V2(33,24),s[7],V2(47,25),V2(51,28),V2(54,32)],
            [V2(19,-10),V2(20,-17),s[0],V2(30,-24),s[13],V2(48,-29),s[10]],
            [s[0],V2(29,-16),s[4],V2(44,-14),s[12],V2(58,-10),s[11],V2(57,-23),s[10]],
            [s[1],V2(32,-5),s[4],V2(44,-14),V2(46,-22),s[13]],
            [V2(31,8),V2(32,1),V2(32,-5),s[12],V2(55,1),V2(58,13)]
        ]
    }()
    static let copses: [V2] = [
        V2(17,-33),V2(27,-36),V2(34,-30),V2(48,-36),V2(66,-34),V2(67,-26),
        V2(17,-23),V2(32,-19),V2(40,-21),V2(51,-20),V2(67,-12),V2(31,-11),
        V2(18,-2),V2(40,-3),V2(59,-3),V2(68,0),V2(31,3),V2(47,1),
        V2(28,11),V2(36,12),V2(54,16),V2(17,23),V2(34,20),V2(42,25),
        V2(18,33),V2(36,35),V2(58,36),V2(69,32)
    ]
    static let trees: [V2] = copses.flatMap { [$0, $0 + V2(-1.25,1.36), $0 + V2(1.48,0.65)] }
    static let obstacles: [CampNavigation.Obstacle] = points.map {
        .box(center: $0, size: V2(5.4,4.5))
    } + trees.map { .disk(center: $0, radius: 0.26) }
}
