import Foundation

/// Moves everything and expires bullets.
nonisolated enum KinematicsSystem {
    static func run(_ state: GameState, _ context: StepContext) -> GameState {
        var next = Kinematics.advance(state, by: context.dt)
        next.bullets = next.bullets.compactMap { bullet in
            var aged = bullet
            aged.remaining -= context.dt
            return aged.remaining > 0 ? aged : nil
        }
        return next
    }
}

/// Arms volatile asteroids when a ship flies too close, then detonates them when the fuse runs out.
/// (Shooting a volatile asteroid sets it off at once; see `CollisionSystem`.)
nonisolated enum VolatileAsteroidSystem {
    static func run(_ state: GameState, _ context: StepContext) -> GameState {
        let shipPositions = state.ships.filter(\.isAlive).map(\.position)
        var detonating: [Asteroid] = []

        let remaining: [Asteroid] = state.asteroids.compactMap { asteroid in
            guard asteroid.kind == .volatile else { return asteroid }
            var updated = asteroid
            if let fuse = asteroid.fuse {
                let left = fuse - context.dt
                guard left > 0 else {
                    detonating.append(asteroid)
                    return nil
                }
                updated.fuse = left
            } else {
                let reach = asteroid.radius + VolatileTuning.triggerDistance
                if shipPositions.contains(where: { World.distanceSquared($0, asteroid.position) <= reach * reach }) {
                    updated.fuse = VolatileTuning.fuse
                }
            }
            return updated
        }

        var next = state
        next.asteroids = remaining
        return detonating.reduce(next) { Detonation.detonate($1, in: $0) }
    }
}

/// Classic flying saucers: they spawn on a timer, cross the screen once with random course changes,
/// and shoot. Large ones shoot randomly; small ones aim at the nearest ship.
nonisolated enum SaucerSystem {
    static func run(_ state: GameState, _ context: StepContext) -> GameState {
        let dt = context.dt
        var next = spawnIfNeeded(state, dt: dt)
        var survivors: [Saucer] = []

        for original in next.saucers {
            var saucer = original
            saucer.distanceTravelled += abs(saucer.velocity.x) * dt
            guard saucer.distanceTravelled < World.size.x else { continue }

            saucer.courseChangeTimer -= dt
            if saucer.courseChangeTimer <= 0 {
                let lanes: [Double] = [-1, 0, 1]
                let vertical = lanes.randomElement(using: &next.rng) ?? 0
                saucer.velocity.y = vertical * saucer.size.speed * 0.6
                saucer.courseChangeTimer = Double.random(in: 1.0...2.5, using: &next.rng)
            }

            saucer.fireCooldown -= dt
            if saucer.fireCooldown <= 0 {
                saucer.fireCooldown = saucer.size.fireInterval
                let angle = aim(from: saucer, in: &next)
                let direction = Vector2.unit(angle: angle)
                let bullet = Bullet(
                    id: next.makeID(),
                    owner: .saucer,
                    position: World.wrap(saucer.position + direction * (saucer.radius + 4)),
                    velocity: direction * BulletTuning.saucerSpeed,
                    remaining: BulletTuning.saucerLifetime
                )
                next.bullets.append(bullet)
            }
            survivors.append(saucer)
        }
        next.saucers = survivors
        return next
    }

    private static func aim(from saucer: Saucer, in state: inout GameState) -> Double {
        let randomAngle = Double.random(in: 0..<(2 * .pi), using: &state.rng)
        guard saucer.size == .small else { return randomAngle }
        let targets = state.ships.filter(\.isAlive).map { World.delta(from: saucer.position, to: $0.position) }
        guard let nearest = targets.min(by: { $0.lengthSquared < $1.lengthSquared }) else { return randomAngle }
        let error = LevelProgression.saucerAimError(level: state.level)
        return nearest.angle + Double.random(in: -error...error, using: &state.rng)
    }

    private static func spawnIfNeeded(_ state: GameState, dt: Double) -> GameState {
        guard state.saucers.count < SaucerTuning.maxSimultaneous,
              state.ships.contains(where: \.isAlive) else { return state }
        var next = state
        next.saucerSpawnTimer -= dt
        guard next.saucerSpawnTimer <= 0 else { return next }

        let jitter = Double.random(in: 0.8...1.2, using: &next.rng)
        next.saucerSpawnTimer = LevelProgression.saucerInterval(level: next.level) * jitter
        let sizeRoll = Double.random(in: 0..<1, using: &next.rng)
        let size: SaucerSize = sizeRoll < LevelProgression.smallSaucerChance(level: next.level) ? .small : .large
        let fromLeft = Bool.random(using: &next.rng)
        let y = Double.random(in: 0.15...0.85, using: &next.rng) * World.size.y

        let saucer = Saucer(
            id: next.makeID(),
            size: size,
            position: Vector2(fromLeft ? 0 : World.size.x - 0.001, y),
            velocity: Vector2((fromLeft ? 1 : -1) * size.speed, 0),
            fireCooldown: size.fireInterval,
            courseChangeTimer: 1.5
        )
        next.saucers.append(saucer)
        return next
    }
}

/// Advances the level when team score reaches the next threshold, and refills a cleared field so
/// players can keep scoring towards it.
nonisolated enum LevelSystem {
    static func run(_ state: GameState, _ context: StepContext) -> GameState {
        if state.teamScore >= LevelProgression.cumulativeScore(throughLevel: state.level) {
            return WaveSpawner.advanceLevel(state)
        }
        var next = state
        guard next.asteroids.isEmpty else {
            next.waveRefillTimer = nil
            return next
        }
        let remaining = (next.waveRefillTimer ?? LevelTuning.waveRefillDelay) - context.dt
        guard remaining <= 0 else {
            next.waveRefillTimer = remaining
            return next
        }
        next.waveRefillTimer = nil
        return WaveSpawner.spawnWave(next)
    }
}
