import Foundation

typealias EntityID = UInt32
typealias PlayerID = Int

// MARK: - Asteroids

nonisolated enum AsteroidSize: Int, Codable, CaseIterable, Sendable {
    case small = 1, medium = 2, large = 3

    var radius: Double {
        switch self {
        case .large: 46
        case .medium: 26
        case .small: 13
        }
    }

    /// Classic arcade scoring: smaller rocks are worth more.
    var score: Int {
        switch self {
        case .large: 20
        case .medium: 50
        case .small: 100
        }
    }

    /// Damage dealt to a ship that rams this asteroid.
    var collisionDamage: Double {
        switch self {
        case .large: 40
        case .medium: 25
        case .small: 12
        }
    }

    var baseSpeedRange: ClosedRange<Double> {
        switch self {
        case .large: 30...70
        case .medium: 55...110
        case .small: 80...150
        }
    }

    var smaller: AsteroidSize? {
        AsteroidSize(rawValue: rawValue - 1)
    }
}

nonisolated enum AsteroidKind: String, Codable, Sendable {
    case normal
    /// Arms when a ship gets close, then detonates and throws fragments forward in a fixed pattern.
    case volatile
}

nonisolated struct Asteroid: Identifiable, Codable, Sendable, Equatable {
    let id: EntityID
    var position: Vector2
    var velocity: Vector2
    var rotation: Double
    var spin: Double
    let size: AsteroidSize
    let kind: AsteroidKind
    /// Seed for the outline so every peer draws the same jagged shape without sending vertices.
    let shapeSeed: UInt64
    /// Seconds until detonation once a volatile asteroid is armed; `nil` while dormant.
    var fuse: Double?

    var radius: Double { size.radius }
}

// MARK: - Ships

nonisolated enum ShipStatus: Codable, Sendable, Equatable {
    case alive
    case respawning(remaining: Double)
    case eliminated
}

nonisolated struct Ship: Identifiable, Codable, Sendable, Equatable {
    let id: PlayerID
    var name: String
    var position: Vector2
    var velocity: Vector2 = .zero
    var heading: Double = -.pi / 2
    var health: Double = ShipTuning.maxHealth
    var lives: Int
    var score: Int = 0
    var status: ShipStatus = .alive
    var invulnerability: Double = ShipTuning.invulnerability
    var fireCooldown: Double = 0
    var hyperspaceCooldown: Double = 0
    var isThrusting = false
    var nextExtraLifeScore = ShipTuning.extraLifeEvery
    /// Round-trip time measured by the host; `nil` for the host itself and single player.
    var latencyMilliseconds: Int?

    var isAlive: Bool { status == .alive }
    var isVulnerable: Bool { isAlive && invulnerability <= 0 }
}

// MARK: - Projectiles

nonisolated enum BulletOwner: Codable, Sendable, Equatable {
    case player(PlayerID)
    case saucer

    var playerID: PlayerID? {
        if case .player(let id) = self { id } else { nil }
    }
}

nonisolated struct Bullet: Identifiable, Codable, Sendable, Equatable {
    let id: EntityID
    let owner: BulletOwner
    var position: Vector2
    var velocity: Vector2
    var remaining: Double
}

// MARK: - Saucers

nonisolated enum SaucerSize: String, Codable, Sendable {
    /// Big, slow and shoots randomly.
    case large
    /// Small, fast and aims at the nearest ship.
    case small

    var radius: Double { self == .large ? 20 : 12 }
    var score: Int { self == .large ? 200 : 1000 }
    var speed: Double { self == .large ? 120 : 170 }
    var fireInterval: Double { self == .large ? 1.3 : 1.0 }
}

nonisolated struct Saucer: Identifiable, Codable, Sendable, Equatable {
    let id: EntityID
    let size: SaucerSize
    var position: Vector2
    var velocity: Vector2
    var fireCooldown: Double
    var courseChangeTimer: Double
    /// Saucers cross the screen once, then leave.
    var distanceTravelled: Double = 0

    var radius: Double { size.radius }
}

/// Identifies a participant when building or rebuilding a game.
nonisolated struct PlayerSlot: Sendable, Equatable {
    let id: PlayerID
    let name: String
}
