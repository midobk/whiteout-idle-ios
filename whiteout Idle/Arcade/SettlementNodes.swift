//
//  SettlementNodes.swift
//  whiteout Idle
//
//  Large, readable work sites for the arcade settlement. These are deliberately
//  assembled from the project's existing art plus SpriteKit primitives so each
//  station has a distinct silhouette and visible job without depending on more
//  opaque raster assets.
//

import SpriteKit

enum SettlementRole {
    case lumber
    case hunting
    case kitchen
    case supplies
    case crew
    case armory
    case townHall
}

final class WorkingBuildingNode: SKNode {
    private let workLight: SKShapeNode
    private let windowGlow: SKShapeNode
    private let activityColor: SKColor
    private let activityIntensity: CGFloat
    private let activityDelay: TimeInterval
    /// Ground-footprint collision. The resolver treats the chief as a point,
    /// so these values include a small foot-radius allowance without keeping
    /// him a full character-height away from the front step.
    private(set) var collisionHalfWidth: CGFloat = 0
    private(set) var collisionBottom: CGFloat = 0
    private(set) var collisionTop: CGFloat = 0

    /// Facilities intentionally stay compact. The player sees one real cabin
    /// per site rather than the full history of upgrades piled together.
    /// `plaqueText` remains part of the scene-facing API; it now selects a
    /// visual prop variant without putting another caption in the world.
    init(role: SettlementRole, title: String, spriteName: String, level: Int = 1,
         plaqueText: String? = nil) {
        let metrics = Self.metrics(for: role)
        workLight = SKShapeNode(ellipseOf: CGSize(width: min(72, metrics.building.width * 0.27),
                                                  height: 22))
        windowGlow = SKShapeNode(rectOf: metrics.windowSize,
                                 cornerRadius: min(metrics.windowSize.width, metrics.windowSize.height) * 0.18)
        activityColor = metrics.lightColor
        activityIntensity = min(0.44, 0.29 + CGFloat(max(0, level - 1)) * 0.025)
        activityDelay = metrics.activityDelay
        super.init()

        // The art is isometric: only its low snow/foundation patch occupies
        // walkable ground. Keep collision on that footprint rather than on
        // the transparent sprite rectangle or the tall roof silhouette.
        let footprintHalfWidth = metrics.building.width * metrics.footprintHalfWidthRatio
        let footprintBottom = metrics.building.height * metrics.footprintBottomRatio
        let footprintTop = metrics.building.height * metrics.footprintTopRatio
        collisionHalfWidth = footprintHalfWidth + 16
        collisionBottom = footprintBottom - 12
        collisionTop = footprintTop + 8

        // A15: B's buildings have baked shadows and their own window light;
        // collision follows the manifest footprint (front-centre origin).
        let artID = Self.artID(for: role, level: level)
        let hasArt = ArtCatalog.has(artID)
        let tierOneID = artID.replacingOccurrences(of: "_t2", with: "_t1").replacingOccurrences(of: "_t3", with: "_t1")
        if hasArt, let footprint = ArtSpec.screenFootprint(artID) ?? ArtSpec.screenFootprint(tierOneID) {
            collisionHalfWidth = footprint.halfWidth + 16
            collisionBottom = -12
            collisionTop = footprint.depth + 8
        }
        if !hasArt {
            addContactShadow(width: metrics.building.width,
                             footprintHalfWidth: footprintHalfWidth,
                             footprintBottom: footprintBottom)
        }

        // Warm light spilling across the threshold makes the camp feel
        // inhabited while staying quieter than a floating status indicator.
        workLight.fillColor = metrics.lightColor
        workLight.strokeColor = .clear
        workLight.glowWidth = 8
        workLight.blendMode = .add
        // The painted doors sit above the sprite's low anchor; placing the
        // spill on the threshold keeps it attached to the doorway instead of
        // floating below the building on the snow.
        workLight.position = CGPoint(x: metrics.doorwayX, y: 22)
        workLight.zPosition = 1.55
        addChild(workLight)

        let building = ArtCatalog.sprite(Self.artID(for: role, level: level), fallback: spriteName)
        building.size = metrics.building
        building.anchorPoint = CGPoint(x: 0.5, y: 0.10)
        // A15: a shipped bld_* image uses the 384 pt building cell, base at y 0.08.
        ArtCatalog.applySpecGeometry(building, id: Self.artID(for: role, level: level), category: .building)
        building.zPosition = 2
        addChild(building)

        // The glow follows the actual window/opening in each source image, so
        // it enriches the painted detail instead of looking pasted on.
        windowGlow.fillColor = metrics.lightColor
        windowGlow.strokeColor = SKColor(red: 1.0, green: 0.88, blue: 0.58, alpha: 0.58)
        windowGlow.lineWidth = 0.8
        windowGlow.glowWidth = 6
        windowGlow.blendMode = .add
        windowGlow.position = metrics.windowPosition
        windowGlow.zPosition = 3.1
        addChild(windowGlow)
        if hasArt {
            windowGlow.isHidden = true
            workLight.position = CGPoint(x: 0, y: 6)
        }

        addNameplate(title, buildingWidth: metrics.building.width,
                     footprintBottom: footprintBottom)
        addRoleMarker(role, width: metrics.building.width, height: metrics.building.height,
                      variant: plaqueText)
        updateActivity(active: true)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// Keeps the existing scene API while expressing state through the
    /// building's own window and threshold light.
    func setStatus(_: String, active: Bool = true) {
        updateActivity(active: active)
    }

    private struct Metrics {
        let building: CGSize
        let windowPosition: CGPoint
        let windowSize: CGSize
        let doorwayX: CGFloat
        let lightColor: SKColor
        let activityDelay: TimeInterval
        let footprintHalfWidthRatio: CGFloat
        let footprintBottomRatio: CGFloat
        let footprintTopRatio: CGFloat
    }

    private static func metrics(for role: SettlementRole) -> Metrics {
        switch role {
        case .lumber:
            return Metrics(building: CGSize(width: 285, height: 258),
                           windowPosition: CGPoint(x: -42, y: 142),
                           windowSize: CGSize(width: 27, height: 25), doorwayX: -34,
                           lightColor: SKColor(red: 1.0, green: 0.61, blue: 0.20, alpha: 1),
                           activityDelay: 0.10,
                           footprintHalfWidthRatio: 0.46,
                           footprintBottomRatio: -0.02,
                           footprintTopRatio: 0.30)
        case .hunting:
            return Metrics(building: CGSize(width: 270, height: 245),
                           windowPosition: CGPoint(x: 70, y: 89),
                           windowSize: CGSize(width: 29, height: 31), doorwayX: -55,
                           lightColor: SKColor(red: 1.0, green: 0.66, blue: 0.27, alpha: 1),
                           activityDelay: 0.35,
                           footprintHalfWidthRatio: 0.39,
                           footprintBottomRatio: -0.02,
                           footprintTopRatio: 0.30)
        case .kitchen:
            return Metrics(building: CGSize(width: 258, height: 253),
                           windowPosition: CGPoint(x: 67, y: 57),
                           windowSize: CGSize(width: 40, height: 32), doorwayX: -38,
                           lightColor: SKColor(red: 1.0, green: 0.49, blue: 0.14, alpha: 1),
                           activityDelay: 0.60,
                           footprintHalfWidthRatio: 0.44,
                           footprintBottomRatio: -0.05,
                           footprintTopRatio: 0.27)
        case .supplies:
            return Metrics(building: CGSize(width: 244, height: 224),
                           windowPosition: CGPoint(x: 52, y: 63),
                           windowSize: CGSize(width: 40, height: 31), doorwayX: -41,
                           lightColor: SKColor(red: 1.0, green: 0.66, blue: 0.25, alpha: 1),
                           activityDelay: 0.85,
                           footprintHalfWidthRatio: 0.42,
                           footprintBottomRatio: -0.05,
                           footprintTopRatio: 0.28)
        case .crew:
            return Metrics(building: CGSize(width: 224, height: 208),
                           windowPosition: CGPoint(x: 47, y: 58),
                           windowSize: CGSize(width: 37, height: 29), doorwayX: -38,
                           lightColor: SKColor(red: 1.0, green: 0.64, blue: 0.23, alpha: 1),
                           activityDelay: 1.10,
                           footprintHalfWidthRatio: 0.42,
                           footprintBottomRatio: -0.05,
                           footprintTopRatio: 0.28)
        case .armory:
            return Metrics(building: CGSize(width: 233, height: 215),
                           windowPosition: CGPoint(x: 44, y: 70),
                           windowSize: CGSize(width: 43, height: 27), doorwayX: -28,
                           lightColor: SKColor(red: 1.0, green: 0.37, blue: 0.10, alpha: 1),
                           activityDelay: 1.35,
                           footprintHalfWidthRatio: 0.46,
                           footprintBottomRatio: -0.02,
                           footprintTopRatio: 0.30)
        case .townHall:
            return Metrics(building: CGSize(width: 300, height: 271),
                           windowPosition: CGPoint(x: 63, y: 76),
                           windowSize: CGSize(width: 49, height: 37), doorwayX: -52,
                           lightColor: SKColor(red: 1.0, green: 0.68, blue: 0.27, alpha: 1),
                           activityDelay: 1.60,
                           footprintHalfWidthRatio: 0.42,
                           footprintBottomRatio: -0.05,
                           footprintTopRatio: 0.28)
        }
    }

    private func addContactShadow(width: CGFloat, footprintHalfWidth: CGFloat,
                                  footprintBottom: CGFloat) {
        // A narrow, slightly irregular strip remains hidden under the opaque
        // foundation. It grounds the sprite without inventing a second plot.
        let halfWidth = min(width * 0.28, footprintHalfWidth * 0.70)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -halfWidth, y: 1))
        path.addLine(to: CGPoint(x: -halfWidth * 0.72, y: -4))
        path.addLine(to: CGPoint(x: halfWidth * 0.68, y: -4))
        path.addLine(to: CGPoint(x: halfWidth, y: 0))
        path.addLine(to: CGPoint(x: halfWidth * 0.74, y: 4))
        path.addLine(to: CGPoint(x: -halfWidth * 0.76, y: 4))
        path.closeSubpath()

