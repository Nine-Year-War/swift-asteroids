import SwiftUI

enum Palette {
    private static let players: [Color] = [
        Color(red: 0.95, green: 0.95, blue: 1.0),
        Color(red: 0.35, green: 0.85, blue: 1.0),
        Color(red: 1.0, green: 0.55, blue: 0.85),
        Color(red: 0.55, green: 1.0, blue: 0.55),
        Color(red: 1.0, green: 0.85, blue: 0.35),
        Color(red: 0.75, green: 0.6, blue: 1.0),
        Color(red: 1.0, green: 0.6, blue: 0.4),
        Color(red: 0.5, green: 1.0, blue: 0.9),
    ]

    static func player(_ id: PlayerID) -> Color {
        players[((id % players.count) + players.count) % players.count]
    }

    static let asteroid = Color.white.opacity(0.9)
    static let volatile = Color(red: 1.0, green: 0.45, blue: 0.2)
    static let saucer = Color(red: 0.6, green: 1.0, blue: 0.6)
    static let hostileBullet = Color(red: 1.0, green: 0.35, blue: 0.35)
    static let heal = Color(red: 0.3, green: 1.0, blue: 0.5)
    static let indicator = Color(red: 0.4, green: 0.8, blue: 1.0)

    static func health(_ fraction: Double) -> Color {
        switch fraction {
        case ..<0.3: Color(red: 1.0, green: 0.3, blue: 0.3)
        case ..<0.6: Color(red: 1.0, green: 0.8, blue: 0.3)
        default: Color(red: 0.4, green: 1.0, blue: 0.5)
        }
    }

    static func particle(_ style: ParticleStyle) -> Color {
        switch style {
        case .debris: .white
        case .spark: .yellow
        case .fire: Color(red: 1.0, green: 0.6, blue: 0.2)
        case .warp: Color(red: 0.5, green: 0.85, blue: 1.0)
        }
    }
}
