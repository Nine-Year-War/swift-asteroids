import Foundation
import Network

nonisolated struct PeerID: Hashable, Sendable {
    let raw = UUID()
}

nonisolated enum HostNetworkEvent: Sendable {
    case connected(PeerID)
    case message(PeerID, ClientMessage)
    case disconnected(PeerID)
}

/// Owns the TCP listener and every client connection. It doesn't know game rules: it reports
/// connections and decoded messages as an `AsyncStream`, and sends whatever it's told to.
actor HostServer {
    private var listener: NWListener?
    private var peers: [PeerID: PeerConnection] = [:]
    private var events: AsyncStream<HostNetworkEvent>.Continuation?
    private let queue = DispatchQueue(label: "asteroids.host.network")

    func start(port: UInt16) async throws -> AsyncStream<HostNetworkEvent> {
        guard listener == nil else { throw NetworkError.alreadyRunning }
        guard port > 0, let endpointPort = NWEndpoint.Port(rawValue: port) else { throw NetworkError.invalidPort }

        let listener = try NWListener(using: NetworkConfiguration.tcpParameters(), on: endpointPort)
        let (stream, continuation) = AsyncStream.makeStream(of: HostNetworkEvent.self, bufferingPolicy: .unbounded)
        listener.newConnectionHandler = { [weak self] connection in
            Task { await self?.accept(connection) }
        }

        do {
            try await withCheckedThrowingContinuation { (checked: CheckedContinuation<Void, any Error>) in
                let gate = OneShotContinuation(checked)
                listener.stateUpdateHandler = { [weak self] state in
                    switch state {
                    case .ready:
                        gate.resume(with: .success(()))
                    case .failed(let error):
                        gate.resume(with: .failure(error))
                        Task { await self?.stop() }
                    case .cancelled:
                        gate.resume(with: .failure(NetworkError.closed))
                    default:
                        break
                    }
                }
                listener.start(queue: queue)
            }
        } catch {
            listener.cancel()
            continuation.finish()
            throw error
        }

        self.listener = listener
        self.events = continuation
        return stream
    }

    func send(_ message: ServerMessage, to targets: some Collection<PeerID>) {
        guard !targets.isEmpty, let payload = try? MessageCodec.encode(message) else { return }
        for target in targets {
            peers[target]?.send(payload)
        }
    }

    /// Drops a peer. If `finalMessage` is given, it's delivered before the socket closes.
    func disconnect(_ peer: PeerID, finalMessage: ServerMessage? = nil) {
        guard let link = peers.removeValue(forKey: peer) else { return }
        if let finalMessage, let payload = try? MessageCodec.encode(finalMessage) {
            link.sendThenClose(payload)
        } else {
            link.close()
        }
    }

    func stop() {
        let farewell = try? MessageCodec.encode(ServerMessage.hostClosing)
        for link in peers.values {
            if let farewell { link.sendThenClose(farewell) } else { link.close() }
        }
        peers.removeAll()
        listener?.cancel()
        listener = nil
        events?.finish()
        events = nil
    }

    private func accept(_ connection: NWConnection) async {
        guard events != nil else {
            connection.cancel()
            return
        }
        let peer = PeerID()
        let link = PeerConnection(connection: connection, queue: queue)
        peers[peer] = link
        events?.yield(.connected(peer))

        // Decode on a separate task so slow or malformed input never blocks the server actor.
        Task { [weak self] in
            for await frame in link.frames {
                guard let message = try? MessageCodec.decode(ClientMessage.self, from: frame) else { continue }
                await self?.deliver(.message(peer, message))
            }
            await self?.peerClosed(peer)
        }

        do {
            try await link.start()
        } catch {
            link.close()
        }
    }

    private func deliver(_ event: HostNetworkEvent) {
        events?.yield(event)
    }

    private func peerClosed(_ peer: PeerID) {
        guard peers.removeValue(forKey: peer) != nil else { return }
        events?.yield(.disconnected(peer))
    }
}