        let contactShadow = SKShapeNode(path: path)
        contactShadow.fillColor = SKColor(red: 0.08, green: 0.13, blue: 0.16, alpha: 0.22)
        contactShadow.strokeColor = SKColor(red: 0.08, green: 0.13, blue: 0.16, alpha: 0.10)
        contactShadow.lineWidth = 1.5
        contactShadow.position = CGPoint(x: 0, y: footprintBottom)
        contactShadow.zPosition = 1
        addChild(contactShadow)
    }

    private func addNameplate(_ title: String, buildingWidth: CGFloat,
                              footprintBottom: CGFloat) {
        let name = title.uppercased()
        let group = SKNode()
        group.position = CGPoint(x: 0, y: footprintBottom + 14)
        group.zPosition = 5

        let maximumWidth = min(132, buildingWidth * 0.60)
        let estimatedWidth = CGFloat(name.count) * 7.6 + 24
        let plateWidth = min(maximumWidth, max(84, estimatedWidth))
        let plate = SKShapeNode(rectOf: CGSize(width: plateWidth, height: 25), cornerRadius: 4)
        plate.fillColor = SKColor(red: 0.23, green: 0.15, blue: 0.10, alpha: 0.96)
        plate.strokeColor = SKColor(red: 0.72, green: 0.53, blue: 0.31, alpha: 0.92)
        plate.lineWidth = 1.5
        group.addChild(plate)

        for x in [-plateWidth * 0.42, plateWidth * 0.42] {
            let peg = SKShapeNode(circleOfRadius: 1.5)
            peg.fillColor = SKColor(red: 0.82, green: 0.72, blue: 0.52, alpha: 0.88)
            peg.strokeColor = .clear
            peg.position = CGPoint(x: x, y: 0)
            group.addChild(peg)
        }

        let label = SKLabelNode(text: name)
        label.fontName = "AvenirNext-DemiBold"
        label.fontSize = 12.5
        label.fontColor = SKColor(red: 0.96, green: 0.94, blue: 0.86, alpha: 1)
        label.horizontalAlignmentMode = .center
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: 0, y: -0.5)
        label.zPosition = 0.2
        let availableWidth = plateWidth - 18
        if label.frame.width > availableWidth {
            label.xScale = availableWidth / label.frame.width
        }
        group.addChild(label)
        addChild(group)
    }

    private func updateActivity(active: Bool) {
        let tone = active
            ? activityColor
            : SKColor(red: 0.48, green: 0.57, blue: 0.62, alpha: 1)
        workLight.fillColor = tone
        windowGlow.fillColor = tone
        windowGlow.strokeColor = active
            ? SKColor(red: 1.0, green: 0.89, blue: 0.62, alpha: 0.62)
            : SKColor(red: 0.68, green: 0.76, blue: 0.80, alpha: 0.32)

        let high = active ? activityIntensity : 0.13
        let low = active ? high * 0.64 : high * 0.78
        runPulse(on: windowGlow, low: low, high: high, duration: active ? 1.35 : 2.4,
                 key: "windowPulse")
        runPulse(on: workLight, low: low * 0.48, high: high * 0.64,
                 duration: active ? 1.55 : 2.7, key: "thresholdPulse")
    }

    private func runPulse(on node: SKNode, low: CGFloat, high: CGFloat,
                          duration: TimeInterval, key: String) {
        node.removeAction(forKey: key)
        node.alpha = high
        let dim = SKAction.fadeAlpha(to: low, duration: duration)
        dim.timingMode = .easeInEaseOut
        let brighten = SKAction.fadeAlpha(to: high, duration: duration)
        brighten.timingMode = .easeInEaseOut
        node.run(SKAction.sequence([
            SKAction.wait(forDuration: activityDelay),
            SKAction.repeatForever(SKAction.sequence([dim, brighten]))
        ]), withKey: key)
    }

    /// Small role-specific props make similarly shaped cabins readable without
    /// adding wordy labels or oversized plates to the playfield.
    private func addRoleMarker(_ role: SettlementRole, width: CGFloat, height: CGFloat,
                               variant: String?) {
        let details = SKNode()
        details.zPosition = 4.5
        addChild(details)

        switch role {
        case .lumber:
            // A restrained rotating highlight follows the mill's painted saw.
            let sawGlint = SKNode()
            sawGlint.position = CGPoint(x: width * 0.19, y: height * 0.32)
            let hub = SKShapeNode(circleOfRadius: 3.6)
            hub.fillColor = SKColor(red: 0.74, green: 0.84, blue: 0.89, alpha: 0.72)
            hub.strokeColor = SKColor(red: 0.24, green: 0.33, blue: 0.39, alpha: 0.62)
            hub.lineWidth = 1
            sawGlint.addChild(hub)
            let streakPath = CGMutablePath()
            streakPath.move(to: CGPoint(x: 5, y: 0))
            streakPath.addLine(to: CGPoint(x: 15, y: 6))
            let streak = SKShapeNode(path: streakPath)
            streak.strokeColor = SKColor(white: 1, alpha: 0.62)
            streak.lineWidth = 2.2
            streak.lineCap = .round
            sawGlint.addChild(streak)
            details.addChild(sawGlint)
            sawGlint.run(SKAction.repeatForever(SKAction.rotate(byAngle: -.pi * 2, duration: 2.7)))
            addFloatingMotes(to: details, origin: CGPoint(x: width * 0.19, y: height * 0.31),
                             color: SKColor(red: 0.89, green: 0.66, blue: 0.32, alpha: 1),
                             driftX: 13, driftY: 10)

        case .hunting:
            let spearCount = variant == nil ? 2 : 3
            for index in 0..<spearCount {
                let spear = makeSpear()
                spear.position = CGPoint(x: -width * 0.34 + CGFloat(index) * 10,
                                         y: 25 + CGFloat(index % 2) * 3)
                spear.zRotation = -0.24 + CGFloat(index) * 0.11
                details.addChild(spear)
            }

        case .kitchen:
            let smoke = SKEmitterNode()
            smoke.particleTexture = ArtCatalog.texture("fx_smoke_puff", fallback: "smoke_puff")
            smoke.particleBirthRate = 0.42
            smoke.particleLifetime = 2.3
            smoke.particleSpeed = 13
            smoke.particleSpeedRange = 4
            smoke.emissionAngle = .pi / 2
            smoke.emissionAngleRange = .pi / 12
            smoke.particleAlpha = 0.25
            smoke.particleAlphaSpeed = -0.11
            smoke.particleScale = 0.055
            smoke.particleScaleSpeed = 0.045
            smoke.position = CGPoint(x: -3, y: height * 0.67)
            details.addChild(smoke)
            addFloatingMotes(to: details, origin: CGPoint(x: width * 0.18, y: height * 0.49),
                             color: SKColor(red: 1.0, green: 0.48, blue: 0.12, alpha: 1),
                             driftX: 4, driftY: 17)

        case .supplies:
            let rearCrate = makeCrate(size: CGSize(width: 24, height: 20))
            rearCrate.position = CGPoint(x: width * 0.27, y: 11)
            details.addChild(rearCrate)
            let frontCrate = makeCrate(size: CGSize(width: 27, height: 21))
            frontCrate.position = CGPoint(x: width * 0.36, y: 7)
            details.addChild(frontCrate)

        case .crew:
            if variant == nil {
                let rack = SKShapeNode(rectOf: CGSize(width: 54, height: 6), cornerRadius: 2)
                rack.fillColor = SKColor(red: 0.45, green: 0.27, blue: 0.12, alpha: 1)
                rack.strokeColor = SKColor(red: 0.24, green: 0.14, blue: 0.07, alpha: 1)
                rack.lineWidth = 1.3
                rack.position = CGPoint(x: width * 0.26, y: 24)
                details.addChild(rack)
                for offset: CGFloat in [-13, 13] {
                    let axe = makeAxe()
                    axe.position = CGPoint(x: width * 0.26 + offset, y: 25)
                    axe.zRotation = offset < 0 ? -0.20 : 0.20
                    details.addChild(axe)
                }
            } else {
                for (index, x) in [width * 0.23, width * 0.35].enumerated() {
                    let pack = makePack()
                    pack.position = CGPoint(x: x, y: 14 + CGFloat(index) * 2)
                    pack.zRotation = index == 0 ? -0.06 : 0.05
                    details.addChild(pack)
                }
            }

        case .armory:
            let anvilPath = CGMutablePath()
            anvilPath.move(to: CGPoint(x: -17, y: 7))
            anvilPath.addLine(to: CGPoint(x: 17, y: 7))
            anvilPath.addLine(to: CGPoint(x: 9, y: 1))
            anvilPath.addLine(to: CGPoint(x: 6, y: -10))
            anvilPath.addLine(to: CGPoint(x: -8, y: -10))
            anvilPath.addLine(to: CGPoint(x: -10, y: 0))
            anvilPath.closeSubpath()
            let anvil = SKShapeNode(path: anvilPath)
            anvil.fillColor = SKColor(red: 0.34, green: 0.43, blue: 0.49, alpha: 1)
            anvil.strokeColor = SKColor(red: 0.13, green: 0.20, blue: 0.25, alpha: 1)
            anvil.lineWidth = 2
            anvil.position = CGPoint(x: -width * 0.27, y: 14)
            details.addChild(anvil)
            let anvilHighlight = SKShapeNode(rectOf: CGSize(width: 23, height: 2), cornerRadius: 1)
            anvilHighlight.fillColor = SKColor(red: 0.72, green: 0.86, blue: 0.92, alpha: 0.72)
            anvilHighlight.strokeColor = .clear
            anvilHighlight.position = CGPoint(x: -width * 0.27, y: 20)
            details.addChild(anvilHighlight)
            addFloatingMotes(to: details, origin: CGPoint(x: width * 0.19, y: height * 0.33),
                             color: SKColor(red: 1.0, green: 0.35, blue: 0.08, alpha: 1),
                             driftX: 7, driftY: 16)

        case .townHall:
            let pole = SKSpriteNode(color: SKColor(red: 0.34, green: 0.20, blue: 0.10, alpha: 1),
                                    size: CGSize(width: 4, height: 58))
            pole.position = CGPoint(x: width * 0.29, y: height * 0.44)
            details.addChild(pole)
            let flagPath = CGMutablePath()
            flagPath.move(to: CGPoint(x: 0, y: 8))
            flagPath.addLine(to: CGPoint(x: 33, y: 4))
            flagPath.addLine(to: CGPoint(x: 27, y: -10))
            flagPath.addLine(to: CGPoint(x: 0, y: -8))
            flagPath.closeSubpath()
            let flag = SKShapeNode(path: flagPath)
            flag.fillColor = SKColor(red: 0.88, green: 0.25, blue: 0.22, alpha: 1)
            flag.strokeColor = SKColor(red: 0.45, green: 0.10, blue: 0.08, alpha: 1)
            flag.lineWidth = 1.4
            flag.position = CGPoint(x: width * 0.29 + 2, y: height * 0.54)
            details.addChild(flag)
            let relax = SKAction.scaleX(to: 0.93, duration: 1.25)
            relax.timingMode = .easeInEaseOut
            let catchWind = SKAction.scaleX(to: 1.0, duration: 1.05)
            catchWind.timingMode = .easeInEaseOut
            flag.run(SKAction.repeatForever(SKAction.sequence([relax, catchWind])))
        }
    }

    private func makeSpear() -> SKNode {
        let spear = SKNode()
        let shaft = SKSpriteNode(color: SKColor(red: 0.43, green: 0.26, blue: 0.12, alpha: 1),
                                 size: CGSize(width: 3.5, height: 50))
        shaft.position = CGPoint(x: 0, y: 19)
        spear.addChild(shaft)
        let pointPath = CGMutablePath()
        pointPath.move(to: CGPoint(x: 0, y: 9))
        pointPath.addLine(to: CGPoint(x: -5, y: -5))
        pointPath.addLine(to: CGPoint(x: 5, y: -5))
        pointPath.closeSubpath()
        let point = SKShapeNode(path: pointPath)
        point.fillColor = SKColor(red: 0.68, green: 0.80, blue: 0.86, alpha: 1)
        point.strokeColor = SKColor(red: 0.24, green: 0.34, blue: 0.40, alpha: 1)
        point.lineWidth = 1.2
        point.position = CGPoint(x: 0, y: 48)
        spear.addChild(point)
        return spear
    }

    private func makeAxe() -> SKNode {
        let axe = SKNode()
        let handle = SKSpriteNode(color: SKColor(red: 0.49, green: 0.30, blue: 0.14, alpha: 1),
                                  size: CGSize(width: 3.5, height: 34))
        handle.position = CGPoint(x: 0, y: 13)
        axe.addChild(handle)
        let head = SKShapeNode(rectOf: CGSize(width: 13, height: 8), cornerRadius: 2)
        head.fillColor = SKColor(red: 0.50, green: 0.65, blue: 0.72, alpha: 1)
        head.strokeColor = SKColor(red: 0.20, green: 0.30, blue: 0.35, alpha: 1)
        head.lineWidth = 1.2
        head.position = CGPoint(x: 3, y: 29)
        axe.addChild(head)
        return axe
    }

    private func makeCrate(size: CGSize) -> SKNode {
        let crate = SKNode()
        let box = SKShapeNode(rectOf: size, cornerRadius: 2.5)
        box.fillColor = SKColor(red: 0.61, green: 0.38, blue: 0.18, alpha: 1)
        box.strokeColor = SKColor(red: 0.28, green: 0.16, blue: 0.07, alpha: 1)
        box.lineWidth = 1.6
        crate.addChild(box)
        let bracePath = CGMutablePath()
        bracePath.move(to: CGPoint(x: -size.width * 0.34, y: -size.height * 0.30))
        bracePath.addLine(to: CGPoint(x: size.width * 0.34, y: size.height * 0.30))
        bracePath.move(to: CGPoint(x: size.width * 0.34, y: -size.height * 0.30))
        bracePath.addLine(to: CGPoint(x: -size.width * 0.34, y: size.height * 0.30))
        let braces = SKShapeNode(path: bracePath)
        braces.strokeColor = SKColor(red: 0.35, green: 0.20, blue: 0.09, alpha: 0.78)
        braces.lineWidth = 1.2
        crate.addChild(braces)
        let snowCap = SKShapeNode(rectOf: CGSize(width: size.width - 5, height: 3.5), cornerRadius: 1.75)
        snowCap.fillColor = SKColor(red: 0.91, green: 0.96, blue: 0.98, alpha: 0.86)
        snowCap.strokeColor = .clear
        snowCap.position = CGPoint(x: 0, y: size.height * 0.47)
        crate.addChild(snowCap)
        return crate
    }

    private func makePack() -> SKNode {
        let pack = SKNode()
        let body = SKShapeNode(rectOf: CGSize(width: 22, height: 27), cornerRadius: 6)
        body.fillColor = SKColor(red: 0.22, green: 0.47, blue: 0.58, alpha: 1)
        body.strokeColor = SKColor(red: 0.10, green: 0.25, blue: 0.31, alpha: 1)
        body.lineWidth = 1.4
        pack.addChild(body)
        let flap = SKShapeNode(rectOf: CGSize(width: 17, height: 8), cornerRadius: 3)
        flap.fillColor = SKColor(red: 0.30, green: 0.59, blue: 0.66, alpha: 1)
        flap.strokeColor = SKColor(red: 0.11, green: 0.28, blue: 0.34, alpha: 1)
        flap.lineWidth = 1
        flap.position = CGPoint(x: 0, y: 5)
        pack.addChild(flap)
        let strap = SKSpriteNode(color: SKColor(red: 0.82, green: 0.67, blue: 0.38, alpha: 0.92),
                                 size: CGSize(width: 3, height: 22))
        strap.position = CGPoint(x: 0, y: -1)
        pack.addChild(strap)
        return pack
    }

    private func addFloatingMotes(to parent: SKNode, origin: CGPoint, color: SKColor,
                                  driftX: CGFloat, driftY: CGFloat) {
        for index in 0..<3 {
            let mote = SKShapeNode(circleOfRadius: index == 0 ? 1.8 : 1.25)
            mote.fillColor = color
            mote.strokeColor = .clear
            mote.glowWidth = 1.8
            mote.alpha = 0
            let offset = CGPoint(x: CGFloat(index - 1) * 4, y: CGFloat(index % 2) * 3)
            mote.position = CGPoint(x: origin.x + offset.x, y: origin.y + offset.y)
            parent.addChild(mote)

            let dx = driftX * (index == 1 ? -0.55 : 0.45 + CGFloat(index) * 0.20)
            let dy = driftY * (0.78 + CGFloat(index) * 0.12)
            let flight = SKAction.group([
                SKAction.moveBy(x: dx, y: dy, duration: 0.62),
                SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.70, duration: 0.10),
                    SKAction.fadeOut(withDuration: 0.52)
                ]),
                SKAction.scale(to: 0.45, duration: 0.62)
            ])
            mote.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.wait(forDuration: 1.8 + Double(index) * 0.43, withRange: 0.7),
                flight,
                SKAction.moveBy(x: -dx, y: -dy, duration: 0),
                SKAction.scale(to: 1, duration: 0)
            ])))
        }
    }
}

