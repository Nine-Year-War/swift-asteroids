import Foundation

/// Resolves all contacts for one step:
/// - bullets vs asteroids, saucers (player bullets only) and ships (saucer bullets only)
/// - ships vs asteroids and saucers (the ship takes damage; the rammer gets the points)
/// - saucers vs asteroids (both destroyed, no score)
/// Players can't hurt each other.
nonisolated enum CollisionSystem {
    static func run(_ state: GameState, _ context: StepContext) -> GameState {
        resolveSaucerAsteroidContacts(resolveShipContacts(resolveBullets(state)))
    }

    private static func resolveBullets(_ state: GameState) -> GameState {
        var spentBullets = Set<EntityID>()
        var asteroidHits: [(asteroid: Asteroid, shooter: PlayerID?)] = []
        var saucerHits: [(saucer: Saucer, shooter: PlayerID?)] = []
        var shipHits: [PlayerID] = []
        var hitAsteroidIDs = Set<EntityID>()
        var hitSaucerIDs = Set<EntityID>()

        for bullet in state.bullets {
            let shooter = bullet.owner.playerID

            if let asteroid = state.asteroids.first(where: {
                !hitAsteroidIDs.contains($0.id)
                    && World.overlaps(bullet.position, radius: BulletTuning.radius, $0.position, radius: $0.radius)
            }) {
                spentBullets.insert(bullet.id)
                hitAsteroidIDs.insert(asteroid.id)
                asteroidHits.append((asteroid, shooter))
                continue
            }

            if shooter != nil, let saucer = state.saucers.first(where: {
                !hitSaucerIDs.contains($0.id)
                    && World.overlaps(bullet.position, radius: BulletTuning.radius, $0.position, radius: $0.radius)
            }) {
                spentBullets.insert(bullet.id)
                hitSaucerIDs.insert(saucer.id)
                saucerHits.append((saucer, shooter))
                continue
            }

            if shooter == nil, let ship = state.ships.first(where: {
                $0.isVulnerable
                    && World.overlaps(bullet.position, radius: BulletTuning.radius, $0.position, radius: ShipTuning.radius)
            }) {
                spentBullets.insert(bullet.id)
                shipHits.append(ship.id)
            }
        }

        guard !spentBullets.isEmpty else { return state }

        var next = state
        next.bullets.removeAll { spentBullets.contains($0.id) }
        next.asteroids.removeAll { hitAsteroidIDs.contains($0.id) }
        next.saucers.removeAll { hitSaucerIDs.contains($0.id) }
        next = asteroidHits.reduce(next) { AsteroidBreakup.destroy($1.asteroid, creditedTo: $1.shooter, in: $0) }
        next = saucerHits.reduce(next) { SaucerBreakup.destroy($1.saucer, creditedTo: $1.shooter, in: $0) }
        next = shipHits.reduce(next) { partial, id in
            var damaged = ShipDamage.apply(BulletTuning.saucerDamage, to: id, in: partial)
            if let ship = damaged.ship(id) {
                damaged.events.append(.explosion(at: ship.position, radius: 8, kind: .spark))
            }
            return damaged
        }
        return next
    }

    private static func resolveShipContacts(_ state: GameState) -> GameState {
        state.ships.reduce(state) { current, original in
            // Re-read the ship: earlier contacts this step may have changed it.
            guard let ship = current.ship(original.id), ship.isVulnerable else { return current }
            var next = current

            if let asteroid = next.asteroids.first(where: {
                World.overlaps(ship.position, radius: ShipTuning.radius * 0.85, $0.position, radius: $0.radius * 0.9)
            }) {
                next.asteroids.removeAll { $0.id == asteroid.id }
                next = ShipDamage.apply(asteroid.size.collisionDamage, to: ship.id, in: next)
                next = AsteroidBreakup.destroy(asteroid, creditedTo: ship.id, in: next)
            }

            if let saucer = next.saucers.first(where: {
                World.overlaps(ship.position, radius: ShipTuning.radius, $0.position, radius: $0.radius)
            }) {
                next.saucers.removeAll { $0.id == saucer.id }
                next = ShipDamage.apply(SaucerTuning.collisionDamage, to: ship.id, in: next)
                next = SaucerBreakup.destroy(saucer, creditedTo: ship.id, in: next)
            }
            return next
        }
    }

    private static func resolveSaucerAsteroidContacts(_ state: GameState) -> GameState {
        state.saucers.reduce(state) { current, saucer in
            guard let asteroid = current.asteroids.first(where: {
                World.overlaps(saucer.position, radius: saucer.radius, $0.position, radius: $0.radius)
            }) else { return current }
            var next = current
            next.saucers.removeAll { $0.id == saucer.id }
            next.asteroids.removeAll { $0.id == asteroid.id }
            next = SaucerBreakup.destroy(saucer, creditedTo: nil, in: next)
            return AsteroidBreakup.destroy(asteroid, creditedTo: nil, in: next)
        }
    }
}
