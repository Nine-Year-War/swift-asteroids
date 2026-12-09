import Foundation

nonisolated enum ExplosionKind: String, Codable, Sendable {
    case asteroid, ship, saucer, detonation, hyperspace, spark
}

/// Things that happened during a step. The simulation ignores events once they're emitted; the
/// presentation layer uses them for one-off effects such as particles, and in the future, sound.
nonisolated enum GameEvent: Codable, Sendable, Equatable {
    case explosion(at: Vector2, radius: Double, kind: ExplosionKind)
    case shipDamaged(PlayerID, amount: Double)
    case shipDestroyed(PlayerID)
    case extraLife(PlayerID)
    case levelAdvanced(to: Int)
    case playerJoined(PlayerID)
    case playerLeft(PlayerID)
    case gameOver
}