/// The camp entrance: two chunky posts and a crossbeam arch over the fence
/// opening, with the region's name on a small hanging sign. Deliberately
/// doorless — the ads' camps read as open palisade gaps, not barn doors.
final class FrontierGateNode: SKNode {
    private let caption: SKLabelNode
    private let signGroup = SKNode()
    private var gateLights: [SKNode] = []

    init(regionTitle: String, open: Bool = true) {
        caption = SKLabelNode(text: regionTitle)
        caption.fontName = "AvenirNext-Heavy"
        caption.fontSize = 12
        caption.fontColor = .white
        caption.verticalAlignmentMode = .center
        caption.horizontalAlignmentMode = .center
        super.init()

        let wood = SKColor(red: 0.47, green: 0.27, blue: 0.12, alpha: 1)
        let woodDark = SKColor(red: 0.23, green: 0.13, blue: 0.06, alpha: 1)
        let woodLight = SKColor(red: 0.68, green: 0.42, blue: 0.20, alpha: 1)

        // Posts flank the opening, feet on the fence line.
        for x: CGFloat in [-Tuning.gateHalfWidth - 14, Tuning.gateHalfWidth + 14] {
            let footShadow = makeSoftShadow(size: CGSize(width: 38, height: 20))
            footShadow.alpha = 0.72
            footShadow.position = CGPoint(x: x, y: -37)
            footShadow.zPosition = 0.2
            addChild(footShadow)

            let frost = SKShapeNode(ellipseOf: CGSize(width: 44, height: 16))
            frost.fillColor = SKColor(red: 0.82, green: 0.91, blue: 0.96, alpha: 0.16)
            frost.strokeColor = SKColor(red: 0.69, green: 0.82, blue: 0.90, alpha: 0.32)
            frost.lineWidth = 1.5
            frost.position = CGPoint(x: x, y: -36)
            frost.zPosition = 0.3
            addChild(frost)

            let postDepth = SKShapeNode(rectOf: CGSize(width: 27, height: 96), cornerRadius: 7)
            postDepth.fillColor = woodDark.withAlphaComponent(0.56)
            postDepth.strokeColor = .clear
            postDepth.position = CGPoint(x: x + 3, y: 7)
            postDepth.zPosition = 3
            addChild(postDepth)

            let post = SKShapeNode(rectOf: CGSize(width: 26, height: 96), cornerRadius: 7)
            post.fillColor = wood
            post.strokeColor = woodDark
            post.lineWidth = 3.5
            post.position = CGPoint(x: x, y: 10)
            post.zPosition = 4
            addChild(post)

            let grainHighlight = SKShapeNode(rectOf: CGSize(width: 3, height: 67), cornerRadius: 1.5)
            grainHighlight.fillColor = woodLight.withAlphaComponent(0.34)
            grainHighlight.strokeColor = .clear
            grainHighlight.position = CGPoint(x: x - 7, y: 8)
            grainHighlight.zPosition = 4.4
            addChild(grainHighlight)

            let peg = SKShapeNode(circleOfRadius: 3.2)
            peg.fillColor = woodDark.withAlphaComponent(0.88)
            peg.strokeColor = woodLight.withAlphaComponent(0.38)
            peg.lineWidth = 1
            peg.position = CGPoint(x: x, y: 31)
            peg.zPosition = 5
            addChild(peg)

            let snow = SKShapeNode(ellipseOf: CGSize(width: 34, height: 18))
            snow.fillColor = SKColor(white: 0.97, alpha: 0.98)
            snow.strokeColor = SKColor(red: 0.72, green: 0.82, blue: 0.92, alpha: 1)
            snow.lineWidth = 2
            snow.position = CGPoint(x: x, y: 58)
            snow.zPosition = 5
            addChild(snow)
        }

        // Crossbeam with a shallow front face and snow lip for readable depth.
        let beamWidth = Tuning.gateHalfWidth * 2 + 68
        let beamDepth = SKShapeNode(rectOf: CGSize(width: beamWidth, height: 17), cornerRadius: 6)
        beamDepth.fillColor = woodDark.withAlphaComponent(0.72)
        beamDepth.strokeColor = .clear
        beamDepth.position = CGPoint(x: 0, y: 58)
        beamDepth.zPosition = 5
        addChild(beamDepth)
        let beam = SKShapeNode(rectOf: CGSize(width: beamWidth, height: 16), cornerRadius: 6)
        beam.fillColor = wood
        beam.strokeColor = woodDark
        beam.lineWidth = 3
        beam.position = CGPoint(x: 0, y: 62)
        beam.zPosition = 6
        addChild(beam)
        let beamHighlight = SKShapeNode(rectOf: CGSize(width: beamWidth - 24, height: 2.5), cornerRadius: 1.25)
        beamHighlight.fillColor = woodLight.withAlphaComponent(0.38)
        beamHighlight.strokeColor = .clear
        beamHighlight.position = CGPoint(x: 0, y: 65)
        beamHighlight.zPosition = 6.4
        addChild(beamHighlight)
        let beamSnow = SKShapeNode(rectOf: CGSize(width: beamWidth - 10, height: 6), cornerRadius: 3)
        beamSnow.fillColor = SKColor(white: 0.97, alpha: 0.96)
        beamSnow.strokeColor = SKColor(red: 0.73, green: 0.84, blue: 0.91, alpha: 0.54)
        beamSnow.lineWidth = 1
        beamSnow.position = CGPoint(x: 0, y: 71)
        beamSnow.zPosition = 7
        addChild(beamSnow)

        // Paired lanterns illuminate the entrance without closing the gap.
        for x: CGFloat in [-Tuning.gateHalfWidth + 5, Tuning.gateHalfWidth - 5] {
            addLantern(at: CGPoint(x: x, y: 26))
        }

        // Region sign hanging from the beam on two short chains.
        signGroup.position = CGPoint(x: 0, y: 55)
        for x: CGFloat in [-56, 56] {
            let chain = SKSpriteNode(color: woodDark, size: CGSize(width: 3.5, height: 14))
            chain.position = CGPoint(x: x, y: -8)
            chain.zPosition = 7
            signGroup.addChild(chain)
        }
        let plate = SKShapeNode(rectOf: CGSize(width: 152, height: 26), cornerRadius: 9)
        plate.fillColor = SKColor(red: 0.18, green: 0.16, blue: 0.14, alpha: 0.96)
        plate.strokeColor = SKColor(red: 0.80, green: 0.89, blue: 0.94, alpha: 0.55)
        plate.lineWidth = 2
        plate.position = CGPoint(x: 0, y: -23)
        plate.zPosition = 8
        signGroup.addChild(plate)

        let plateInset = SKShapeNode(rectOf: CGSize(width: 141, height: 17), cornerRadius: 6)
        plateInset.fillColor = .clear
        plateInset.strokeColor = woodLight.withAlphaComponent(0.42)
        plateInset.lineWidth = 1
        plateInset.position = plate.position
        plateInset.zPosition = 8.2
        signGroup.addChild(plateInset)
        caption.position = plate.position
        caption.zPosition = 9
        signGroup.addChild(caption)
        addChild(signGroup)

        fitCaption()
        startIdleSway()
        setOpen(open, animated: false)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    func setRegionTitle(_ title: String) {
        caption.text = title
        fitCaption()
    }

    /// The gate has no doors; opening a region gives the sign a happy swing.
    func setOpen(_ open: Bool, animated: Bool = true) {
        let lightAlpha: CGFloat = open ? 1 : 0.46
        for light in gateLights {
            light.removeAction(forKey: "gateState")
            light.run(SKAction.fadeAlpha(to: lightAlpha, duration: animated ? 0.22 : 0),
                      withKey: "gateState")
        }

        guard open, animated else { return }
        signGroup.removeAction(forKey: "idleSway")
        signGroup.removeAction(forKey: "gateResponse")
        signGroup.run(SKAction.sequence([
            SKAction.rotate(toAngle: 0.10, duration: 0.12),
            SKAction.rotate(toAngle: -0.07, duration: 0.18),
            SKAction.rotate(toAngle: 0, duration: 0.16),
            SKAction.run { [weak self] in self?.startIdleSway() }
        ]), withKey: "gateResponse")
    }

    private func addLantern(at position: CGPoint) {
        let lantern = SKNode()
        lantern.position = position
        lantern.zPosition = 7.2

        let glow = SKShapeNode(ellipseOf: CGSize(width: 30, height: 25))
        glow.fillColor = SKColor(red: 1.0, green: 0.54, blue: 0.16, alpha: 1)
        glow.strokeColor = .clear
        glow.glowWidth = 8
        glow.alpha = 0.25
        glow.blendMode = .add
        lantern.addChild(glow)

        let frame = SKShapeNode(rectOf: CGSize(width: 13, height: 18), cornerRadius: 3)
        frame.fillColor = SKColor(red: 0.20, green: 0.16, blue: 0.12, alpha: 0.94)
        frame.strokeColor = SKColor(red: 0.63, green: 0.43, blue: 0.23, alpha: 0.92)
        frame.lineWidth = 1.4
        lantern.addChild(frame)

        let flame = SKShapeNode(rectOf: CGSize(width: 6.5, height: 10), cornerRadius: 2.5)
        flame.fillColor = SKColor(red: 1.0, green: 0.66, blue: 0.22, alpha: 1)
        flame.strokeColor = SKColor(red: 1.0, green: 0.88, blue: 0.52, alpha: 0.78)
        flame.lineWidth = 0.8
        lantern.addChild(flame)

        let cap = SKShapeNode(rectOf: CGSize(width: 16, height: 3), cornerRadius: 1.5)
        cap.fillColor = SKColor(red: 0.22, green: 0.14, blue: 0.08, alpha: 1)
        cap.strokeColor = .clear
        cap.position = CGPoint(x: 0, y: 10)
        lantern.addChild(cap)

        let soften = SKAction.fadeAlpha(to: 0.17, duration: 0.82)
        soften.timingMode = .easeInEaseOut
        let brighten = SKAction.fadeAlpha(to: 0.28, duration: 0.68)
        brighten.timingMode = .easeInEaseOut
        glow.run(SKAction.repeatForever(SKAction.sequence([soften, brighten])))

        addChild(lantern)
        gateLights.append(lantern)
    }

    private func fitCaption() {
        caption.fontSize = 12
        let maxWidth: CGFloat = 132
        if caption.frame.width > maxWidth {
            caption.fontSize = max(8.5, caption.fontSize * maxWidth / caption.frame.width)
        }
    }

    private func startIdleSway() {
        signGroup.removeAction(forKey: "idleSway")
        let right = SKAction.rotate(toAngle: 0.012, duration: 1.85)
        right.timingMode = .easeInEaseOut
        let left = SKAction.rotate(toAngle: -0.012, duration: 1.85)
        left.timingMode = .easeInEaseOut
        signGroup.run(SKAction.repeatForever(SKAction.sequence([right, left])),
                      withKey: "idleSway")
    }
}

/// Shuttles finished meals from the oven's output pile to the serve counter,
/// closing the last manual gap in the meal chain.
final class RunnerWorkerNode: SKNode {
    let carryCapacity = 4

