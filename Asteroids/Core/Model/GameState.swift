import Foundation

nonisolated enum GamePhase: String, Codable, Sendable {
    case playing, gameOver
}

/// The complete, serialisable state of one game. The host's copy is authoritative and gets sent
/// to clients as snapshots.
nonisolated struct GameState: Codable, Sendable, Equatable {
    var tick: UInt64 = 0
    var rules: GameRules
    var phase: GamePhase = .playing
    var level = 1
    /// Every point the team has earned. It drives level progression and doesn't drop when a player leaves.
    var teamScore = 0
    var ships: [Ship] = []
    var asteroids: [Asteroid] = []
    var bullets: [Bullet] = []
    var saucers: [Saucer] = []
    var saucerSpawnTimer = 20.0
    var waveRefillTimer: Double?
    var levelBannerTimer = LevelTuning.bannerDuration
    var nextEntityID: EntityID = 1
    var rng: SeededRandom
    /// Events emitted by the most recent step only.
    var events: [GameEvent] = []

    /// Combined speed scale for newly spawned asteroids: host setting × gentle level ramp.
    var asteroidSpeedScale: Double {
        rules.asteroidSpeedMultiplier * LevelProgression.speedMultiplier(level: level)
    }

    func ship(_ id: PlayerID) -> Ship? {
        ships.first { $0.id == id }
    }

    mutating func makeID() -> EntityID {
        defer { nextEntityID &+= 1 }
        return nextEntityID
    }

    /// Builds a fresh game with the given players and a randomised first wave.
    static func newGame(rules: GameRules, seed: UInt64, players: [PlayerSlot]) -> GameState {
        let empty = GameState(rules: rules, rng: SeededRandom(seed: seed))
        var state = players.reduce(empty) { PlayerRoster.adding($1, to: $0) }
        state.events.removeAll()
        return WaveSpawner.spawnWave(state)
    }
}
