//
//  SnowfallNode.swift
//  whiteout Idle
//
//  A simple SKEmitterNode that rains snow over the world. Attached to the
//  camera so the flakes keep falling even when the camera moves.
//

import SpriteKit

final class SnowfallNode: SKNode {
    func makeSnow() {
        removeAllChildren()

        // Two restrained parallax layers feel deeper than one dense curtain
        // of identical dots, while leaving the playfield and HUD easy to read.
        addLayer(birthRate: 19, speed: 42, scale: 0.009, alpha: 0.54,
                 lifetime: 9, drift: -7, z: 0)
        addLayer(birthRate: 6, speed: 70, scale: 0.020, alpha: 0.72,
                 lifetime: 6.5, drift: -15, z: 1)
    }

    private func addLayer(birthRate: CGFloat, speed: CGFloat, scale: CGFloat,
                          alpha: CGFloat, lifetime: CGFloat, drift: CGFloat,
                          z: CGFloat) {
        let emitter = SKEmitterNode()
        emitter.particleTexture = ArtCatalog.texture("fx_smoke_puff", fallback: "smoke_puff")
        emitter.particleBirthRate = birthRate
        emitter.particleLifetime = lifetime
        emitter.particleLifetimeRange = lifetime * 0.28
        emitter.particleSpeed = speed
        emitter.particleSpeedRange = speed * 0.34
        emitter.emissionAngle = -.pi / 2
        emitter.emissionAngleRange = .pi / 16
        emitter.xAcceleration = drift
        emitter.particleAlpha = alpha
        emitter.particleAlphaRange = alpha * 0.24
        emitter.particleAlphaSpeed = -0.025
        emitter.particleScale = scale
        emitter.particleScaleRange = scale * 0.45
        emitter.particleRotationRange = .pi
        emitter.particleRotationSpeed = z == 0 ? 0.18 : -0.24
        emitter.particleColor = .white
        emitter.particleColorBlendFactor = 0.82
        emitter.particleBlendMode = .alpha
        emitter.position = CGPoint(x: 80, y: 620)
        emitter.particlePositionRange = CGVector(dx: 1_050, dy: 0)
        emitter.zPosition = z
        addChild(emitter)
    }
}
