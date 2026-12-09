import Foundation

/// Geometry of the wrap-around (toroidal) playfield. The world has a fixed logical size;
/// the renderer scales it to fit whatever window it's drawn in.
nonisolated enum World {
    static let size = Vector2(1600, 1000)
    static let center = Vector2(800, 500)

    /// Wraps a point back into the playfield.
    static func wrap(_ point: Vector2) -> Vector2 {
        Vector2(wrap(point.x, modulo: size.x), wrap(point.y, modulo: size.y))
    }

    /// Shortest displacement from `a` to `b`, accounting for wrap-around.
    static func delta(from a: Vector2, to b: Vector2) -> Vector2 {
        var d = b - a
        if d.x > size.x / 2 { d.x -= size.x } else if d.x < -size.x / 2 { d.x += size.x }
        if d.y > size.y / 2 { d.y -= size.y } else if d.y < -size.y / 2 { d.y += size.y }
        return d
    }

    static func distanceSquared(_ a: Vector2, _ b: Vector2) -> Double {
        delta(from: a, to: b).lengthSquared
    }

    /// Circle-circle overlap test on the torus.
    static func overlaps(_ a: Vector2, radius ra: Double, _ b: Vector2, radius rb: Double) -> Bool {
        let reach = ra + rb
        return distanceSquared(a, b) <= reach * reach
    }

    private static func wrap(_ value: Double, modulo m: Double) -> Double {
        let r = value.truncatingRemainder(dividingBy: m)
        return r < 0 ? r + m : r
    }
}
