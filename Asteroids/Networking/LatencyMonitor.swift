import Foundation

/// Tracks one client's round-trip time against the host's maximum ping. A pure value type: the
/// host replaces it with each ping or pong, so it's easy to test.
nonisolated struct LatencyMonitor: Sendable {
    let limitMilliseconds: Int
    /// Consecutive slow or unanswered pings before the client is removed.
    var strikesAllowed = 5

    private(set) var outstandingNonce: UInt64?
    private(set) var outstandingSentAt: ContinuousClock.Instant?
    private(set) var lastRoundTripMilliseconds: Int?
    private(set) var strikes = 0

    init(limitMilliseconds: Int) {
        self.limitMilliseconds = limitMilliseconds
    }

    var shouldDisconnect: Bool { strikes >= strikesAllowed }

    func sendingPing(nonce: UInt64, at now: ContinuousClock.Instant) -> LatencyMonitor {
        var next = self
        // A previous ping still unanswered after the limit counts as a strike.
        if let sentAt = outstandingSentAt, milliseconds(from: sentAt, to: now) > limitMilliseconds {
            next.strikes += 1
        }
        next.outstandingNonce = nonce
        next.outstandingSentAt = now
        return next
    }

    func receivingPong(nonce: UInt64, at now: ContinuousClock.Instant) -> LatencyMonitor {
        guard nonce == outstandingNonce, let sentAt = outstandingSentAt else { return self }
        var next = self
        let roundTrip = milliseconds(from: sentAt, to: now)
        next.lastRoundTripMilliseconds = roundTrip
        next.outstandingNonce = nil
        next.outstandingSentAt = nil
        next.strikes = roundTrip > limitMilliseconds ? strikes + 1 : 0
        return next
    }

    private func milliseconds(from start: ContinuousClock.Instant, to end: ContinuousClock.Instant) -> Int {
        Int(((end - start) / .milliseconds(1)).rounded())
    }
}
