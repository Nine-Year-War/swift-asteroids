import Foundation
import Network
import Synchronization

/// Resumes a checked continuation at most once, even if several callbacks race to resume it.
nonisolated final class OneShotContinuation<Value: Sendable>: Sendable {
    private let continuation: Mutex<CheckedContinuation<Value, any Error>?>

    init(_ continuation: CheckedContinuation<Value, any Error>) {
        self.continuation = Mutex(continuation)
    }

    func resume(with result: Result<Value, any Error>) {
        let pending = continuation.withLock { stored -> CheckedContinuation<Value, any Error>? in
            let taken = stored
            stored = nil
            return taken
        }
        pending?.resume(with: result)
    }
}

nonisolated enum NetworkConfiguration {
    /// TCP with Nagle's algorithm turned off, so small, frequent game messages go out immediately.
    static func tcpParameters() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 5
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.allowLocalEndpointReuse = true
        return parameters
    }
}

/// Wraps an `NWConnection` with async/await: `start()` waits until the connection is ready, and
/// `frames` is an `AsyncStream` of complete frames. Network callbacks run on a private serial queue,
/// and the only state they touch is the frame decoder, which is passed from one receive to the next.
nonisolated final class PeerConnection: Sendable {
    let frames: AsyncStream<Data>
    private let continuation: AsyncStream<Data>.Continuation
    private let connection: NWConnection
    private let queue: DispatchQueue

    init(connection: NWConnection, queue: DispatchQueue) {
        let pair = AsyncStream.makeStream(of: Data.self, bufferingPolicy: .unbounded)
        self.frames = pair.stream
        self.continuation = pair.continuation
        self.connection = connection
        self.queue = queue
    }

    /// Starts the connection and returns once it's ready, or throws if it fails or is closed first.
    func start() async throws {
        let frames = continuation
        try await withCheckedThrowingContinuation { (checked: CheckedContinuation<Void, any Error>) in
            let gate = OneShotContinuation(checked)
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    gate.resume(with: .success(()))
                case .waiting(let error):
                    // For example, connection refused. Report it instead of waiting forever.
                    gate.resume(with: .failure(error))
                case .failed(let error):
                    gate.resume(with: .failure(error))
                    frames.finish()
                case .cancelled:
                    gate.resume(with: .failure(NetworkError.closed))
                    frames.finish()
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }
        receive(using: FrameDecoder())
    }

    func send(_ payload: Data) {
        connection.send(content: FrameCodec.encode(payload), completion: .contentProcessed { _ in })
    }

    /// Sends a last message (such as a kick reason), then closes once it has been handed to the network.
    func sendThenClose(_ payload: Data) {
        connection.send(content: FrameCodec.encode(payload), completion: .contentProcessed { [self] _ in
            close()
        })
    }

    func close() {
        connection.cancel()
        continuation.finish()
    }

    private func receive(using decoder: FrameDecoder) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [self] data, _, isComplete, error in
            var decoder = decoder
            if let data, !data.isEmpty {
                do {
                    for frame in try decoder.append(data) {
                        continuation.yield(frame)
                    }
                } catch {
                    close()
                    return
                }
            }
            if isComplete || error != nil {
                close()
                return
            }
            receive(using: decoder)
        }
    }
}
