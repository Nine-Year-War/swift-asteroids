import Foundation

/// Deterministic SplitMix64 generator. It lives inside `GameState` so that a simulation step is a pure
/// function of (state, inputs): the same seed and inputs always produce the same game.
nonisolated struct SeededRandom: RandomNumberGenerator, Codable, Sendable, Equatable {
    private(set) var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
