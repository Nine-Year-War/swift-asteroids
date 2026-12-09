import Foundation

/// Creating and breaking up asteroids.
nonisolated enum AsteroidFactory {
    static func random(
        size: AsteroidSize,
        kind: AsteroidKind,
        at position: Vector2,
        in state: inout GameState
    ) -> Asteroid {
        let angle = Double.random(in: 0..<(2 * .pi), using: &state.rng)
        let speed = Double.random(in: size.baseSpeedRange, using: &state.rng) * state.asteroidSpeedScale
        let rotation = Double.random(in: 0..<(2 * .pi), using: &state.rng)
        let spin = Double.random(in: -1.2...1.2, using: &state.rng)
        let seed = state.rng.next()
        return Asteroid(
            id: state.makeID(),
            position: position,
            velocity: .unit(angle: angle) * speed,
            rotation: rotation,
            spin: spin,
            size: size,
            kind: kind,
            shapeSeed: seed
        )
    }

    /// Classic split: a destroyed asteroid breaks into two smaller, faster ones that veer away from
    /// the parent's heading. Small asteroids just vanish.
    static func splitting(_ parent: Asteroid, in state: GameState) -> GameState {
        guard let childSize = parent.size.smaller else { return state }
        var next = state
        let parentSpeed = max(parent.velocity.length, childSize.baseSpeedRange.lowerBound)
        let heading = parent.velocity.lengthSquared > 0.0001
            ? parent.velocity.angle
            : Double.random(in: 0..<(2 * .pi), using: &next.rng)
        let speedCap = childSize.baseSpeedRange.upperBound * next.asteroidSpeedScale * 1.6

        for sign in [1.0, -1.0] {
            let deviation = sign * Double.random(in: 0.35...0.9, using: &next.rng)
            let speed = min(parentSpeed * Double.random(in: 1.15...1.5, using: &next.rng), speedCap)
            let direction = Vector2.unit(angle: heading + deviation)
            let spin = Double.random(in: -2...2, using: &next.rng)
            let seed = next.rng.next()
            next.asteroids.append(Asteroid(
                id: next.makeID(),
                position: World.wrap(parent.position + direction * (childSize.radius * 0.5)),
                velocity: direction * speed,
                rotation: parent.rotation,
                spin: spin,
                size: childSize,
                kind: .normal,
                shapeSeed: seed
            ))
        }
        return next
    }
}

/// Jagged asteroid outlines generated from a seed, so shapes match on every peer.
nonisolated enum AsteroidShape {
    static func vertices(seed: UInt64, radius: Double) -> [Vector2] {
        var rng = SeededRandom(seed: seed)
        let count = 9 + Int(rng.next() % 4)
        return (0..<count).map { index in
            let angle = Double(index) / Double(count) * 2 * .pi + Double.random(in: -0.15...0.15, using: &rng)
            let distance = radius * Double.random(in: 0.72...1.08, using: &rng)
            return Vector2.unit(angle: angle) * distance
        }
    }
}
