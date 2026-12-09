import Foundation

/// The authoritative owner of a running game. A fixed-step loop on `ContinuousClock` repeatedly calls
/// the pure `Simulation.step` and publishes each new state to subscribers. Actor isolation makes
/// the state safe to touch from the UI, network and timer tasks without locks.
actor GameSession {
    private var state: GameState
    private var inputs: [PlayerID: PlayerInput] = [:]
    private var subscribers: [UUID: AsyncStream<GameState>.Continuation] = [:]
    private var loopTask: Task<Void, Never>?
    private var isPaused = false

    init(rules: GameRules) {
        state = GameState.newGame(rules: rules, seed: UInt64.random(in: .min ... .max), players: [])
    }

    /// A stream of every simulated frame. Slow consumers drop older frames instead of building a backlog.
    func frames() -> AsyncStream<GameState> {
        let (stream, continuation) = AsyncStream.makeStream(of: GameState.self, bufferingPolicy: .bufferingNewest(8))
        let id = UUID()
        subscribers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeSubscriber(id) }
        }
        continuation.yield(state)
        return stream
    }

    func start() {
        guard loopTask == nil else { return }
        loopTask = Task { [weak self] in
            let clock = ContinuousClock()
            let interval = Duration.seconds(Simulation.fixedTimeStep)
            var deadline = clock.now
            while !Task.isCancelled {
                guard let session = self else { return }
                await session.tick()
                deadline = deadline.advanced(by: interval)
                // If we fall far behind (e.g. the machine slept), resync instead of fast-forwarding.
                if clock.now - deadline > .milliseconds(250) {
                    deadline = clock.now
                }
                try? await clock.sleep(until: deadline, tolerance: .milliseconds(1))
            }
        }
    }

    func stop() {
        loopTask?.cancel()
        loopTask = nil
        subscribers.values.forEach { $0.finish() }
        subscribers.removeAll()
    }

    func setInput(_ input: PlayerInput, for player: PlayerID) {
        inputs[player] = input
    }

    func addPlayer(_ id: PlayerID, name: String) {
        state = PlayerRoster.adding(PlayerSlot(id: id, name: name), to: state)
    }

    func removePlayer(_ id: PlayerID) {
        inputs[id] = nil
        state = PlayerRoster.removing(id, from: state)
    }

    func setLatency(_ milliseconds: Int?, for id: PlayerID) {
        state = PlayerRoster.settingLatency(milliseconds, for: id, in: state)
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
    }

    /// Starts a new game with the same players and rules.
    func restart() {
        let players = state.ships.map { PlayerSlot(id: $0.id, name: $0.name) }
        state = GameState.newGame(rules: state.rules, seed: UInt64.random(in: .min ... .max), players: players)
        isPaused = false
    }

    private func tick() {
        guard !isPaused else { return }
        state = Simulation.step(state, inputs: inputs)
        for subscriber in subscribers.values {
            subscriber.yield(state)
        }
    }

    private func removeSubscriber(_ id: UUID) {
        subscribers[id] = nil
    }
}
