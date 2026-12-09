import Foundation

nonisolated enum NetworkProtocol {
    /// Increment when message formats change; mismatched clients are rejected.
    static let version = 1
    static let defaultPort: UInt16 = 7777
    /// The host simulates at 60 Hz and sends a snapshot every `snapshotInterval` ticks (30 Hz).
    static let snapshotInterval = 2
}

/// Messages from a client to the host.
nonisolated enum ClientMessage: Codable, Sendable {
    case hello(version: Int)
    case input(PlayerInput)
    case pong(nonce: UInt64)
    case goodbye
}

/// Messages from the host to a client.
nonisolated enum ServerMessage: Codable, Sendable {
    case welcome(playerID: PlayerID, rules: GameRules)
    case rejected(reason: String)
    case snapshot(GameState)
    case ping(nonce: UInt64)
    case kicked(reason: String)
    case hostClosing
}

/// Converts messages to and from bytes. JSON keeps messages easy to read while debugging; a binary
/// format could replace it here without touching any other code.
nonisolated enum MessageCodec {
    static func encode<Message: Encodable>(_ message: Message) throws -> Data {
        try JSONEncoder().encode(message)
    }

    static func decode<Message: Decodable>(_ type: Message.Type, from data: Data) throws -> Message {
        try JSONDecoder().decode(type, from: data)
    }
}

nonisolated enum NetworkError: LocalizedError, Sendable {
    case invalidPort
    case alreadyRunning
    case timedOut
    case closed

    var errorDescription: String? {
        switch self {
        case .invalidPort: "The port must be between 1 and 65535."
        case .alreadyRunning: "A game is already being hosted."
        case .timedOut: "The connection timed out."
        case .closed: "The connection was closed."
        }
    }
}
