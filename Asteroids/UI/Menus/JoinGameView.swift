import SwiftUI

struct JoinGameView: View {
    @Environment(AppRouter.self) private var router
    @AppStorage("asteroids.lastJoinHost") private var hostAddress = ""
    @AppStorage("asteroids.lastJoinPort") private var portText = String(NetworkProtocol.defaultPort)

    private var port: UInt16? {
        guard let value = UInt16(portText.trimmingCharacters(in: .whitespaces)), value > 0 else { return nil }
        return value
    }

    private var trimmedHost: String {
        hostAddress.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        MenuScaffold(title: "JOIN GAME", subtitle: "Enter the host's IP address and port") {
            VStack(spacing: 20) {
                Form {
                    TextField("Host IP address", text: $hostAddress, prompt: Text("192.168.1.20"))
                    TextField("Port", text: $portText, prompt: Text(String(NetworkProtocol.defaultPort)))
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .frame(height: 130)

                Button("Join") {
                    if let port, !trimmedHost.isEmpty {
                        router.launch(.join(host: trimmedHost, port: port))
                    }
                }
                .buttonStyle(VectorButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(port == nil || trimmedHost.isEmpty)
            }
        }
    }
}
