//
//  AsteroidsTests.swift
//  AsteroidsTests
//

import Foundation
import Testing
@testable import Asteroids

/// A deterministic, empty playfield with one player (or more) so tests control every entity.
private func emptyGame(players: Int = 1, rules: GameRules = GameRules()) -> GameState {
    var state = GameState.newGame(
        rules: rules,
        seed: 42,
        players: (0..<players).map { PlayerSlot(id: $0, name: "P\($0)") }
    )
    state.asteroids.removeAll()
    state.saucers.removeAll()
    state.saucerSpawnTimer = 1_000
    state.events.removeAll()
    state.ships = state.ships.map { var ship = $0; ship.invulnerability = 0; return ship }
    return state
}

private func asteroid(_ id: EntityID, size: AsteroidSize, kind: AsteroidKind = .normal,
                      at position: Vector2, velocity: Vector2 = Vector2(50, 0)) -> Asteroid {
    Asteroid(id: id, position: position, velocity: velocity, rotation: 0, spin: 0,
             size: size, kind: kind, shapeSeed: UInt64(id))
}

struct SimulationTests {
    @Test func shootingALargeAsteroidSplitsItAndAwardsScore() {
        var state = emptyGame()
        state.nextEntityID = 100
        state.asteroids = [asteroid(1, size: .large, at: Vector2(300, 300))]
        state.bullets = [Bullet(id: 2, owner: .player(0), position: Vector2(300, 300), velocity: .zero, remaining: 1)]

        let next = Simulation.step(state, inputs: [:])

        #expect(next.asteroids.count == 2)
        #expect(next.asteroids.allSatisfy { $0.size == .medium })
        #expect(next.bullets.isEmpty)
        #expect(next.teamScore == AsteroidSize.large.score)
        #expect(next.ship(0)?.score == AsteroidSize.large.score)
    }

    @Test func volatileFragmentsFollowAPredictableForwardPattern() {
        var state = emptyGame()
        state.ships[0].position = Vector2(1500, 900) // well away from the blast
        let parent = asteroid(1, size: .large, kind: .volatile, at: Vector2(400, 400), velocity: Vector2(60, 0))

        let next = Detonation.detonate(parent, in: state)

        let headings = next.asteroids.map(\.velocity.angle).sorted()
        let expected = Detonation.fragmentHeadings(for: parent.velocity).sorted()
        #expect(next.asteroids.count == 3)
        #expect(next.asteroids.allSatisfy { $0.size == .medium && $0.kind == .normal })
        for (actual, wanted) in zip(headings, expected) {
            #expect(abs(actual - wanted) < 0.0001)
        }
        // Forward fragment travels exactly along the parent's heading.
        #expect(expected.contains { abs($0) < 0.0001 })
    }

    @Test func volatileAsteroidArmsWhenAShipComesClose() {
        var state = emptyGame()
        state.ships[0].position = Vector2(400, 400)
        state.asteroids = [asteroid(1, size: .large, kind: .volatile, at: Vector2(400 + 46 + 60, 400), velocity: .zero)]

        let armed = VolatileAsteroidSystem.run(state, StepContext(dt: 1.0 / 60, inputs: [:]))
        #expect(armed.asteroids.first?.fuse == VolatileTuning.fuse)

        let detonated = VolatileAsteroidSystem.run(armed, StepContext(dt: VolatileTuning.fuse + 0.01, inputs: [:]))
        #expect(detonated.asteroids.count == 3)
        #expect(detonated.ship(0)!.health < ShipTuning.maxHealth)
    }

    @Test func rammingAnAsteroidCostsHealthNotAnInstantLife() {
        var state = emptyGame()
        state.ships[0].position = Vector2(500, 500)
        state.asteroids = [asteroid(1, size: .small, at: Vector2(505, 500), velocity: .zero)]

        let next = Simulation.step(state, inputs: [:])

        let ship = next.ship(0)!
        #expect(ship.health == ShipTuning.maxHealth - AsteroidSize.small.collisionDamage)
        #expect(ship.lives == state.rules.startingLives)
        #expect(ship.isAlive)
    }

    @Test func zeroHealthLosesALifeAndLastLifeEndsTheGame() {
        var state = emptyGame()
        state.ships[0].health = 0
        state.ships[0].lives = 2

        let afterFirst = ShipStatusSystem.run(state, StepContext(dt: 0.016, inputs: [:]))
        #expect(afterFirst.ship(0)?.lives == 1)
        #expect(afterFirst.ship(0)?.status == .respawning(remaining: ShipTuning.respawnDelay))

        var lastLife = state
        lastLife.ships[0].lives = 1
        let ended = Simulation.step(lastLife, inputs: [:])
        #expect(ended.ship(0)?.status == .eliminated)
        #expect(ended.phase == .gameOver)
    }

    @Test func groupHealingOnlyHealsShipsNearAllies() {
        var state = emptyGame(players: 3, rules: GameRules(groupHealing: .high))
        state.ships[0].position = Vector2(200, 200)
        state.ships[1].position = Vector2(260, 200)
        state.ships[2].position = Vector2(1200, 800)
        state.ships = state.ships.map { var ship = $0; ship.health = 50; return ship }

        let next = HealingSystem.run(state, StepContext(dt: 1, inputs: [:]))

        #expect(next.ship(0)!.health == 50 + GroupHealing.high.healthPerSecond)
        #expect(next.ship(1)!.health == 50 + GroupHealing.high.healthPerSecond)
        #expect(next.ship(2)!.health == 50)
    }

