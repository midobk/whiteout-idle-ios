import Foundation

/// Critically damped motion in log magnification and unwrapped heading.
/// Exact integration keeps the same response across different frame rates.
struct RKCameraMotion {
    private var velocity = SIMD2<Float>.zero
    private var panVelocity = SIMD3<Float>.zero
    private var center: SIMD3<Float>?

    mutating func takeControl() {
        velocity = .zero
    }

    mutating func lens(zoom: Float, yaw: Float, to scale: Float, angle: Float,
                       manual: Bool, dt: Float) -> SIMD2<Float> {
        let turn = atan2(sin(angle - yaw), cos(angle - yaw))
        let error = SIMD2(log(zoom / scale), -turn)
        let rate: Float = manual ? 30 : scale < zoom ? 5.4 : 6.2
        let decay = exp(-rate * dt)
        let slope = velocity + error * rate
        let remaining = (error + slope * dt) * decay
        velocity = (velocity - slope * (rate * dt)) * decay
        let heading = yaw + turn + remaining.y
        return SIMD2(min(4, max(0.72, scale * exp(remaining.x))), atan2(sin(heading), cos(heading)))
    }

    mutating func track(_ point: SIMD3<Float>, dt: Float) -> SIMD3<Float> {
        let rate: Float = 17
        let error = (center ?? point) - point
        let slope = panVelocity + error * rate
        let decay = exp(-rate * dt)
        let next = point + (error + slope * dt) * decay
        panVelocity = (panVelocity - slope * (rate * dt)) * decay
        center = next
        return next
    }
}
