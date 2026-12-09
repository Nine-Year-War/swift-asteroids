import Foundation

/// Volatile asteroid detonations. Fragments always leave in the same pattern: one straight along the
/// asteroid's direction of travel and one on each side at ±`fragmentSpread`. Players can learn it and
/// dodge, and the renderer can preview it.
nonisolated enum Detonation {
    static func fragmentHeadings(for velocity: Vector2) -> [Double] {
        let heading = velocity.lengthSquared > 0.0001 ? velocity.angle : 0
        let spread = VolatileTuning.fragmentSpread
        return [heading - spread, heading, heading + spread]
    }

    static func fragmentSpeed(parent: Asteroid, childSize: AsteroidSize, speedScale: Double) -> Double {
        max(parent.velocity.length * VolatileTuning.fragmentSpeedBoost,
            childSize.baseSpeedRange.lowerBound * speedScale * 1.2)
    }

    /// Detonates an asteroid that has already been removed from the field. It spawns the fragments
    /// and damages every vulnerable ship in the blast radius, less so further from the centre.
    static func detonate(_ asteroid: Asteroid, in state: GameState) -> GameState {
        var next = state
        next.events.append(.explosion(at: asteroid.position, radius: VolatileTuning.blastRadius, kind: .detonation))

        if let childSize = asteroid.size.smaller {
            let speed = fragmentSpeed(parent: asteroid, childSize: childSize, speedScale: next.asteroidSpeedScale)
            for heading in fragmentHeadings(for: asteroid.velocity) {
                let direction = Vector2.unit(angle: heading)
                let spin = Double.random(in: -2...2, using: &next.rng)
                let seed = next.rng.next()
                next.asteroids.append(Asteroid(
                    id: next.makeID(),
                    position: World.wrap(asteroid.position + direction * (asteroid.radius * 0.6)),
                    velocity: direction * speed,
                    rotation: asteroid.rotation,
                    spin: spin,
                    size: childSize,
                    kind: .normal,
                    shapeSeed: seed
                ))
            }
        }

        return next.ships.reduce(next) { partial, ship in
            let distance = World.delta(from: asteroid.position, to: ship.position).length
            guard distance <= VolatileTuning.blastRadius else { return partial }
            let falloff = 1 - 0.5 * (distance / VolatileTuning.blastRadius)
            return ShipDamage.apply(VolatileTuning.blastDamage * falloff, to: ship.id, in: partial)
        }
    }
}
