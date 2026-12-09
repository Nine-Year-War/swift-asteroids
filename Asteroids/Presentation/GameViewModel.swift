import Foundation
import Observation

/// Connects a `GameDriver` to SwiftUI. It runs on the main actor, holds the latest frame for
/// rendering, and passes keyboard state to the driver through one ordered stream so presses and
/// releases can't arrive out of order.
@Observable
final class GameViewModel {
    struct Notice: Equatable {
        let text: String
        let shownAt: Date
    }

    private(set) var state: GameState?
    private(set) var localPlayerID: PlayerID?
    private(set) var statusLine: String?
    private(set) var notice: Notice?
    private(set) var endReason: String?
    private(set) var particles = ParticleField()
    private(set) var isMenuVisible = false
    let capabilities: DriverCapabilities

    @ObservationIgnored private var frameReceivedAt = Date.now
    @ObservationIgnored private var heldControls: PlayerInput = []
    @ObservationIgnored private let driver: any GameDriver
    @ObservationIgnored private let inputs = AsyncStream.makeStream(of: PlayerInput.self, bufferingPolicy: .unbounded)

    init(launch: GameLaunch) {
        driver = launch.makeDriver()
        capabilities = driver.capabilities
    }

    var localShip: Ship? {
        guard let localPlayerID else { return nil }
        return state?.ship(localPlayerID)
    }

    /// Runs the session until the driver ends or the calling task is cancelled (the view went away).
    func run() async {
        let driver = driver
        let inputStream = inputs.stream
        let forwarder = Task {
            for await input in inputStream {
                await driver.send(input)
            }
        }

        for await update in await driver.start() {
            apply(update)
        }

        forwarder.cancel()
        await driver.stop()
    }

    /// The state to draw at `date`. Motion is extrapolated since the last frame so that 30 Hz network
    /// snapshots still look smooth on high-refresh displays.
    func displayState(at date: Date) -> GameState? {
        guard let state else { return nil }
        let frozen = state.phase != .playing || (isMenuVisible && capabilities.canPause)
        guard !frozen else { return state }
        let elapsed = min(max(date.timeIntervalSince(frameReceivedAt), 0), 0.1)
        return Kinematics.advance(state, by: elapsed)
    }

    // MARK: - Intents

    func setControl(_ control: PlayerInput, active: Bool) {
        var next = heldControls
        if active {
            next.insert(control)
        } else {
            next.remove(control)
        }
        guard next != heldControls else { return }
        heldControls = next
        if !isMenuVisible {
            inputs.continuation.yield(next)
        }
    }

    func toggleMenu() {
        setMenuVisible(!isMenuVisible)
    }

    func setMenuVisible(_ visible: Bool) {
        guard visible != isMenuVisible, endReason == nil else { return }
        isMenuVisible = visible
        heldControls = []
        inputs.continuation.yield([])
        if capabilities.canPause {
            let driver = driver
            Task { await driver.setPaused(visible) }
        }
    }

    func restart() {
        isMenuVisible = false
        heldControls = []
        inputs.continuation.yield([])
        let driver = driver
        Task {
            await driver.setPaused(false)
            await driver.restart()
        }
    }

    // MARK: - Updates

    private func apply(_ update: DriverUpdate) {
        switch update {
        case .frame(let frame):
            let now = Date.now
            if state?.phase == .playing, frame.phase == .gameOver, let localPlayerID,
               let ship = frame.ship(localPlayerID) {
                HighScoreStore.record(ship.score)
            }
            particles = particles.pruned(at: now).spawning(for: frame.events, at: now)
            state = frame
            frameReceivedAt = now
        case .assignedPlayer(let id):
            localPlayerID = id
        case .status(let text):
            statusLine = text
        case .notice(let text):
            notice = Notice(text: text, shownAt: .now)
        case .ended(let reason):
            isMenuVisible = false
            endReason = reason
        }
    }
}

enum HighScoreStore {
    static let key = "asteroids.highScore"

    static func record(_ score: Int) {
        let defaults = UserDefaults.standard
        if score > defaults.integer(forKey: key) {
            defaults.set(score, forKey: key)
        }
    }
}
