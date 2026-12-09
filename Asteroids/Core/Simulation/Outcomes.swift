import Foundation

// Small, reusable state transitions that several systems share.

nonisolated enum ShipDamage {
    /// Deducts health from a vulnerable ship. Death itself is handled later by `ShipStatusSystem`.
    static func apply(_ amount: Double, to id: PlayerID, in state: GameState) -> GameState {
        guard amount > 0,
              let index = state.ships.firstIndex(where: { $0.id == id }),
              state.ships[index].isVulnerable else { return state }
        var next = state
        next.ships[index].health = max(0, next.ships[index].health - amount)
        next.events.append(.shipDamaged(id, amount: amount))
        return next
    }
}

nonisolated enum ScoreKeeping {
    static func award(_ points: Int, to player: PlayerID?, in state: GameState) -> GameState {
        guard let player, points > 0 else { return state }
        var next = state
        next.teamScore += points
        if let index = next.ships.firstIndex(where: { $0.id == player }) {
            next.ships[index].score += points
        }
        return next
    }
}

nonisolated enum AsteroidBreakup {
    /// Resolves an asteroid that was already removed from the field. It awards score, then either
    /// splits the asteroid or detonates it if it's volatile.
    static func destroy(_ asteroid: Asteroid, creditedTo player: PlayerID?, in state: GameState) -> GameState {
        var next = ScoreKeeping.award(asteroid.size.score, to: player, in: state)
        switch asteroid.kind {
        case .volatile:
            return Detonation.detonate(asteroid, in: next)
        case .normal:
            next.events.append(.explosion(at: asteroid.position, radius: asteroid.radius, kind: .asteroid))
            return AsteroidFactory.splitting(asteroid, in: next)
        }
    }
}

nonisolated enum SaucerBreakup {
    static func destroy(_ saucer: Saucer, creditedTo player: PlayerID?, in state: GameState) -> GameState {
        var next = ScoreKeeping.award(saucer.size.score, to: player, in: state)
        next.events.append(.explosion(at: saucer.position, radius: saucer.radius * 2, kind: .saucer))
        return next
    }
}

nonisolated enum WaveSpawner {
    /// Spawns a randomised wave of large asteroids away from every ship.
    static func spawnWave(_ state: GameState) -> GameState {
        var next = state
        let count = LevelProgression.asteroidCount(level: next.level, playerCount: max(1, next.ships.count))
        let volatileChance = LevelProgression.volatileChance(level: next.level)
        let anchors = safeAnchors(in: next)

        for _ in 0..<count {
            let position = safePosition(avoiding: anchors, rng: &next.rng)
            let roll = Double.random(in: 0..<1, using: &next.rng)
            let kind: AsteroidKind = roll < volatileChance ? .volatile : .normal
            let asteroid = AsteroidFactory.random(size: .large, kind: kind, at: position, in: &next)
            next.asteroids.append(asteroid)
        }
        return next
    }

    /// Moves to the next level. Leftover rocks crumble (no score) and a new random field spawns.
    static func advanceLevel(_ state: GameState) -> GameState {
        var next = state
        next.level += 1
        next.events.append(.levelAdvanced(to: next.level))
        next.events += next.asteroids.map { .explosion(at: $0.position, radius: $0.radius, kind: .asteroid) }
        next.asteroids.removeAll()
        next.bullets.removeAll()
        next.levelBannerTimer = LevelTuning.bannerDuration
        next.waveRefillTimer = nil
        next.ships = next.ships.map { ship in
            var updated = ship
            if updated.isAlive {
                updated.invulnerability = max(updated.invulnerability, LevelTuning.levelStartInvulnerability)
            }
            return updated
        }
        return spawnWave(next)
    }

    private static func safeAnchors(in state: GameState) -> [Vector2] {
        let anchors: [Vector2] = state.ships.compactMap { ship in
            switch ship.status {
            case .alive: ship.position
            case .respawning: PlayerRoster.spawnPoint(for: ship.id)
            case .eliminated: nil
            }
        }
        return anchors.isEmpty ? [World.center] : anchors
    }

    private static func safePosition(avoiding anchors: [Vector2], rng: inout SeededRandom) -> Vector2 {
        let minimum = LevelTuning.safeSpawnDistance * LevelTuning.safeSpawnDistance
        var candidate = World.center
        for _ in 0..<32 {
            candidate = Vector2(
                Double.random(in: 0..<World.size.x, using: &rng),
                Double.random(in: 0..<World.size.y, using: &rng)
            )
            if anchors.allSatisfy({ World.distanceSquared($0, candidate) >= minimum }) {
                return candidate
            }
        }
        return candidate
    }
}