    @Test func playerAccelerationRuleScalesThrust() {
        func speedAfterThrust(multiplier: Double) -> Double {
            let state = emptyGame(rules: GameRules(playerAccelerationMultiplier: multiplier))
            let next = ShipControlSystem.run(state, StepContext(dt: 0.1, inputs: [0: .thrust]))
            return next.ship(0)!.velocity.length
        }
        #expect(speedAfterThrust(multiplier: 2) > speedAfterThrust(multiplier: 1) * 1.9)
    }

    @Test func reachingTheScoreThresholdAdvancesToAFreshRandomLevel() {
        var state = emptyGame()
        state.asteroids = [asteroid(1, size: .large, at: Vector2(100, 100))]
        state.teamScore = LevelProgression.cumulativeScore(throughLevel: 1)

        let next = LevelSystem.run(state, StepContext(dt: 0.016, inputs: [:]))

        #expect(next.level == 2)
        #expect(next.events.contains(.levelAdvanced(to: 2)))
        #expect(!next.asteroids.contains { $0.id == 1 })
        #expect(next.asteroids.count == LevelProgression.asteroidCount(level: 2, playerCount: 1))
    }

    @Test func clearedFieldRefillsWithoutChangingLevel() {
        let state = emptyGame()
        var next = state
        for _ in 0..<Int(LevelTuning.waveRefillDelay * 60) + 2 {
            next = LevelSystem.run(next, StepContext(dt: 1.0 / 60, inputs: [:]))
        }
        #expect(next.level == 1)
        #expect(!next.asteroids.isEmpty)
    }

    @Test func simulationIsDeterministicForTheSameSeedAndInputs() {
        let start = GameState.newGame(rules: GameRules(), seed: 7, players: [PlayerSlot(id: 0, name: "A")])
        let inputs: [PlayerID: PlayerInput] = [0: [.thrust, .fire, .rotateLeft]]
        let runA = (0..<300).reduce(start) { state, _ in Simulation.step(state, inputs: inputs) }
        let runB = (0..<300).reduce(start) { state, _ in Simulation.step(state, inputs: inputs) }
        #expect(runA == runB)
    }
}

struct LevelProgressionTests {
    @Test func requirementGrowsByAFixedAmountEachLevel() {
        for level in 1..<20 {
            let delta = LevelProgression.scoreRequired(forLevel: level + 1) - LevelProgression.scoreRequired(forLevel: level)
            #expect(delta == LevelProgression.requirementIncreasePerLevel)
            let cumulativeDelta = LevelProgression.cumulativeScore(throughLevel: level) - LevelProgression.cumulativeScore(throughLevel: level - 1)
            #expect(cumulativeDelta == LevelProgression.scoreRequired(forLevel: level))
        }
    }

    @Test func densityAndSpeedStayGentle() {
        #expect(LevelProgression.speedMultiplier(level: 100) <= 1.3)
        #expect(LevelProgression.asteroidCount(level: 100, playerCount: 1) <= 8)
        #expect(LevelProgression.asteroidCount(level: 2, playerCount: 1) - LevelProgression.asteroidCount(level: 1, playerCount: 1) <= 1)
    }
}

struct NetworkingTests {
    @Test func frameDecoderReassemblesSplitAndCoalescedFrames() throws {
        let first = Data("hello".utf8)
        let second = Data("asteroids!".utf8)
        let stream = FrameCodec.encode(first) + FrameCodec.encode(second)

        var decoder = FrameDecoder()
        var received: [Data] = []
        // Feed the bytes in awkward 3-byte chunks.
        var index = stream.startIndex
        while index < stream.endIndex {
            let end = min(index + 3, stream.endIndex)
            received += try decoder.append(Data(stream[index..<end]))
            index = end
        }
        #expect(received == [first, second])
    }

    @Test func snapshotsRoundTripThroughTheCodec() throws {
        let state = GameState.newGame(rules: GameRules(directionIndicator: .chevron), seed: 3,
                                      players: [PlayerSlot(id: 0, name: "Host"), PlayerSlot(id: 1, name: "Guest")])
        let data = try MessageCodec.encode(ServerMessage.snapshot(state))
        let decoded = try MessageCodec.decode(ServerMessage.self, from: data)
        guard case .snapshot(let restored) = decoded else {
            Issue.record("Expected a snapshot")
            return
        }
        #expect(restored == state)
    }

    @Test func latencyMonitorDisconnectsAfterRepeatedSlowPings() {
        let start = ContinuousClock.now
        var monitor = LatencyMonitor(limitMilliseconds: 100)
        for round in 0..<5 {
            let sent = start.advanced(by: .seconds(round))
            monitor = monitor.sendingPing(nonce: UInt64(round), at: sent)
            monitor = monitor.receivingPong(nonce: UInt64(round), at: sent.advanced(by: .milliseconds(250)))
        }
        #expect(monitor.lastRoundTripMilliseconds == 250)
        #expect(monitor.shouldDisconnect)

        let recovered = monitor
            .sendingPing(nonce: 99, at: start.advanced(by: .seconds(10)))
            .receivingPong(nonce: 99, at: start.advanced(by: .seconds(10)).advanced(by: .milliseconds(20)))
        #expect(!recovered.shouldDisconnect)
    }
}
