import Foundation

nonisolated enum ParticleStyle: Sendable {
    case debris, spark, fire, warp
}

/// A purely cosmetic particle. Its position is a function of time, so the field never needs
/// per-frame updates; the renderer works it out at draw time.
nonisolated struct Particle: Sendable {
    let origin: Vector2
    let velocity: Vector2
    let birth: Date
    let lifetime: Double
    let style: ParticleStyle

    func age(at time: Date) -> Double {
        time.timeIntervalSince(birth)
    }

    func position(at time: Date) -> Vector2 {
        let t = min(max(age(at: time), 0), lifetime)
        // Ease out: particles slow as they fade.
        return World.wrap(origin + velocity * (t * (1 - 0.5 * t / lifetime)))
    }

    func opacity(at time: Date) -> Double {
        max(0, 1 - age(at: time) / lifetime)
    }
}

/// An immutable set of particles, turned into a new set as game events arrive.
nonisolated struct ParticleField: Sendable {
    static let capacity = 800
    private(set) var particles: [Particle] = []

    func pruned(at time: Date) -> ParticleField {
        var next = self
        next.particles.removeAll { $0.age(at: time) >= $0.lifetime }
        return next
    }

    func spawning(for events: [GameEvent], at time: Date) -> ParticleField {
        var rng = SystemRandomNumberGenerator()
        let fresh = events.flatMap { Self.particles(for: $0, at: time, using: &rng) }
        guard !fresh.isEmpty else { return self }
        var next = self
        next.particles.append(contentsOf: fresh)
        if next.particles.count > Self.capacity {
            next.particles.removeFirst(next.particles.count - Self.capacity)
        }
        return next
    }

    private static func particles(
        for event: GameEvent,
        at time: Date,
        using rng: inout SystemRandomNumberGenerator
    ) -> [Particle] {
        guard case .explosion(let origin, let radius, let kind) = event else { return [] }

        let (count, speeds, lifetimes, style): (Int, ClosedRange<Double>, ClosedRange<Double>, ParticleStyle) = switch kind {
        case .asteroid: (Int(6 + radius / 4), 40...140, 0.4...0.9, .debris)
        case .ship: (28, 60...220, 0.8...1.6, .fire)
        case .saucer: (22, 60...200, 0.6...1.2, .fire)
        case .detonation: (40, 120...320, 0.5...1.1, .fire)
        case .hyperspace: (14, 30...110, 0.3...0.6, .warp)
        case .spark: (6, 40...120, 0.15...0.35, .spark)
        }

        return (0..<count).map { _ in
            Particle(
                origin: origin,
                velocity: Vector2.unit(angle: Double.random(in: 0..<(2 * .pi), using: &rng)) * Double.random(in: speeds, using: &rng),
                birth: time,
                lifetime: Double.random(in: lifetimes, using: &rng),
                style: style
            )
        }
    }
}
