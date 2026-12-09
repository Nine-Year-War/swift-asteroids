import SwiftUI

/// Shared layout for every menu: a title, the content, and navigation back to the previous menu
/// or the main menu.
struct MenuScaffold<Content: View>: View {
    @Environment(AppRouter.self) private var router
    let title: String
    var subtitle: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 44, weight: .heavy, design: .monospaced))
                    .tracking(6)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }

            content
                .frame(maxWidth: 520)

            if router.canGoBack {
                MenuNavigationBar()
            }
        }
        .padding(40)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// "Back" and "Main Menu" buttons. Escape also goes back.
struct MenuNavigationBar: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        HStack(spacing: 16) {
            Button("‹ Back") { router.back() }
                .keyboardShortcut(.cancelAction)
            Button("Main Menu") { router.returnToMainMenu() }
        }
        .buttonStyle(VectorButtonStyle(prominence: .secondary))
    }
}

/// Outlined, monospaced buttons in the style of a vector-display arcade cabinet.
struct VectorButtonStyle: ButtonStyle {
    enum Prominence { case primary, secondary }
    var prominence: Prominence = .primary
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(prominence == .primary ? .title3 : .body, design: .monospaced, weight: .semibold))
            .tracking(2)
            .padding(.vertical, prominence == .primary ? 12 : 8)
            .padding(.horizontal, 24)
            .frame(minWidth: prominence == .primary ? 280 : 140)
            .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.35))
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(.white.opacity(configuration.isPressed ? 0.2 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(.white.opacity(isEnabled ? (prominence == .primary ? 0.9 : 0.5) : 0.2), lineWidth: 1.5)
            )
            .contentShape(Rectangle())
    }
}
