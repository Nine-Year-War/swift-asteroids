import Foundation

/// A 2D vector in world space. The world uses screen-style coordinates: +x is right, +y is down,
/// so an angle of `-π/2` points "up" and positive rotation turns clockwise on screen.
nonisolated struct Vector2: Hashable, Codable, Sendable {
    var x: Double
    var y: Double

    init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    static let zero = Vector2(0, 0)

    /// Unit vector pointing along `angle` (radians).
    static func unit(angle: Double) -> Vector2 {
        Vector2(cos(angle), sin(angle))
    }

    var lengthSquared: Double { x * x + y * y }
    var length: Double { lengthSquared.squareRoot() }
    var angle: Double { atan2(y, x) }

    var normalized: Vector2 {
        let len = length
        return len > 0 ? self / len : .zero
    }

    func dot(_ other: Vector2) -> Double { x * other.x + y * other.y }

    func rotated(by radians: Double) -> Vector2 {
        let c = cos(radians), s = sin(radians)
        return Vector2(x * c - y * s, x * s + y * c)
    }

    func clampedLength(max maximum: Double) -> Vector2 {
        let len = length
        return len > maximum ? self * (maximum / len) : self
    }

    static func + (lhs: Vector2, rhs: Vector2) -> Vector2 { Vector2(lhs.x + rhs.x, lhs.y + rhs.y) }
    static func - (lhs: Vector2, rhs: Vector2) -> Vector2 { Vector2(lhs.x - rhs.x, lhs.y - rhs.y) }
    static func * (lhs: Vector2, rhs: Double) -> Vector2 { Vector2(lhs.x * rhs, lhs.y * rhs) }
    static func * (lhs: Double, rhs: Vector2) -> Vector2 { rhs * lhs }
    static func / (lhs: Vector2, rhs: Double) -> Vector2 { Vector2(lhs.x / rhs, lhs.y / rhs) }
    static prefix func - (vector: Vector2) -> Vector2 { Vector2(-vector.x, -vector.y) }
    static func += (lhs: inout Vector2, rhs: Vector2) { lhs = lhs + rhs }
    static func -= (lhs: inout Vector2, rhs: Vector2) { lhs = lhs - rhs }
}