    private let sprite: SKSpriteNode
    private var meals: [(visual: SKNode, kind: CarryKind)] = []
    private var walkPhase: CGFloat = 0
    /// A15 (art-drop-05): `chr_runner` idle/walk with the meals on its tray.
    private var artAnimator: SpriteAnimator?
    var usesArt: Bool { artAnimator != nil }

    var carriedCount: Int { meals.count }
    var nextMealKind: CarryKind? { meals.last?.kind }

    override init() {
        sprite = ArtCatalog.sprite(ArtSpec.stillFrame("chr_runner"), fallback: "worker")
        sprite.size = CGSize(width: 78, height: 78)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.2)
        super.init()

        let shadow = makeSoftShadow(size: CGSize(width: 60, height: 18))
        shadow.position = CGPoint(x: 0, y: -4)
        addChild(shadow)
        addChild(sprite)
        artAnimator = attachCharacterArt(sprite, asset: "chr_runner", replacing: shadow, shadowSize: CGSize(width: 58, height: 17))
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    func animateWalk(dt: TimeInterval, velocity: CGVector) {
        if let artAnimator {
            artAnimator.update(velocity: velocity)
            // The tray is 19 pt in front of the body and 44 pt up; it mirrors with the facing.
            let side: CGFloat = sprite.xScale < 0 ? -1 : 1
            for (index, meal) in meals.enumerated() {
                meal.visual.position = CGPoint(x: 19 * side, y: 46 + CGFloat(index) * 11)
            }
            return
        }
        let moving = hypot(velocity.dx, velocity.dy) > 5
        if moving {
            walkPhase += CGFloat(dt) * 13
            sprite.position = CGPoint(x: 0, y: abs(sin(walkPhase)) * 5)
            if abs(velocity.dx) > 8 {
                sprite.xScale = velocity.dx < 0 ? -abs(sprite.xScale) : abs(sprite.xScale)
            }
        } else {
            sprite.position = .zero
        }
        for (index, meal) in meals.enumerated() {
            meal.visual.position = CGPoint(x: 0, y: 54 + CGFloat(index) * 13)
        }
    }

