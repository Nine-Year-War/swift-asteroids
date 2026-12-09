import SwiftUI

struct RootView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch router.screen {
            case .mainMenu:
                MainMenuView()
            case .multiplayer:
                MultiplayerMenuView()
            case .hostSetup:
                HostSetupView()
            case .join:
                JoinGameView()
            case .howToPlay:
                HowToPlayView()
            case .playing:
                if let game = router.activeGame {
                    GameScreen(model: game)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

#Preview {
    RootView()
        .environment(AppRouter())
        .frame(width: 1000, height: 700)
}
