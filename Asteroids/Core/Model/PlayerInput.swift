import Foundation

/// The controls a player is currently holding. A one-byte bit set, so it's cheap to send over the network.
nonisolated struct PlayerInput: OptionSet, Codable, Hashable, Sendable {
    let rawValue: UInt8

    static let rotateLeft = PlayerInput(rawValue: 1 << 0)
    static let rotateRight = PlayerInput(rawValue: 1 << 1)
    static let thrust = PlayerInput(rawValue: 1 << 2)
    static let fire = PlayerInput(rawValue: 1 << 3)
    static let hyperspace = PlayerInput(rawValue: 1 << 4)
}