    func addMeal(kind: CarryKind) {
        guard kind.isCookedFood else { return }
        let meal = CarryItemNode.makeVisual(kind: kind)
        meal.setScale(0.8)
        meal.zPosition = 5
        meals.append((meal, kind))
        addChild(meal)
    }

    @discardableResult
    func dropMeal() -> CarryKind? {
        guard let top = meals.popLast() else { return nil }
        top.visual.removeFromParent()
        return top.kind
    }
}

/// Stands behind the serve counter and hands out stocked meals on his own.
/// The chief's job shrinks to keeping the counter piled high.
final class ServerWorkerNode: SKNode {
    private let sprite: SKSpriteNode
    /// A15 (art-drop-05): `chr_server` idle loop and serve one-shot.
    private var artAnimator: SpriteAnimator?
    var usesArt: Bool { artAnimator != nil }

    override init() {
        sprite = ArtCatalog.sprite(ArtSpec.stillFrame("chr_server"), fallback: "worker")
        sprite.size = CGSize(width: 80, height: 80)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.2)
        super.init()

        let shadow = makeSoftShadow(size: CGSize(width: 62, height: 18))
        shadow.position = CGPoint(x: 0, y: -4)
        addChild(shadow)
        addChild(sprite)

        artAnimator = attachCharacterArt(sprite, asset: "chr_server", replacing: shadow, shadowSize: CGSize(width: 58, height: 17))
        if let artAnimator {
            artAnimator.playLoop("idle")
            return
        }
        sprite.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.moveBy(x: 0, y: 3, duration: 0.7),
            SKAction.moveBy(x: 0, y: -3, duration: 0.7)
        ])))
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    func serveBounce() {
        if let artAnimator {
            artAnimator.playOnce("serve") { [weak artAnimator] in artAnimator?.playLoop("idle") }
            return
        }
        run(SKAction.sequence([
            SKAction.scale(to: 1.10, duration: 0.08),
            SKAction.scale(to: 1.0, duration: 0.12)
        ]))
    }
}

