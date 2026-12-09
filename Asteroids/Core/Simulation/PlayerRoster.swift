import Foundation

/// Pure transformations for players joining and leaving a running game.
nonisolated enum PlayerRoster {
    /// Player 0 spawns at the centre; everyone else on a ring around it.
    static func spawnPoint(for id: PlayerID) -> Vector2 {
        guard id != 0 else { return World.center }
        let angle = Double(id - 1) * (2 * .pi / 7) - .pi / 2
        return World.center + Vector2.unit(angle: angle) * 80
    }

    static func adding(_ player: PlayerSlot, to state: GameState) -> GameState {
        guard state.ship(player.id) == nil else { return state }
        var next = state
        next.ships.append(Ship(
            id: player.id,
            name: player.name,
            position: spawnPoint(for: player.id),
            lives: state.rules.startingLives
        ))
        next.ships.sort { $0.id < $1.id }
        next.events.append(.playerJoined(player.id))
        return next
    }

    static func removing(_ id: PlayerID, from state: GameState) -> GameState {
        guard state.ship(id) != nil else { return state }
        var next = state
        next.ships.removeAll { $0.id == id }
        next.bullets.removeAll { $0.owner == .player(id) }
        next.events.append(.playerLeft(id))
        return next
    }

    static func settingLatency(_ milliseconds: Int?, for id: PlayerID, in state: GameState) -> GameState {
        guard let index = state.ships.firstIndex(where: { $0.id == id }) else { return state }
        var next = state
        next.ships[index].latencyMilliseconds = milliseconds
        return next
    }
}
