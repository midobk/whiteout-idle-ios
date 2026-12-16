// swiftc -O "whiteout Idle/Reimagine/Game/RKCameraMotion.swift" tools/CameraMotionTests.swift -o /tmp/camera-tests
import Foundation

@main
struct CameraMotionTests {
    static func main() {
        var samples = [Float]()
        for fps in [30, 60, 120] {
            var motion = RKCameraMotion()
            let dt = 1 / Float(fps)
            var lens = SIMD2<Float>(1, 0)
            let start = SIMD3<Float>(0, 0, 0)
            let end = SIMD3<Float>(1, 2, 3)
            precondition(motion.track(start, dt: dt) == start)
            for i in 1...fps * 2 {
                let old = lens
                lens = motion.lens(zoom: lens.x, yaw: lens.y, to: 3.08, angle: 1.04, manual: false, dt: dt)
                precondition(lens.x >= old.x - 0.00001 && lens.x <= 3.081)
                precondition(lens.y >= old.y - 0.00001 && lens.y <= 1.041)
                if i == 1 { precondition(lens.x < 1.03) }
                if i == fps / 2 { samples.append(lens.x) }
                let point = motion.track(end, dt: dt)
                precondition(point.z <= 3.001 && point.z.isFinite)
            }
            precondition(abs(lens.x - 3.08) < 0.001)
            for _ in 1...fps * 2 {
                lens = motion.lens(zoom: lens.x, yaw: lens.y, to: 1, angle: 0, manual: false, dt: dt)
                precondition(lens.x >= 0.999)
            }
            precondition(lens.x < 1.001)
            motion.takeControl()
            let wrap = motion.lens(zoom: 2, yaw: 3.13, to: 2, angle: -3.13, manual: true, dt: dt)
            precondition(abs(wrap.y) > 3.12 && wrap.x == 2)
        }
        precondition(samples.max()! - samples.min()! < 0.0001)
        print("Camera checks passed at 30, 60 and 120 Hz. Zoom at 0.5 s:", samples)
    }
}