/// A purpose-built hunting helper. Lumber workers remain focused on wood;
/// hunters appear only after the camp has invested in a hunting crew.
final class HunterWorkerNode: SKNode {
    private let sprite: SKSpriteNode
    private let body = SKNode()
    private let spear = SKNode()
    private var walkPhase: CGFloat = 0
    /// A15 (art-drop-05): `chr_hunter` idle/walk/attack; B's spear replaces the drawn one.
    private var artAnimator: SpriteAnimator?
    var usesArt: Bool { artAnimator != nil }

    override init() {
        sprite = ArtCatalog.sprite(ArtSpec.stillFrame("chr_hunter"), fallback: "worker")
        sprite.size = CGSize(width: 84, height: 84)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.2)
        super.init()

        let shadow = makeSoftShadow(size: CGSize(width: 66, height: 20))
        shadow.position = CGPoint(x: 0, y: -5)
        addChild(shadow)
        body.addChild(sprite)
        buildSpear()
        addChild(body)
        artAnimator = attachCharacterArt(sprite, asset: "chr_hunter", replacing: shadow, shadowSize: CGSize(width: 58, height: 17))
        spear.isHidden = artAnimator != nil
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    func animateWalk(dt: TimeInterval, velocity: CGVector) {
        let moving = hypot(velocity.dx, velocity.dy) > 4
        if let artAnimator {
            // body.xScale mirrors (the attack lunge reads it); the animator picks fr/bk.
            if moving, abs(velocity.dx) > 5 { body.xScale = velocity.dx < 0 ? -1 : 1 }
            if !artAnimator.isPlayingOneShot {
                artAnimator.update(velocity: CGVector(dx: abs(velocity.dx), dy: velocity.dy))
            }
            return
        }
        if moving {
            walkPhase += CGFloat(dt) * 13
            sprite.position = CGPoint(x: 0, y: abs(sin(walkPhase)) * 5)
            if abs(velocity.dx) > 5 { body.xScale = velocity.dx < 0 ? -1 : 1 }
        } else {
            sprite.position = .zero
        }
    }

