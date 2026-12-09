import SwiftUI

/// Maps physical keys to controls. Arrow keys and WASD both work.
enum KeyboardControls {
    static func control(for press: KeyPress) -> PlayerInput? {
        switch press.key {
        case .leftArrow: return .rotateLeft
        case .rightArrow: return .rotateRight
        case .upArrow: return .thrust
        case .downArrow: return .hyperspace
        case .space: return .fire
        default: break
        }
        switch press.characters.lowercased() {
        case "a": return .rotateLeft
        case "d": return .rotateRight
        case "w": return .thrust
        case "s", "h": return .hyperspace
        case "j", "f": return .fire
        default: return nil
        }
    }

    static let reference: [(keys: String, action: String)] = [
        ("← / A", "Rotate left"),
        ("→ / D", "Rotate right"),
        ("↑ / W", "Thrust"),
        ("Space / F / J", "Fire"),
        ("↓ / S / H", "Hyperspace (risky!)"),
        ("Esc", "Menu"),
    ]
}
