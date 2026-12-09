import Foundation

/// Pure formulas for difficulty. Levels advance on team score. Each level needs a bit more score than
/// the last, while asteroid density and speed rise gently and then level off.
nonisolated enum LevelProgression {
    static let baseScoreRequirement = 1_500
    static let requirementIncreasePerLevel = 400

    /// Points needed to clear `level` alone (level 1 = 1500, level 2 = 1900, ...).
    static func scoreRequired(forLevel level: Int) -> Int {
        baseScoreRequirement + requirementIncreasePerLevel * (max(level, 1) - 1)
    }

    /// Team score at which `level` is complete (sum of the per-level requirements).
    static func cumulativeScore(throughLevel level: Int) -> Int {
        guard level > 0 else { return 0 }
        return level * baseScoreRequirement + requirementIncreasePerLevel * level * (level - 1) / 2
    }

    /// Large asteroids per wave: one more every other level, capped, plus a little for extra players.
    static func asteroidCount(level: Int, playerCount: Int) -> Int {
        4 + min((max(level, 1) - 1) / 2, 4) + min(max(playerCount - 1, 0), 3)
    }

    /// +3% per level, capped at +30%.
    static func speedMultiplier(level: Int) -> Double {
        1 + min(Double(max(level, 1) - 1) * 0.03, 0.3)
    }

    static func volatileChance(level: Int) -> Double {
        min(0.12 + Double(max(level, 1) - 1) * 0.02, 0.3)
    }

    static func saucerInterval(level: Int) -> Double {
        max(12, 25 - Double(max(level, 1) - 1))
    }

    static func smallSaucerChance(level: Int) -> Double {
        min(0.15 + Double(max(level, 1) - 1) * 0.08, 0.7)
    }

    /// Aiming error (radians) for small saucers; they get more accurate over time.
    static func saucerAimError(level: Int) -> Double {
        max(0.08, 0.35 - Double(max(level, 1) - 1) * 0.03)
    }
}