    func attack() {
        artAnimator?.playOnce("attack")
        spear.removeAllActions()
        spear.zRotation = 0.62
        let lunge = SKAction.rotate(toAngle: -0.92, duration: 0.10)
        lunge.timingMode = .easeIn
        let returnStroke = SKAction.rotate(toAngle: 0.62, duration: 0.16)
        returnStroke.timingMode = .easeOut
        spear.run(SKAction.sequence([lunge, returnStroke]))
        body.run(SKAction.sequence([
            SKAction.moveBy(x: body.xScale * 6, y: 0, duration: 0.06),
            SKAction.moveBy(x: body.xScale * -6, y: 0, duration: 0.10)
        ]))
    }

    private func buildSpear() {
        let shaft = SKSpriteNode(color: SKColor(red: 0.43, green: 0.26, blue: 0.11, alpha: 1),
                                 size: CGSize(width: 6, height: 62))
        shaft.position = CGPoint(x: 31, y: 32)
        spear.addChild(shaft)
        let point = SKShapeNode(path: {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: 13))
            path.addLine(to: CGPoint(x: -8, y: -8))
            path.addLine(to: CGPoint(x: 8, y: -8))
            path.closeSubpath()
            return path
        }())
        point.fillColor = SKColor(red: 0.66, green: 0.82, blue: 0.91, alpha: 1)
        point.strokeColor = SKColor(red: 0.22, green: 0.34, blue: 0.43, alpha: 1)
        point.lineWidth = 2
        point.position = CGPoint(x: 31, y: 69)
        spear.addChild(point)
        spear.position = CGPoint(x: 0, y: 0)
        spear.zRotation = 0.62
        spear.zPosition = 4
        body.addChild(spear)
    }
}

