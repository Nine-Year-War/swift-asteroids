import Foundation
import Network

/// Joins a remote host. The client never simulates: it sends its controls and shows the host's
/// snapshots, which the UI extrapolates between updates.
actor ClientGameDriver: GameDriver {
    nonisolated let capabilities = DriverCapabilities(canPause: false, canRestart: false, isNetworked: true)
    private static let connectTimeout = Duration.seconds(8)

    private let host: String
    private let port: UInt16
    private var connection: PeerConnection?
    private var receiveTask: Task<Void, Never>?
    private var continuation: AsyncStream<DriverUpdate>.Continuation?

    init(host: String, port: UInt16) {
        self.host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        self.port = port
    }

    func start() async -> AsyncStream<DriverUpdate> {
        let (stream, continuation) = AsyncStream.makeStream(of: DriverUpdate.self, bufferingPolicy: .bufferingNewest(16))
        self.continuation = continuation
        continuation.yield(.status("Connecting to \(host):\(port)…"))

        guard !host.isEmpty, port > 0, let endpointPort = NWEndpoint.Port(rawValue: port) else {
            end("Invalid host address or port.")
            return stream
        }

        let link = PeerConnection(
            connection: NWConnection(host: NWEndpoint.Host(host), port: endpointPort, using: NetworkConfiguration.tcpParameters()),
            queue: DispatchQueue(label: "asteroids.client.network")
        )
        connection = link

        // Close the connection if the handshake takes too long; `start()` then throws.
        let timeout = Task {
            try? await Task.sleep(for: Self.connectTimeout)
            if !Task.isCancelled { link.close() }
        }
        do {
            try await link.start()
            timeout.cancel()
        } catch {
            timeout.cancel()
            link.close()
            let detail = (error as? NetworkError) == .closed ? "No response from host." : error.localizedDescription
            end("Couldn't connect to \(host):\(port). \(detail)")
            return stream
        }

        send(.hello(version: NetworkProtocol.version))
        receiveTask = Task { await self.receive(from: link) }
        return stream
    }

    func send(_ input: PlayerInput) async {
        send(.input(input))
    }

    func setPaused(_ paused: Bool) async {}

    func restart() async {}

    func stop() async {
        if let connection, let goodbye = try? MessageCodec.encode(ClientMessage.goodbye) {
            connection.sendThenClose(goodbye)
        }
        receiveTask?.cancel()
        receiveTask = nil
        connection = nil
        continuation?.finish()
        continuation = nil
    }

    private func receive(from link: PeerConnection) async {
        for await frame in link.frames {
            guard let message = try? MessageCodec.decode(ServerMessage.self, from: frame) else { continue }
            switch message {
            case .welcome(let playerID, _):
                continuation?.yield(.assignedPlayer(playerID))
                continuation?.yield(.status("Connected to \(host):\(port)"))
            case .snapshot(let state):
                continuation?.yield(.frame(state))
            case .ping(let nonce):
                send(.pong(nonce: nonce))
            case .rejected(let reason):
                end("The host turned down the connection: \(reason)")
                return
            case .kicked(let reason):
                end("You were removed from the game. \(reason)")
                return
            case .hostClosing:
                end("The host ended the game.")
                return
            }
        }
        end("Lost connection to the host.")
    }

    private func send(_ message: ClientMessage) {
        guard let connection, let payload = try? MessageCodec.encode(message) else { return }
        connection.send(payload)
    }

    private func end(_ reason: String) {
        guard let continuation else { return }
        continuation.yield(.ended(reason: reason))
        continuation.finish()
        self.continuation = nil
        connection?.close()
    }
}
