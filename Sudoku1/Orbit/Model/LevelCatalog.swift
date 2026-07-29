//
//  LevelCatalog.swift
//  Orbit Drop
//
//  Levels are generated from a difficulty curve rather than hand authored, so
//  the ramp stays smooth and the whole ladder can be retuned from one place.
//

import CoreGraphics
import Foundation
import SwiftUI

struct LevelSpec {
    /// 1-based level number.
    var index: Int
    /// Balls that must land in a bucket to clear the level.
    var target: Int
    /// Total balls available. `ammo - target` is the miss budget.
    var ammo: Int
    var bucketCount: Int
    /// Balls a bucket holds before it pops and banks a bonus.
    var capacity: Int
    /// Base angular velocity of the ring, in radians per second.
    var baseSpeed: CGFloat
    /// Whether the ring periodically slows to a stop and spins the other way.
    var reverses: Bool
    var reversePeriod: CGFloat
    /// Sinusoidal speed variation, 0 = constant.
    var wobble: CGFloat
    /// Whether the dispenser slides across the top.
    var movingNozzle: Bool
    var nozzleSpeed: CGFloat
    /// Timing reticle that shows which bucket will arrive under the ball.
    var showGuide: Bool

    var world: Int { (index - 1) / 10 }
    var missBudget: Int { max(0, ammo - target) }

    /// 3 stars is a near-flawless run, 2 stars spends half the miss budget.
    func stars(forMisses misses: Int) -> Int {
        let budget = missBudget
        if misses <= budget / 5 { return 3 }
        if misses <= budget / 2 { return 2 }
        return 1
    }
}

enum LevelCatalog {
    static let count = 60
    static let levelsPerWorld = 10
    static var worldCount: Int { count / levelsPerWorld }

    static let worldNames = ["ORIGIN", "PULSE", "REVERSE", "DRIFT", "STORM", "SINGULARITY"]

    static func worldName(_ world: Int) -> String {
        worldNames[clamp(world, 0, worldNames.count - 1)]
    }

    static func spec(for level: Int) -> LevelSpec {
        let n = clamp(level, 1, count)
        let world = (n - 1) / levelsPerWorld
        let progress = CGFloat(n - 1) / CGFloat(count - 1)
        let isBoss = n % levelsPerWorld == 0

        // 5 balls at the start, 30 at the very end.
        let target = 5 + Int((25 * progress).rounded())

        // Accuracy demanded climbs from ~55% in world 0 to ~75% in world 5.
        let leniency = 0.85 - 0.10 * CGFloat(world)
        let misses = max(3, Int(leniency * CGFloat(target)))

        var buckets = [6, 6, 5, 5, 4, 4][clamp(world, 0, 5)]
        if isBoss { buckets = max(3, buckets - 1) }

        // Ramps 0.85 -> 3.3 rad/s, slightly back-loaded so early levels breathe.
        var speed = 0.85 + 2.45 * pow(progress, 1.15)
        if isBoss { speed *= 1.12 }

        return LevelSpec(
            index: n,
            target: target,
            ammo: target + misses,
            bucketCount: buckets,
            capacity: 4,
            baseSpeed: speed,
            reverses: world >= 2,
            reversePeriod: max(2.8, 5.2 - CGFloat(world) * 0.45),
            wobble: world >= 4 ? (world >= 5 ? 0.30 : 0.22) : 0,
            movingNozzle: world >= 3,
            nozzleSpeed: 0.55 + 0.12 * CGFloat(world),
            showGuide: world <= 1
        )
    }

    /// A relaxed, good-looking configuration used for the menu's autoplay demo.
    static var demoSpec: LevelSpec {
        LevelSpec(
            index: 0,
            target: .max,
            ammo: .max,
            bucketCount: 6,
            capacity: 4,
            baseSpeed: 1.05,
            reverses: false,
            reversePeriod: 6,
            wobble: 0.12,
            movingNozzle: false,
            nozzleSpeed: 0,
            showGuide: false
        )
    }

    static func levels(inWorld world: Int) -> [Int] {
        let first = world * levelsPerWorld + 1
        return Array(first..<(first + levelsPerWorld)).filter { $0 <= count }
    }
}
