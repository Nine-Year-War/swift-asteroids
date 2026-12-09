import Foundation

/// Per-step inputs shared by every system.
nonisolated struct StepContext: Sendable {
    let dt: Double
    let inputs: [PlayerID: PlayerInput]
}

/// A system is a pure transformation of the game state for one step.
typealias GameSystem = @Sendable (GameState, StepContext) -> GameState

/// The functional core of the game: `step` maps (state, inputs, dt) to a new state with no side effects.
/// To add a feature (power-ups, new enemies, ...), write a `GameSystem` and insert it into `pipeline`.
nonisolated enum Simulation {
    static let fixedTimeStep = 1.0 / 60.0

    /// Order matters: timers → controls → spawning → movement → interactions → consequences.
    static let pipeline: [GameSystem] = [
        TimerSystem.run,
        ShipControlSystem.run,
        WeaponSystem.run,
        SaucerSystem.run,
        KinematicsSystem.run,
        VolatileAsteroidSystem.run,
        CollisionSystem.run,
        HealingSystem.run,
        ShipStatusSystem.run,
        LevelSystem.run,
        GameOverSystem.run,
    ]

    static func step(
        _ state: GameState,
        inputs: [PlayerID: PlayerInput],
        dt: Double = fixedTimeStep
    ) -> GameState {
        var start = state
        start.events.removeAll()
        guard start.phase == .playing else { return start }
        start.tick &+= 1
        let context = StepContext(dt: dt, inputs: inputs)
        return pipeline.reduce(start) { partial, system in system(partial, context) }
    }
}

/// Pure motion integration. The simulation uses it each step, and clients use it to extrapolate
/// smoothly between network snapshots.
nonisolated enum Kinematics {
    static func advance(_ state: GameState, by dt: Double) -> GameState {
        guard dt > 0 else { return state }
        var next = state
        next.ships = state.ships.map { ship in
            guard ship.isAlive else { return ship }
            var moved = ship
            moved.position = World.wrap(ship.position + ship.velocity * dt)
            return moved
        }
        next.asteroids = state.asteroids.map { asteroid in
            var moved = asteroid
            moved.position = World.wrap(asteroid.position + asteroid.velocity * dt)
            moved.rotation += asteroid.spin * dt
            return moved
        }
        next.bullets = state.bullets.map { bullet in
            var moved = bullet
            moved.position = World.wrap(bullet.position + bullet.velocity * dt)
            return moved
        }
        next.saucers = state.saucers.map { saucer in
            var moved = saucer
            moved.position = World.wrap(saucer.position + saucer.velocity * dt)
            return moved
        }
        return next
    }
}
