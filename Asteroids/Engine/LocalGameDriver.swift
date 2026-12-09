import Foundation

/// Single player: a local session with nothing networked.
actor LocalGameDriver: GameDriver {
    nonisolated let capabilities = DriverCapabilities(canPause: true, canRestart: true, isNetworked: false)
    private static let playerID: PlayerID = 0

    private let session = GameSession(rules: .singlePlayer)
    private var relay: Task<Void, Never>?
    private var continuation: AsyncStream<DriverUpdate>.Continuation?

    func start() async -> AsyncStream<DriverUpdate> {
        let (stream, continuation) = AsyncStream.makeStream(of: DriverUpdate.self, bufferingPolicy: .bufferingNewest(16))
        self.continuation = continuation
        continuation.yield(.assignedPlayer(Self.playerID))

        await session.addPlayer(Self.playerID, name: "Player 1")
        let frames = await session.frames()
        await session.start()
        relay = Task {
            for await frame in frames {
                continuation.yield(.frame(frame))
            }
        }
        return stream
    }

    func send(_ input: PlayerInput) async {
        await session.setInput(input, for: Self.playerID)
    }

    func setPaused(_ paused: Bool) async {
        await session.setPaused(paused)
    }

    func restart() async {
        await session.restart()
    }

    func stop() async {
        relay?.cancel()
        relay = nil
        await session.stop()
        continuation?.finish()
        continuation = nil
    }
}
