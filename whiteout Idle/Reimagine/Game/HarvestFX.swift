// Presentation only. Inventory and payouts are committed by the game.
import AVFoundation
import RealityKit
import UIKit
import simd

@MainActor
final class HarvestFX {
    private enum Path { case cargo, beam, deposit }
    private struct Flight {
        let node: Entity
        let path: Path
        let start: V3
        let end: V3
        let arc: Float
        let duration: Float
        let angle: Float
        var age: Float
    }
    private var flights: [Flight] = []
    private var notes: [(delay: Float, index: Int, impact: Bool)] = []
    private var players: [Int: AVAudioPlayer] = [:]
    private var streak = 0
    private var remaining: Float = 0
    private let tap = UIImpactFeedbackGenerator(style: .soft)

    private static let coin: ModelEntity? = {
        let b = MeshBuilder()
        b.cyl(radius: 0.163, height: 0.052, at: 0, 0, 0, segments: 18, color: solid(Pal.c(0xFFAC10)))
        b.cyl(radius: 0.136, height: 0.061, at: 0, 0, 0, segments: 18, color: solid(Pal.c(0xFFEE76)))
        b.cyl(radius: 0.074, height: 0.069, at: 0, 0, 0, segments: 4, color: solid(Pal.c(0xED8706)))
        return b.rkModel()
    }()

    func pickup(at p: V2, count: Int, kind: RKCarryStack.Kind = .wood,
                camp: RKCamp, cargo: RKCarryStack? = nil) {
        guard count > 0 else { return }
        let reduced = UIAccessibility.isReduceMotionEnabled
        if !reduced {
            let start = V3(p.x, camp.height(p.x, p.y) + 1.1, p.y)
            let extra = cargo?.receive(kind, count: count, from: start, in: camp.root) ?? count
            for i in 0..<min(extra, 4) {
                guard let node = RKCarryStack.model(kind) else { break }
                launch(node, in: camp, path: .cargo, start: start, end: .zero, arc: 0.93,
                       duration: 0.36, angle: 0.25, delay: Float(i) * 0.055)
            }
        }
        if remaining <= 0 { streak = 0 }
        for i in 0..<min(count, 3) {
            enqueue(streak, after: (reduced ? 0 : 0.31) + Float(i) * 0.074, impact: i == 0)
            streak = min(6, streak + 1)
        }
        remaining = 3.5
    }

    /// The wallet supplies the visual feedback. Keep the sale chime here.
    func sale() {
        remaining = 0
        for i in 0..<3 { enqueue(4 + i, after: 0.16 + Float(i) * 0.08, impact: i == 2) }
    }

    /// A short stream from the Chief’s hand into the brass slot. Both ends
    /// are in world space, so the camera can orbit during a payment.
    static let depositDuration: Float = 0.36
    static let coinSpacing: Float = 0.085

    func deposit(from feet: V3, to slot: V3, count: Int, camp: RKCamp) {
        enqueue(3, after: Self.depositDuration, impact: true)
        guard !UIAccessibility.isReduceMotionEnabled, let coin = Self.coin else { return }
        let toward = simd_normalize(V3(slot.x - feet.x, 0, slot.z - feet.z))
        let hand = feet + V3(0, 1.25, 0) + toward * 0.37
        for i in 0..<min(3, count) {
            launch(coin.clone(recursive: false), in: camp, path: .deposit, start: hand, end: slot,
                   arc: 0.53, duration: Self.depositDuration, angle: 0.35, delay: Float(i) * Self.coinSpacing)
        }
    }

    private static let bill: ModelEntity? = {
        let b = MeshBuilder()
        b.box(0.5, 0.11, 0.34, r: 0.02, at: 0, 0, 0, color: solid(Pal.c(0x75E49E)))
        b.box(0.13, 0.12, 0.35, r: 0.014, at: 0, 0, 0, color: solid(Pal.c(0xFFF1A3)))
        return b.rkModel()
    }()

    /// Quiet cash from a worker to a till pile: tills fill often, so no chime.
    func cash(from start: V3, to end: V3, camp: RKCamp) {
        guard !UIAccessibility.isReduceMotionEnabled, let bill = Self.bill else { return }
        for i in 0..<3 {
            launch(bill.clone(recursive: false), in: camp, path: .deposit, start: start, end: end,
                   arc: 0.7, duration: 0.45, angle: Float(i) * 0.3, delay: Float(i) * 0.08)
        }
    }

