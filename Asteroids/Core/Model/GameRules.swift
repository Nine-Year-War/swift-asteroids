import Foundation

/// How asteroid headings are visualised. Chosen by the host and applied to every player.
nonisolated enum DirectionIndicatorStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case off, arrow, chevron, trail

    var id: Self { self }

    var displayName: String {
        switch self {
        case .off: "Off"
        case .arrow: "Arrow"
        case .chevron: "Chevron"
        case .trail: "Trail"
        }
    }
}

/// Passive regeneration for ships flying close to each other.
nonisolated enum GroupHealing: String, Codable, CaseIterable, Identifiable, Sendable {
    case off, low, medium, high

    var id: Self { self }

    var displayName: String {
        switch self {
        case .off: "Off"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }

    /// Health restored per second, per nearby ally.
    var healthPerSecond: Double {
        switch self {
        case .off: 0
        case .low: 2
        case .medium: 4
        case .high: 7
        }
    }
}

/// Session-wide rules. The host picks them before starting and sends them to every client.
nonisolated struct GameRules: Codable, Sendable, Equatable {
    var maxPlayers = 4
    var maxPingMilliseconds = 200
    var asteroidSpeedMultiplier = 1.0
    var directionIndicator: DirectionIndicatorStyle = .off
    var playerAccelerationMultiplier = 1.0
    var groupHealing: GroupHealing = .medium
    var startingLives = 3

    static let playerRange = 2...8
    static let pingRange = 50.0...500.0
    static let multiplierRange = 0.5...2.0

    static let singlePlayer = GameRules(maxPlayers: 1, groupHealing: .off)
}
