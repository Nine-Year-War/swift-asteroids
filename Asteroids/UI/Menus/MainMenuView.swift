import SwiftUI
import AppKit

struct MainMenuView: View {
    @Environment(AppRouter.self) private var router
    @AppStorage(HighScoreStore.key) private var highScore = 0

    var body: some View {
        MenuScaffold(title: "ASTEROIDS", subtitle: highScore > 0 ? "HIGH SCORE  \(highScore)" : nil) {
            VStack(spacing: 14) {
                Button("Single Player") { router.launch(.singlePlayer) }
                    .keyboardShortcut(.defaultAction)
                Button("Multiplayer") { router.open(.multiplayer) }
                Button("How to Play") { router.open(.howToPlay) }
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
            .buttonStyle(VectorButtonStyle())
        }
    }
}

struct MultiplayerMenuView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        MenuScaffold(title: "MULTIPLAYER", subtitle: "Co-op over your network") {
            VStack(spacing: 14) {
                Button("Host Game") { router.open(.hostSetup) }
                Button("Join Game") { router.open(.join) }
            }
            .buttonStyle(VectorButtonStyle())
        }
    }
}

struct HowToPlayView: View {
    var body: some View {
        MenuScaffold(title: "HOW TO PLAY") {
            VStack(alignment: .leading, spacing: 18) {
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                    ForEach(KeyboardControls.reference, id: \.keys) { entry in
                        GridRow {
                            Text(entry.keys).bold()
                            Text(entry.action).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }
                .font(.system(.body, design: .monospaced))

                VStack(alignment: .leading, spacing: 8) {
                    rule("Watch your health bar and lives. When health runs out you lose a life and respawn.")
                    rule("Rocks split when shot. Smaller rocks are worth more: 20 / 50 / 100.")
                    rule("Glowing orange rocks are volatile. Get too close and they detonate, throwing three fragments forward along their path.")
                    rule("Flying saucers shoot back. Small ones aim at you and are worth 1000.")
                    rule("The team's total score advances the level. Each level needs a bit more score.")
                    rule("Extra life every 10,000 points. Fly near teammates to heal (if the host enables it).")
                }
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(.white.opacity(0.8))
            }
        }
    }

    private func rule(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("•")
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
