//
//  Math.swift
//  Orbit Drop
//
//  Small, dependency-free helpers shared by the simulation and the renderer.
//

import CoreGraphics
import Foundation

@inline(__always)
func clamp<T: Comparable>(_ value: T, _ low: T, _ high: T) -> T {
    min(max(value, low), high)
}

@inline(__always)
func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
    a + (b - a) * t
}

@inline(__always)
func smoothstep(_ t: CGFloat) -> CGFloat {
    let x = clamp(t, 0, 1)
    return x * x * (3 - 2 * x)
}

@inline(__always)
func easeOutCubic(_ t: CGFloat) -> CGFloat {
    let inv = 1 - clamp(t, 0, 1)
    return 1 - inv * inv * inv
}

@inline(__always)
func easeInCubic(_ t: CGFloat) -> CGFloat {
    let x = clamp(t, 0, 1)
    return x * x * x
}

/// Overshoots past 1 before settling — the "pop" used by every scored event.
@inline(__always)
func easeOutBack(_ t: CGFloat, overshoot: CGFloat = 1.70158) -> CGFloat {
    let x = clamp(t, 0, 1) - 1
    return 1 + (overshoot + 1) * x * x * x + overshoot * x * x
}

/// A 0 -> 1 -> 0 pulse, useful for one-shot flashes driven by a decaying value.
@inline(__always)
func pulse(_ t: CGFloat) -> CGFloat {
    let x = clamp(t, 0, 1)
    return sin(x * .pi)
}

/// Wraps an angle into (-pi, pi].
func normalizedAngle(_ angle: CGFloat) -> CGFloat {
    var a = angle.truncatingRemainder(dividingBy: 2 * .pi)
    if a > .pi { a -= 2 * .pi }
    if a <= -.pi { a += 2 * .pi }
    return a
}

/// Shortest signed rotation that takes `b` to `a`.
func angleDelta(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
    normalizedAngle(a - b)
}

extension CGPoint {
    static func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    static func - (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    static func * (lhs: CGPoint, rhs: CGFloat) -> CGPoint {
        CGPoint(x: lhs.x * rhs, y: lhs.y * rhs)
    }

    static func += (lhs: inout CGPoint, rhs: CGPoint) {
        lhs = lhs + rhs
    }

    var length: CGFloat { (x * x + y * y).squareRoot() }

    func dot(_ other: CGPoint) -> CGFloat { x * other.x + y * other.y }

    func distance(to other: CGPoint) -> CGFloat { (self - other).length }

    /// Angle 0 points straight up and grows clockwise, which keeps the ring math
    /// readable against a top-left origin coordinate space.
    static func onCircle(center: CGPoint, radius: CGFloat, angle: CGFloat) -> CGPoint {
        CGPoint(x: center.x + radius * sin(angle), y: center.y - radius * cos(angle))
    }
}

/// Deterministic generator so decorative elements (star field, confetti seeds)
/// look the same every launch instead of shimmering between runs.
struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) {
        state = (seed &* 0x9E37_79B9_7F4A_7C15) | 1
    }

    mutating func next() -> UInt64 {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        return state &* 2_685_821_657_736_338_717
    }

    mutating func unit() -> CGFloat {
        CGFloat(Double(next() % 1_000_000) / 1_000_000.0)
    }

    mutating func range(_ low: CGFloat, _ high: CGFloat) -> CGFloat {
        low + (high - low) * unit()
    }
}
