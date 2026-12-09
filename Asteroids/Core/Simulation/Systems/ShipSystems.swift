import Foundation

/// Counts down cooldowns and invulnerability, and brings respawning ships back.
nonisolated enum TimerSystem {
    static func run(_ state: GameState, _ context: StepContext) -> GameState {
        let dt = context.dt
        var next = state
        next.ships = state.ships.map { ship in
            var updated = ship
            updated.fireCooldown = max(0, ship.fireCooldown - dt)
            updated.hyperspaceCooldown = max(0, ship.hyperspaceCooldown - dt)
            updated.invulnerability = max(0, ship.invulnerability - dt)
            if case .respawning(let remaining) = ship.status {
                if remaining - dt <= 0 {
                    updated = respawned(updated)
                } else {
                    updated.status = .respawning(remaining: remaining - dt)
                }
            }
            return updated
        }
        next.levelBannerTimer = max(0, state.levelBannerTimer - dt)
        return next
    }

    static func respawned(_ ship: Ship) -> Ship {
        var fresh = ship
        fresh.status = .alive
        fresh.position = PlayerRoster.spawnPoint(for: ship.id)
        fresh.velocity = .zero
        fresh.heading = -.pi / 2
        fresh.health = ShipTuning.maxHealth
        fresh.invulnerability = ShipTuning.invulnerability
        fresh.isThrusting = false
        return fresh
    }
}

/// Handles rotation, thrust with inertia and drag, and the risky hyperspace jump.
nonisolated enum ShipControlSystem {
    static func run(_ state: GameState, _ context: StepContext) -> GameState {
        let dt = context.dt
        let acceleration = ShipTuning.thrust * state.rules.playerAccelerationMultiplier
        // Higher acceleration settings also raise top speed a little so the setting is noticeable.
        let topSpeed = ShipTuning.maxSpeed * max(1, state.rules.playerAccelerationMultiplier.squareRoot())
        var next = state

        for index in next.ships.indices {
            var ship = next.ships[index]
            guard ship.isAlive else {
                next.ships[index].isThrusting = false
                continue
            }
            let input = context.inputs[ship.id] ?? []

            let turn = (input.contains(.rotateRight) ? 1.0 : 0) - (input.contains(.rotateLeft) ? 1.0 : 0)
            ship.heading += turn * ShipTuning.turnRate * dt
            ship.isThrusting = input.contains(.thrust)
            if ship.isThrusting {
                ship.velocity += Vector2.unit(angle: ship.heading) * (acceleration * dt)
            }
            ship.velocity = (ship.velocity * exp(-ShipTuning.drag * dt)).clampedLength(max: topSpeed)

            if input.contains(.hyperspace), ship.hyperspaceCooldown <= 0 {
                let destination = Vector2(
                    Double.random(in: 0..<World.size.x, using: &next.rng),
                    Double.random(in: 0..<World.size.y, using: &next.rng)
                )
                next.events.append(.explosion(at: ship.position, radius: 18, kind: .hyperspace))
                next.events.append(.explosion(at: destination, radius: 18, kind: .hyperspace))
                ship.position = destination
                ship.velocity = .zero
                ship.hyperspaceCooldown = ShipTuning.hyperspaceCooldown

                // The classic risk: sometimes the jump goes wrong.
                let roll = Double.random(in: 0..<1, using: &next.rng)
                if roll < ShipTuning.hyperspaceMishapChance, ship.invulnerability <= 0 {
                    ship.health = max(0, ship.health - ShipTuning.hyperspaceMishapDamage)
                    next.events.append(.shipDamaged(ship.id, amount: ShipTuning.hyperspaceMishapDamage))
                }
            }
            next.ships[index] = ship
        }
        return next
    }
}

/// Fires player bullets, limited by a cooldown and a per-ship cap on bullets in flight.
nonisolated enum WeaponSystem {
    static func run(_ state: GameState, _ context: StepContext) -> GameState {
        var next = state
        for index in next.ships.indices {
            let ship = next.ships[index]
            guard ship.isAlive,
                  ship.fireCooldown <= 0,
                  (context.inputs[ship.id] ?? []).contains(.fire) else { continue }
            let inFlight = next.bullets.reduce(0) { $1.owner == .player(ship.id) ? $0 + 1 : $0 }
            guard inFlight < ShipTuning.maxBullets else { continue }

            let direction = Vector2.unit(angle: ship.heading)
            let bullet = Bullet(
                id: next.makeID(),
                owner: .player(ship.id),
                position: World.wrap(ship.position + direction * ShipTuning.radius),
                velocity: direction * BulletTuning.speed + ship.velocity,
                remaining: BulletTuning.lifetime
            )
            next.bullets.append(bullet)
            next.ships[index].fireCooldown = ShipTuning.fireCooldown
        }
        return next
    }
}

/// Group healing: a living ship regenerates while allies are close by.
nonisolated enum HealingSystem {
    static func run(_ state: GameState, _ context: StepContext) -> GameState {
        let rate = state.rules.groupHealing.healthPerSecond
        let alive = state.ships.filter(\.isAlive)
        guard rate > 0, alive.count > 1 else { return state }
        let reach = HealingTuning.radius * HealingTuning.radius

        var next = state
        next.ships = state.ships.map { ship in
            guard ship.isAlive, ship.health < ShipTuning.maxHealth else { return ship }
            let allies = alive.filter { $0.id != ship.id && World.distanceSquared($0.position, ship.position) <= reach }.count
            guard allies > 0 else { return ship }
            var healed = ship
            let amount = rate * Double(min(allies, HealingTuning.maxStackingAllies)) * context.dt
            healed.health = min(ShipTuning.maxHealth, ship.health + amount)
            return healed
        }
        return next
    }
}

/// Turns zero health into a lost life and awards extra lives at score milestones.
nonisolated enum ShipStatusSystem {
    static func run(_ state: GameState, _ context: StepContext) -> GameState {
        var events: [GameEvent] = []
        let ships = state.ships.map { ship in
            var updated = ship
            while updated.status != .eliminated, updated.score >= updated.nextExtraLifeScore {
                updated.nextExtraLifeScore += ShipTuning.extraLifeEvery
                if updated.lives < ShipTuning.maxLives {
                    updated.lives += 1
                    events.append(.extraLife(updated.id))
                }
            }
            guard updated.isAlive, updated.health <= 0 else { return updated }

            updated.lives -= 1
            updated.health = 0
            updated.velocity = .zero
            updated.isThrusting = false
            updated.status = updated.lives > 0 ? .respawning(remaining: ShipTuning.respawnDelay) : .eliminated
            events.append(.explosion(at: updated.position, radius: 30, kind: .ship))
            events.append(.shipDestroyed(updated.id))
            return updated
        }
        var next = state
        next.ships = ships
        next.events += events
        return next
    }
}

/// Ends the game once every ship has run out of lives.
nonisolated enum GameOverSystem {
    static func run(_ state: GameState, _ context: StepContext) -> GameState {
        guard !state.ships.isEmpty,
              state.ships.allSatisfy({ $0.status == .eliminated }) else { return state }
        var next = state
        next.phase = .gameOver
        next.events.append(.gameOver)
        return next
    }
}
