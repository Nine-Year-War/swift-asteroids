import Foundation

// Central gameplay constants. Keeping them in one place makes balancing a data change instead of a
// code hunt. Values the host can change at runtime live in `GameRules`; these values are fixed.

nonisolated enum ShipTuning {
    static let radius = 14.0
    static let maxHealth = 100.0
    static let turnRate = 4.4              // radians per second
    static let thrust = 340.0              // world units per second², before the host multiplier
    static let maxSpeed = 460.0
    static let drag = 0.45                 // exponential velocity decay per second
    static let fireCooldown = 0.18
    static let maxBullets = 6
    static let respawnDelay = 2.0
    static let invulnerability = 3.0
    static let hyperspaceCooldown = 1.5
    static let hyperspaceMishapChance = 0.1
    static let hyperspaceMishapDamage = 30.0
    static let extraLifeEvery = 10_000
    static let maxLives = 9
}

nonisolated enum BulletTuning {
    static let radius = 2.5
    static let speed = 560.0
    static let lifetime = 0.95
    static let saucerSpeed = 380.0
    static let saucerLifetime = 1.4
    static let saucerDamage = 20.0
}

nonisolated enum VolatileTuning {
    /// Distance from the asteroid's edge at which a ship arms the fuse.
    static let triggerDistance = 110.0
    static let fuse = 0.75
    static let blastRadius = 120.0
    static let blastDamage = 35.0
    /// Angle between the forward fragment and each side fragment.
    static let fragmentSpread = Double.pi / 5
    static let fragmentSpeedBoost = 1.6
}

nonisolated enum SaucerTuning {
    static let collisionDamage = 40.0
    static let maxSimultaneous = 1
}

nonisolated enum LevelTuning {
    static let bannerDuration = 2.5
    static let waveRefillDelay = 1.5
    static let safeSpawnDistance = 220.0
    static let levelStartInvulnerability = 2.0
}

nonisolated enum HealingTuning {
    static let radius = 180.0
    /// A ship is healed by at most this many nearby allies at once.
    static let maxStackingAllies = 3
}
