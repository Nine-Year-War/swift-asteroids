import SwiftUI

struct HostSetupView: View {
    @Environment(AppRouter.self) private var router
    @State private var rules = GameRules()
    @State private var portText = String(NetworkProtocol.defaultPort)
    private let addresses = NetworkAddress.localIPv4Addresses()

    private var port: UInt16? {
        guard let value = UInt16(portText.trimmingCharacters(in: .whitespaces)), value > 0 else { return nil }
        return value
    }

    var body: some View {
        MenuScaffold(title: "HOST GAME", subtitle: "Players join using your IP address and port") {
            VStack(spacing: 20) {
                Form {
                    Section("Connection") {
                        LabeledContent("Your IP address") {
                            Text(addresses.isEmpty ? "Unavailable" : addresses.joined(separator: ", "))
                                .textSelection(.enabled)
                        }
                        TextField("Port", text: $portText)
                    }

                    Section("Lobby") {
                        Stepper("Maximum players: \(rules.maxPlayers)", value: $rules.maxPlayers, in: GameRules.playerRange)
                        LabeledContent("Maximum ping") {
                            HStack {
                                Slider(value: maxPing, in: GameRules.pingRange, step: 25)
                                Text("\(rules.maxPingMilliseconds) ms").monospacedDigit().frame(width: 64, alignment: .trailing)
                            }
                        }
                    }

                    Section("Gameplay") {
                        multiplierRow("Asteroid speed", value: $rules.asteroidSpeedMultiplier)
                        Picker("Asteroid direction icon", selection: $rules.directionIndicator) {
                            ForEach(DirectionIndicatorStyle.allCases) { Text($0.displayName).tag($0) }
                        }
                        multiplierRow("Player acceleration", value: $rules.playerAccelerationMultiplier)
                        Picker("Group healing", selection: $rules.groupHealing) {
                            ForEach(GroupHealing.allCases) { Text($0.displayName).tag($0) }
                        }
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .frame(height: 430)

                Button("Start Hosting") {
                    if let port {
                        router.launch(.host(rules: rules, port: port))
                    }
                }
                .buttonStyle(VectorButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(port == nil)
            }
        }
    }

    private var maxPing: Binding<Double> {
        Binding(
            get: { Double(rules.maxPingMilliseconds) },
            set: { rules.maxPingMilliseconds = Int($0) }
        )
    }

    private func multiplierRow(_ title: String, value: Binding<Double>) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: GameRules.multiplierRange, step: 0.1)
                Text(String(format: "%.1f×", value.wrappedValue))
                    .monospacedDigit()
                    .frame(width: 64, alignment: .trailing)
            }
        }
    }
}
