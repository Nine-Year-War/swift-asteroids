import SwiftUI

/// On-screen status. Players only need to watch their own health and lives; level progress and
/// teammates are shown for context.
struct HUDView: View {
    let state: GameState
    let localShip: Ship?
    let statusLine: String?
    let notice: GameViewModel.Notice?

    var body: some View {
        VStack {
            HStack(alignment: .top) {
                if let localShip {
                    LocalStatusPanel(ship: localShip)
                }
                Spacer()
                LevelPanel(state: state)
                Spacer()
                if state.ships.count > 1 {
                    TeamPanel(ships: state.ships.filter { $0.id != localShip?.id })
                } else {
                    Color.clear.frame(width: 200, height: 1)
                }
            }

            Spacer()

            if state.levelBannerTimer > 0, state.phase == .playing {
                Text("LEVEL \(state.level)")
                    .font(.system(size: 52, weight: .heavy, design: .monospaced))
                    .tracking(8)
                    .opacity(min(1, state.levelBannerTimer))
            }

            if let localShip {
                RespawnMessage(ship: localShip)
            }

            Spacer()

            VStack(spacing: 6) {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    if let notice, context.date.timeIntervalSince(notice.shownAt) < 3 {
                        Text(notice.text)
                    }
                }
                if let statusLine {
                    Text(statusLine).foregroundStyle(.white.opacity(0.5))
                }
            }
            .font(.system(.callout, design: .monospaced))
        }
        .padding(20)
        .allowsHitTesting(false)
    }
}

private struct LocalStatusPanel: View {
    let ship: Ship

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(ship.score)")
                .font(.system(size: 30, weight: .bold, design: .monospaced))
                .monospacedDigit()
            HealthBar(fraction: ship.health / ShipTuning.maxHealth)
                .frame(width: 200, height: 10)
            HStack(spacing: 6) {
                ForEach(0..<min(ship.lives, ShipTuning.maxLives), id: \.self) { _ in
                    ShipGlyph().stroke(Palette.player(ship.id), lineWidth: 1.5).frame(width: 12, height: 16)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("\(ship.lives) lives remaining")
        }
    }
}

private struct LevelPanel: View {
    let state: GameState

    var body: some View {
        let start = LevelProgression.cumulativeScore(throughLevel: state.level - 1)
        let end = LevelProgression.cumulativeScore(throughLevel: state.level)
        let progress = Double(state.teamScore - start) / Double(max(end - start, 1))

        VStack(spacing: 6) {
            Text("LEVEL \(state.level)")
                .font(.system(.headline, design: .monospaced))
                .tracking(3)
            ProgressView(value: min(max(progress, 0), 1))
                .progressViewStyle(.linear)
                .tint(.white)
                .frame(width: 160)
            Text("\(state.teamScore) / \(end)")
                .font(.system(.caption, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.6))
        }
    }
}

private struct TeamPanel: View {
    let ships: [Ship]

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            ForEach(ships) { ship in
                HStack(spacing: 8) {
                    Text(ship.name).foregroundStyle(Palette.player(ship.id))
                    if ship.status == .eliminated {
                        Text("OUT").foregroundStyle(.white.opacity(0.4))
                    } else {
                        HealthBar(fraction: ship.health / ShipTuning.maxHealth).frame(width: 60, height: 5)
                        Text("×\(ship.lives)")
                    }
                    if let latency = ship.latencyMilliseconds {
                        Text("\(latency)ms").foregroundStyle(.white.opacity(0.45))
                    }
                }
            }
        }
        .font(.system(.caption, design: .monospaced))
        .monospacedDigit()
        .frame(minWidth: 200, alignment: .trailing)
    }
}

private struct RespawnMessage: View {
    let ship: Ship

    var body: some View {
        switch ship.status {
        case .alive:
            EmptyView()
        case .respawning(let remaining):
            Text("RESPAWNING IN \(Int(remaining.rounded(.up)))")
                .font(.system(.title2, design: .monospaced, weight: .bold))
        case .eliminated:
            Text("OUT OF LIVES — SPECTATING")
                .font(.system(.title2, design: .monospaced, weight: .bold))
                .foregroundStyle(.white.opacity(0.7))
        }
    }
}

struct HealthBar: View {
    let fraction: Double

    var body: some View {
        let clamped = min(max(fraction, 0), 1)
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.15))
                Capsule().fill(Palette.health(clamped)).frame(width: proxy.size.width * clamped)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Health \(Int(clamped * 100)) percent")
    }
}

/// The ship outline used for the lives counter.
struct ShipGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.25))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