    func assemble(at p: V2, camp: RKCamp) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let center = V3(p.x, camp.height(p.x, p.y), p.y)
        for i in 0..<8 {
            guard let beam = RKCarryStack.model(.wood) else { break }
            let angle = Float(i % 4) * .pi / 2
            let side = V3(sin(angle), 0, cos(angle))
            let start = center + side * 2.3 + V3(0, 0.16, 0)
            let end = center + side * 0.64 + V3(0, 0.4 + 0.23 * Float(i), 0)
            launch(beam, in: camp, path: .beam, start: start, end: end, arc: 0.54,
                   duration: 0.31, angle: angle, delay: Float(i) * 0.038)
        }
    }

    private func launch(_ node: Entity, in camp: RKCamp, path: Path, start: V3,
                        end: V3, arc: Float, duration: Float, angle: Float, delay: Float) {
        guard flights.count < 48 else { return }
        node.isEnabled = false
        camp.root.addChild(node)
        flights.append(.init(node: node, path: path, start: start, end: end, arc: arc,
                             duration: duration, angle: angle, age: -delay))
    }

    func tick(_ dt: Float, chief: V2, camp: RKCamp) {
        if remaining > 0 { remaining -= dt }
        for i in notes.indices.reversed() {
            notes[i].delay -= dt
            guard notes[i].delay <= 0 else { continue }
            let note = notes.remove(at: i)
            if note.impact && !UserDefaults.standard.bool(forKey: "reimagine.muteHaptics") {
                tap.impactOccurred(intensity: 0.5)
            }
            if RKSound.shared.enabled && UIApplication.shared.applicationState == .active {
                chime(note.index)
            }
        }
        for i in flights.indices.reversed() {
            flights[i].age += dt
            let f = flights[i]
            guard f.age >= 0 else { continue }
            let t = f.age / f.duration
            if t >= 1 {
                f.node.removeFromParent()
                flights.remove(at: i)
                continue
            }
            var end = f.end
            if f.path == .cargo { end = V3(chief.x, camp.height(chief.x, chief.y) + 3.8, chief.y) }
            let position = f.start + (end - f.start) * t + V3(0, 4 * f.arc * t * (1 - t), 0)
            let yaw = simd_quatf(angle: f.angle, axis: V3(0, 1, 0))
            let spin: Float = f.path == .deposit ? 0.55 + t * 1.1 : (1 - t) * 0.72
            let rotation = yaw * simd_quatf(angle: spin, axis: V3(1, 0, 0))
            let size = min(1, (1 - t) * 5) * min(1, 0.38 + t * 5) * (f.path == .deposit ? 1.26 : 1)
            f.node.transform = Transform(scale: V3(repeating: size), rotation: rotation, translation: position)
            f.node.isEnabled = true
        }
    }

    private func enqueue(_ index: Int, after delay: Float, impact: Bool) {
        guard notes.count < 10 else { return }
        notes.append((delay, index, impact))
    }

    // A short pentatonic bell. The ambient audio session is owned by RKSound.
    private func chime(_ index: Int) {
        if players[index] == nil {
            let hz = [523.25, 587.33, 659.26, 783.99, 880, 1046.5, 1174.66][index]
            var wave = Data()
            func word(_ n: UInt32) {
                var value = n.littleEndian
                withUnsafeBytes(of: &value) { wave.append(contentsOf: $0) }
            }
            let samples = 4410
            wave.append(contentsOf: "RIFF".utf8)
            word(UInt32(36 + samples * 2))
            wave.append(contentsOf: "WAVEfmt ".utf8)
            word(16)
            word(0x00010001) // PCM, mono
            word(22050)
            word(44100)
            word(0x00100002) // 2 bytes, 16 bits
            wave.append(contentsOf: "data".utf8)
            word(UInt32(samples * 2))
            for i in 0..<samples {
                let t = Double(i) / 22050
                let phase = t * hz * 2 * Double.pi
                let decay = min(1, t * 300) * exp(-29 * t)
                var sample = Int16(24000 * decay * (sin(phase) + 0.18 * sin(phase * 2.01))).littleEndian
                withUnsafeBytes(of: &sample) { wave.append(contentsOf: $0) }
            }
            players[index] = try? AVAudioPlayer(data: wave)
        }
        guard let player = players[index] else { return }
        player.volume = 0.16
        player.currentTime = 0
        player.play()
    }
}
