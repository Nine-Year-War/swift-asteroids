import SwiftUI

/// The in-game screen: a `Canvas` redrawn every display frame, a HUD, and overlays for the menu,
/// game over and disconnects.
struct GameScreen: View {
    @Environment(AppRouter.self) private var router
    let model: GameViewModel
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack {
            TimelineView(.animation) { timeline in
                let frame = model.displayState(at: timeline.date).map {
                    GameRenderer.Frame(state: $0, particles: model.particles, localPlayerID: model.localPlayerID, time: timeline.date)
                }
                Canvas { context, size in
                    if let frame {
                        GameRenderer.draw(frame, in: &context, size: size)
                    } else {
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
                    }
                }
            }
            .ignoresSafeArea()

            if let state = model.state {
                HUDView(state: state, localShip: model.localShip, statusLine: model.statusLine, notice: model.notice)
            }

            overlay
        }
        .foregroundStyle(.white)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(phases: [.down, .up]) { press in
            if press.key == .escape {
                if press.phase == .down { model.toggleMenu() }
                return .handled
            }
            guard let control = KeyboardControls.control(for: press) else { return .ignored }
            model.setControl(control, active: press.phase == .down)
            return .handled
        }
        .onAppear { isFocused = true }
        .task { await model.run() }
    }

    @ViewBuilder
    private var overlay: some View {
        if let reason = model.endReason {
            OverlayPanel(title: "DISCONNECTED", message: reason) {
                Button("‹ Back") { router.back() }
                Button("Main Menu") { router.returnToMainMenu() }
            }
        } else if model.state == nil {
            OverlayPanel(title: "CONNECTING", message: model.statusLine ?? "Starting…") {
                Button("Cancel") { router.back() }
            }
        } else if let state = model.state, state.phase == .gameOver {
            GameOverPanel(state: state, localPlayerID: model.localPlayerID, canRestart: model.capabilities.canRestart) {
                model.restart()
            } onExit: {
                router.returnToMainMenu()
            }
        } else if model.isMenuVisible {
            OverlayPanel(
                title: model.capabilities.canPause ? "PAUSED" : "MENU",
                message: model.capabilities.isNetworked ? "The game keeps running while this menu is open." : nil
            ) {
                Button("Resume") { model.setMenuVisible(false) }
                if model.capabilities.canRestart {
                    Button("Restart") { model.restart() }
                }
                Button("Main Menu") { router.returnToMainMenu() }
            }
        }
    }
}

/// A centred panel with a title, an optional message and a column of buttons.
struct OverlayPanel<Actions: View>: View {
    let title: String
    var message: String?
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 20) {
            Text(title)
                .font(.system(size: 36, weight: .heavy, design: .monospaced))
                .tracking(4)
            if let message {
                Text(message)
                    .font(.system(.body, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: 440)
            }
            VStack(spacing: 12) { actions }
                .buttonStyle(VectorButtonStyle())
        }
        .padding(36)
        .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.3), lineWidth: 1))
    }
}

struct GameOverPanel: View {
    let state: GameState
    let localPlayerID: PlayerID?
    let canRestart: Bool
    let onRestart: () -> Void
    let onExit: () -> Void

    var body: some View {
        OverlayPanel(title: "GAME OVER", message: "Reached level \(state.level) • Team score \(state.teamScore)") {
            if state.ships.count > 1 {
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
                    ForEach(state.ships.sorted { $0.score > $1.score }) { ship in
                        GridRow {
                            Text(ship.id == localPlayerID ? "\(ship.name) (you)" : ship.name)
                                .foregroundStyle(Palette.player(ship.id))
                            Text("\(ship.score)").monospacedDigit()
                        }
                    }
                }
                .font(.system(.body, design: .monospaced))
                .padding(.bottom, 8)
            }
            if canRestart {
                Button("Play Again", action: onRestart)
            } else {
                Text("Waiting for the host to start a new game…")
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.6))
            }
            Button("Main Menu", action: onExit)
        }
    }
}
