import Foundation
import Observation

/// Menu navigation as a simple screen stack. Every menu can go back one step or straight to the main menu.
@Observable
final class AppRouter {
    enum Screen: Hashable {
        case mainMenu, multiplayer, hostSetup, join, howToPlay, playing
    }

    private(set) var history: [Screen] = [.mainMenu]
    /// The running game, if any. Clearing it tears down the game screen, which stops the driver.
    private(set) var activeGame: GameViewModel?

    var screen: Screen { history.last ?? .mainMenu }
    var canGoBack: Bool { history.count > 1 }

    func open(_ screen: Screen) {
        history.append(screen)
    }

    func back() {
        guard canGoBack else { return }
        history.removeLast()
        if screen != .playing {
            activeGame = nil
        }
    }

    func returnToMainMenu() {
        activeGame = nil
        history = [.mainMenu]
    }

    func launch(_ launch: GameLaunch) {
        activeGame = GameViewModel(launch: launch)
        history.append(.playing)
    }
}
