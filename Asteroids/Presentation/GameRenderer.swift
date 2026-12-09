import SwiftUI

/// Draws a game state into a `GraphicsContext` in the classic vector-outline style. Output depends
/// only on its inputs: the same frame always draws the same picture.
enum GameRenderer {
    struct Frame {
        let state: GameState
        let particles: ParticleField
        let localPlayerID: PlayerID?
        let time: Date
    }

    private static let lineWidth = 2.0

    static func draw(_ frame: Frame, in context: inout GraphicsContext, size: CGSize) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))

        // Fit the fixed-size world into the view, letterboxed.
        let scale = min(size.width / World.size.x, size.height / World.size.y)
        let offset = CGPoint(x: (size.width - World.size.x * scale) / 2, y: (size.height - World.size.y * scale) / 2)
        var world = context
        world.translateBy(x: offset.x, y: offset.y)
        world.scaleBy(x: scale, y: scale)
        let bounds = CGRect(x: 0, y: 0, width: World.size.x, height: World.size.y)
        world.clip(to: Path(bounds))
        world.stroke(Path(bounds), with: .color(.white.opacity(0.12)), lineWidth: 3)

        let seconds = frame.time.timeIntervalSinceReferenceDate
        drawHealingLinks(frame.state, in: &world)
        for asteroid in frame.state.asteroids {
            drawAsteroid(asteroid, indicator: frame.state.rules.directionIndicator, seconds: seconds, in: &world)
        }
        frame.state.saucers.forEach { drawSaucer($0, in: &world) }
        frame.state.bullets.forEach { drawBullet($0, in: &world) }
        for ship in frame.state.ships where ship.isAlive {
            drawShip(ship, isLocal: ship.id == frame.localPlayerID, showLabel: frame.state.ships.count > 1, seconds: seconds, in: &world)
        }
        drawParticles(frame.particles, at: frame.time, in: &world)
    }

    // MARK: - Asteroids

    private static func drawAsteroid(_ asteroid: Asteroid, indicator: DirectionIndicatorStyle, seconds: Double, in context: inout GraphicsContext) {
        let outline = AsteroidShape.vertices(seed: asteroid.shapeSeed, radius: asteroid.radius)
            .map { $0.rotated(by: asteroid.rotation) }

        for shift in wrapOffsets(for: asteroid.position, radius: asteroid.radius + 40) {
            let center = asteroid.position + shift
            let path = closedPath(outline.map { $0 + center })

            switch asteroid.kind {
            case .normal:
                context.stroke(path, with: .color(Palette.asteroid), lineWidth: lineWidth)
            case .volatile:
                // Dormant: slow glow. Armed: fast flashing that speeds up as the fuse burns down.
                let pulseRate = asteroid.fuse.map { 6 + 18 * (1 - $0 / VolatileTuning.fuse) } ?? 2
                let pulse = 0.5 + 0.5 * sin(seconds * pulseRate)
                context.fill(path, with: .color(Palette.volatile.opacity(asteroid.fuse == nil ? 0.12 : 0.15 + 0.35 * pulse)))
                context.stroke(path, with: .color(Palette.volatile.opacity(0.7 + 0.3 * pulse)), lineWidth: lineWidth + 0.5)
                let core = asteroid.radius * (0.18 + 0.08 * pulse)
                context.fill(circle(at: center, radius: core), with: .color(Palette.volatile))
                if asteroid.fuse != nil {
                    context.stroke(
                        circle(at: center, radius: asteroid.radius + VolatileTuning.blastRadius * 0.35 * pulse),
                        with: .color(Palette.volatile.opacity(0.35)), lineWidth: 1
                    )
                }
            }

            drawDirectionIndicator(for: asteroid, at: center, style: indicator, in: &context)
        }
    }

    private static func drawDirectionIndicator(for asteroid: Asteroid, at center: Vector2, style: DirectionIndicatorStyle, in context: inout GraphicsContext) {
        guard style != .off, asteroid.velocity.lengthSquared > 1 else { return }
        let direction = asteroid.velocity.normalized
        let side = direction.rotated(by: .pi / 2)
        let color = GraphicsContext.Shading.color(Palette.indicator.opacity(0.8))
        let edge = center + direction * (asteroid.radius + 6)

        switch style {
        case .off:
            return
        case .arrow:
            let tip = edge + direction * 18
            var path = Path()
            path.move(to: edge.cgPoint)
            path.addLine(to: tip.cgPoint)
            path.move(to: (tip - direction * 7 + side * 5).cgPoint)
            path.addLine(to: tip.cgPoint)
            path.addLine(to: (tip - direction * 7 - side * 5).cgPoint)
            context.stroke(path, with: color, lineWidth: 1.5)
        case .chevron:
            for step in 0..<2 {
                let tip = edge + direction * (8 + Double(step) * 8)
                var path = Path()
                path.move(to: (tip - direction * 6 + side * 6).cgPoint)
                path.addLine(to: tip.cgPoint)
                path.addLine(to: (tip - direction * 6 - side * 6).cgPoint)
                context.stroke(path, with: color, lineWidth: 1.5)
            }
        case .trail:
            for step in 1...4 {
                let dot = center - direction * (asteroid.radius + Double(step) * 10)
                context.fill(circle(at: dot, radius: 2.5 - Double(step) * 0.4), with: .color(Palette.indicator.opacity(0.8 - Double(step) * 0.15)))
            }
        }

        // For volatile rocks, also preview the fixed fragment pattern so players can learn to dodge it.
        if asteroid.kind == .volatile {
            var spokes = Path()
            for heading in Detonation.fragmentHeadings(for: asteroid.velocity) {
                let ray = Vector2.unit(angle: heading)
                spokes.move(to: (center + ray * (asteroid.radius + 4)).cgPoint)
                spokes.addLine(to: (center + ray * (asteroid.radius + 34)).cgPoint)
            }
            context.stroke(spokes, with: .color(Palette.volatile.opacity(0.55)), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
        }
    }

    // MARK: - Ships

    private static func drawShip(_ ship: Ship, isLocal: Bool, showLabel: Bool, seconds: Double, in context: inout GraphicsContext) {
        // Blink while invulnerable.
        let blinking = ship.invulnerability > 0 && Int(seconds * 10) % 2 == 0
        let color = Palette.player(ship.id).opacity(blinking ? 0.35 : 1)
        let forward = Vector2.unit(angle: ship.heading)
        let r = ShipTuning.radius

        for shift in wrapOffsets(for: ship.position, radius: r * 2) {
            let center = ship.position + shift
            let nose = center + forward * (r * 1.3)
            let left = center + Vector2.unit(angle: ship.heading + 2.5) * r
            let right = center + Vector2.unit(angle: ship.heading - 2.5) * r
            let notch = center - forward * (r * 0.35)
            let hull = closedPath([nose, left, notch, right])
            context.stroke(hull, with: .color(color), lineWidth: isLocal ? lineWidth + 0.5 : lineWidth)

            if ship.isThrusting, Int(seconds * 30) % 2 == 0 {
                let flameTip = center - forward * (r * 1.4)
                let flame = closedPath([
                    notch + (left - notch) * 0.5,
                    flameTip,
                    notch + (right - notch) * 0.5,
                ])
                context.stroke(flame, with: .color(Palette.particle(.fire)), lineWidth: 1.5)
            }

            if ship.invulnerability > 0 {
                context.stroke(circle(at: center, radius: r * 1.9), with: .color(Palette.player(ship.id).opacity(0.25)), lineWidth: 1)
            }

            if showLabel && !isLocal {
                let fraction = ship.health / ShipTuning.maxHealth
                let barOrigin = center + Vector2(-16, r + 10)
                context.fill(Path(CGRect(x: barOrigin.x, y: barOrigin.y, width: 32, height: 3)), with: .color(.white.opacity(0.2)))
                context.fill(Path(CGRect(x: barOrigin.x, y: barOrigin.y, width: 32 * fraction, height: 3)), with: .color(Palette.health(fraction)))
                context.draw(
                    Text(ship.name).font(.system(size: 11, design: .monospaced)).foregroundStyle(color),
                    at: (center + Vector2(0, -r - 14)).cgPoint
                )
            }
        }
    }

    private static func drawHealingLinks(_ state: GameState, in context: inout GraphicsContext) {
        guard state.rules.groupHealing != .off else { return }
        let alive = state.ships.filter(\.isAlive)
        guard alive.count > 1 else { return }
        var links = Path()
        for (index, a) in alive.enumerated() {
            for b in alive[(index + 1)...] {
                let delta = World.delta(from: a.position, to: b.position)
                guard delta.length <= HealingTuning.radius,
                      a.health < ShipTuning.maxHealth || b.health < ShipTuning.maxHealth else { continue }
                links.move(to: a.position.cgPoint)
                links.addLine(to: (a.position + delta).cgPoint)
            }
        }
        context.stroke(links, with: .color(Palette.heal.opacity(0.35)), style: StrokeStyle(lineWidth: 1.5, dash: [3, 6]))
    }

    // MARK: - Saucers, bullets, particles

    private static func drawSaucer(_ saucer: Saucer, in context: inout GraphicsContext) {
        let r = saucer.radius
        let c = saucer.position
        var path = Path()
        // Body
        path.addLines([
            (c + Vector2(-r, 0)).cgPoint, (c + Vector2(-r * 0.45, -r * 0.4)).cgPoint,
            (c + Vector2(r * 0.45, -r * 0.4)).cgPoint, (c + Vector2(r, 0)).cgPoint,
            (c + Vector2(r * 0.5, r * 0.4)).cgPoint, (c + Vector2(-r * 0.5, r * 0.4)).cgPoint,
            (c + Vector2(-r, 0)).cgPoint, (c + Vector2(r, 0)).cgPoint,
        ])
        // Dome
        path.move(to: (c + Vector2(-r * 0.45, -r * 0.4)).cgPoint)
        path.addLine(to: (c + Vector2(-r * 0.25, -r * 0.75)).cgPoint)
        path.addLine(to: (c + Vector2(r * 0.25, -r * 0.75)).cgPoint)
        path.addLine(to: (c + Vector2(r * 0.45, -r * 0.4)).cgPoint)
        context.stroke(path, with: .color(Palette.saucer), lineWidth: lineWidth)
    }

    private static func drawBullet(_ bullet: Bullet, in context: inout GraphicsContext) {
        let color: Color = switch bullet.owner {
        case .player(let id): Palette.player(id)
        case .saucer: Palette.hostileBullet
        }
        context.fill(circle(at: bullet.position, radius: BulletTuning.radius), with: .color(color))
    }

    private static func drawParticles(_ field: ParticleField, at time: Date, in context: inout GraphicsContext) {
        for particle in field.particles {
            let opacity = particle.opacity(at: time)
            guard opacity > 0 else { continue }
            let position = particle.position(at: time)
            let color = Palette.particle(particle.style).opacity(opacity)
            switch particle.style {
            case .debris:
                // Short line fragments, like the arcade's vector debris.
                let along = particle.velocity.normalized * 3
                var path = Path()
                path.move(to: (position - along).cgPoint)
                path.addLine(to: (position + along).cgPoint)
                context.stroke(path, with: .color(color), lineWidth: 1.5)
            case .spark, .fire, .warp:
                context.fill(circle(at: position, radius: 1.6), with: .color(color))
            }
        }
    }

    // MARK: - Helpers

    /// Extra draw positions for objects that straddle an edge, so they show up on both sides.
    static func wrapOffsets(for position: Vector2, radius: Double) -> [Vector2] {
        var xs: [Double] = [0]
        if position.x < radius { xs.append(World.size.x) } else if position.x > World.size.x - radius { xs.append(-World.size.x) }
        var ys: [Double] = [0]
        if position.y < radius { ys.append(World.size.y) } else if position.y > World.size.y - radius { ys.append(-World.size.y) }
        return xs.flatMap { x in ys.map { Vector2(x, $0) } }
    }

    private static func closedPath(_ points: [Vector2]) -> Path {
        var path = Path()
        path.addLines(points.map(\.cgPoint))
        path.closeSubpath()
        return path
    }

    private static func circle(at center: Vector2, radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}

extension Vector2 {
    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}
