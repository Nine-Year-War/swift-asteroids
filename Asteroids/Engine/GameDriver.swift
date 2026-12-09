import Foundation

/// What the UI receives from a running game, whatever the game mode.
nonisolated enum DriverUpdate: Sendable {
    case frame(GameState)
    case assignedPlayer(PlayerID)
    /// A status line that stays on screen (e.g. the host's address).
    case status(String)
    /// A short-lived message (e.g. "Player 3 joined").
    case notice(String)
    /// The session is over and won't send any more frames.
    case ended(reason: String)
}

nonisolated struct DriverCapabilities: Sendable {
    let canPause: Bool
    let canRestart: Bool
    let isNetworked: Bool
}

/// The UI talks to every game mode through this protocol, so it doesn't care whether the simulation
/// runs locally, is hosted for others, or is remote. To add a mode (such as a replay viewer or
/// split-screen), add a new driver.
nonisolated protocol GameDriver: Sendable {
    var capabilities: DriverCapabilities { get }
    func start() async -> AsyncStream<DriverUpdate>
    func send(_ input: PlayerInput) async
    func setPaused(_ paused: Bool) async
    func restart() async
    func stop() async
}

/// How a game is launched from the menus.
nonisolated enum GameLaunch: Sendable {
    case singlePlayer
    case host(rules: GameRules, port: UInt16)
    case join(host: String, port: UInt16)

    func makeDriver() -> any GameDriver {
        switch self {
        case .singlePlayer: LocalGameDriver()
        case .host(let rules, let port): HostGameDriver(rules: rules, port: port)
        case .join(let host, let port): ClientGameDriver(host: host, port: port)
        }
    }
}