// MARK: - Worker art (A15, art-drop-05)

/// Switches a legacy worker sprite to B's spec-scale character art: the
/// 128-pt cell and 0.16 anchor, an animator, and the blob shadow in place of
/// the procedural ellipse. Returns nil (and changes nothing) without the art.
@MainActor
func attachCharacterArt(_ sprite: SKSpriteNode, asset: String, replacing shadow: SKNode,
                        shadowSize: CGSize) -> SpriteAnimator? {
    let animator = SpriteAnimator(sprite: sprite, asset: asset)
    guard animator.isAvailable,
          ArtCatalog.applySpecGeometry(sprite, id: ArtSpec.stillFrame(asset), category: .character) else { return nil }
    sprite.removeAllActions()
    sprite.position = .zero
    if let parent = shadow.parent {
        let blob = CharacterGroundShadow(size: shadowSize, strength: 0.9)
        blob.position = CGPoint(x: 0, y: -4)
        parent.insertChild(blob, at: 0)
        shadow.isHidden = true
    }
    animator.playLoop("idle")
    return animator
}

// MARK: - Art ids (A2)

extension WorkingBuildingNode {
    /// ASSET_SPEC §8.2 building id for a role and project level.
    static func artID(for role: SettlementRole, level: Int) -> String {
        let base: String
        switch role {
        case .lumber: base = "bld_lumbermill"
        case .hunting: base = "bld_hunterlodge"
        case .kitchen: base = "bld_cookhouse"
        case .supplies: base = "bld_supplydepot"
        case .crew: base = "bld_crewbunk"
        case .armory: base = "bld_armory"
        case .townHall: base = "bld_townhall"
        }
        return "\(base)_t\(ArtSpec.buildingTier(level: level))"
    }
}
