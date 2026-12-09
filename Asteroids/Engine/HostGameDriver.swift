import Foundation

/// Runs the authoritative simulation on this machine, plays as player 0, and serves remote players:
/// - it relays every frame to the local UI and sends a snapshot to clients every
///   `NetworkProtocol.snapshotInterval` ticks, with the events in between;
/// - it enforces the player limit and the host's maximum ping;
/// - remote inputs go straight into the session.
actor HostGameDriver: GameDriver {
    nonisolated let capabilities = DriverCapabilities(canPause: false, canRestart: true, isNetworked: true)
    private static let hostPlayerID: PlayerID = 0

    private let rules: GameRules
    private let port: UInt16
    private let session: GameSession
    private let server = HostServer()

    private var players: [PeerID: PlayerID] = [:]
    private var monitors: [PeerID: LatencyMonitor] = [:]
    private var nextPlayerID: PlayerID = 1
    private var nextNonce: UInt64 = 1
    private var tasks: [Task<Void, Never>] = []
    private var continuation: AsyncStream<DriverUpdate>.Continuation?

    init(rules: GameRules, port: UInt16) {
        self.rules = rules
        self.port = port
        self.session = GameSession(rules: rules)
    }

    func start() async -> AsyncStream<DriverUpdate> {
        let (stream, continuation) = AsyncStream.makeStream(of: DriverUpdate.self, bufferingPolicy: .bufferingNewest(16))
        self.continuation = continuation

        let networkEvents: AsyncStream<HostNetworkEvent>
        do {
            networkEvents = try await server.start(port: port)
        } catch {
            continuation.yield(.ended(reason: "Couldn't host on port \(port): \(error.localizedDescription)"))
            continuation.finish()
            return stream
        }

        continuation.yield(.assignedPlayer(Self.hostPlayerID))
        let addresses = NetworkAddress.localIPv4Addresses()
        let addressList = addresses.isEmpty ? "this machine" : addresses.joined(separator: " / ")
        continuation.yield(.status("Hosting on \(addressList) : \(port)"))

        await session.addPlayer(Self.hostPlayerID, name: "Host")
        let frames = await session.frames()
        await session.start()

        tasks = [
            Task { await self.relay(frames) },
            Task { await self.handle(networkEvents) },
            Task { await self.monitorLatency() },
        ]
        return stream
    }

    func send(_ input: PlayerInput) async {
        await session.setInput(input, for: Self.hostPlayerID)
    }

    /// The host can't pause a shared game; the menu is only an overlay.
    func setPaused(_ paused: Bool) async {}

    func restart() async {
        await session.restart()
        continuation?.yield(.notice("New game started"))
    }

    func stop() async {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        await server.stop()
        await session.stop()
        players.removeAll()
        monitors.removeAll()
        continuation?.finish()
        continuation = nil
    }

    // MARK: - Frame relay

    private func relay(_ frames: AsyncStream<GameState>) async {
        var pendingEvents: [GameEvent] = []
        var ticksSinceSnapshot = 0
        for await frame in frames {
            continuation?.yield(.frame(frame))

            pendingEvents += frame.events
            ticksSinceSnapshot += 1
            guard ticksSinceSnapshot >= NetworkProtocol.snapshotInterval, !players.isEmpty else { continue }

            var snapshot = frame
            snapshot.events = pendingEvents
            pendingEvents.removeAll()
            ticksSinceSnapshot = 0
            await server.send(.snapshot(snapshot), to: Array(players.keys))
        }
    }

    // MARK: - Client lifecycle

    private func handle(_ events: AsyncStream<HostNetworkEvent>) async {
        for await event in events {
            switch event {
            case .connected:
                break // Nothing to do until the client says hello.
            case .message(let peer, let message):
                await handle(message, from: peer)
            case .disconnected(let peer):
                await removePeer(peer)
            }
        }
    }

    private func handle(_ message: ClientMessage, from peer: PeerID) async {
        switch message {
        case .hello(let version):
            guard players[peer] == nil else { return }
            guard version == NetworkProtocol.version else {
                await server.disconnect(peer, finalMessage: .rejected(reason: "Game version mismatch."))
                return
            }
            // The host counts as one of the players.
            guard players.count + 1 < rules.maxPlayers else {
                await server.disconnect(peer, finalMessage: .rejected(reason: "The game is full (\(rules.maxPlayers) players)."))
                return
            }
            let id = nextPlayerID
            nextPlayerID += 1
            players[peer] = id
            monitors[peer] = LatencyMonitor(limitMilliseconds: rules.maxPingMilliseconds)
            await session.addPlayer(id, name: "Player \(id + 1)")
            await server.send(.welcome(playerID: id, rules: rules), to: [peer])
            continuation?.yield(.notice("Player \(id + 1) joined"))

        case .input(let input):
            guard let id = players[peer] else { return }
            await session.setInput(input, for: id)

        case .pong(let nonce):
            guard let id = players[peer], let monitor = monitors[peer] else { return }
            let updated = monitor.receivingPong(nonce: nonce, at: .now)
            monitors[peer] = updated
            await session.setLatency(updated.lastRoundTripMilliseconds, for: id)

        case .goodbye:
            await removePeer(peer)
            await server.disconnect(peer)
        }
    }

    private func removePeer(_ peer: PeerID) async {
        monitors[peer] = nil
        guard let id = players.removeValue(forKey: peer) else { return }
        await session.removePlayer(id)
        continuation?.yield(.notice("Player \(id + 1) left"))
    }

    // MARK: - Latency enforcement

    private func monitorLatency() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }

            // Update every monitor before awaiting anything, so a reentrant disconnect can't bring
            // back a peer that has just been removed.
            let now = ContinuousClock.now
            var pings: [(PeerID, UInt64)] = []
            var kicks: [PeerID] = []
            for (peer, monitor) in monitors {
                let nonce = nextNonce
                nextNonce += 1
                let updated = monitor.sendingPing(nonce: nonce, at: now)
                monitors[peer] = updated
                if updated.shouldDisconnect {
                    kicks.append(peer)
                } else {
                    pings.append((peer, nonce))
                }
            }

            for peer in kicks {
                let reason = "Your ping exceeded the host's limit of \(rules.maxPingMilliseconds) ms."
                await removePeer(peer)
                await server.disconnect(peer, finalMessage: .kicked(reason: reason))
            }
            for (peer, nonce) in pings {
                await server.send(.ping(nonce: nonce), to: [peer])
            }
        }
    }
}
