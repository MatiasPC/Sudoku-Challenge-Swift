//
//  Entities.swift
//  Orbit Drop
//
//  Plain value types owned by GameWorld. Kept dumb on purpose: the simulation
//  mutates them, the renderer only reads them.
//

import CoreGraphics
import Foundation
import SwiftUI

enum GamePhase {
    case intro
    case playing
    case paused
    case complete
    case failed
}

/// Every dimension the game uses, derived once from the canvas size so the
/// layout scales identically from an iPhone SE to an iPad.
struct Layout {
    var size: CGSize = .zero
    var ringCenter: CGPoint = .zero
    var ringRadius: CGFloat = 0
    var mouthWidth: CGFloat = 0
    var depth: CGFloat = 0
    var wall: CGFloat = 0
    var ballRadius: CGFloat = 0
    var nozzleY: CGFloat = 0
    var floorY: CGFloat = 0
    var gravity: CGFloat = 0

    var halfMouth: CGFloat { mouthWidth / 2 }
    var halfOuter: CGFloat { mouthWidth / 2 + wall }
    var isValid: Bool { size.width > 1 && size.height > 1 }

    static func make(size: CGSize, bucketCount: Int) -> Layout {
        let w = size.width
        let h = size.height
        var layout = Layout()
        layout.size = size
        layout.ringRadius = min(w * 0.345, h * 0.235)
        layout.ringCenter = CGPoint(x: w * 0.5, y: h * 0.615)
        layout.ballRadius = clamp(w * 0.031, 8, 18)

        // Mouths are as wide as the ring spacing allows, capped so a bucket
        // never looks like a bathtub on a big screen.
        let spacing = 2 * .pi * layout.ringRadius / CGFloat(max(1, bucketCount))
        let ideal = min(spacing * 0.58, layout.ballRadius * 6.2)
        layout.mouthWidth = clamp(ideal, layout.ballRadius * 2.9, 96)
        layout.depth = layout.mouthWidth * 0.80
        layout.wall = clamp(layout.mouthWidth * 0.10, 3, 8)

        layout.nozzleY = h * 0.205
        layout.floorY = h * 0.935
        // Tied to screen height so the fall always takes about the same time.
        layout.gravity = h * 3.1
        return layout
    }

    /// Local slot position for the n-th ball resting inside a bucket.
    func slotOffset(_ index: Int) -> CGPoint {
        let interior = mouthWidth - wall * 2
        let diameter = ballRadius * 2
        let perRow = max(1, Int(interior / (diameter * 1.02)))
        let row = index / perRow
        let column = index % perRow
        let columnWidth = interior / CGFloat(perRow)
        let x = -interior / 2 + (CGFloat(column) + 0.5) * columnWidth
        let y = depth / 2 - wall - ballRadius - CGFloat(row) * diameter * 0.9
        return CGPoint(x: x, y: y)
    }
}

struct SettledBall {
    var slot: Int
    /// Where the ball crossed the mouth, in bucket-local space.
    var entry: CGPoint
    /// 0 = just entered, 1 = fully settled into its slot.
    var settle: CGFloat = 0
}

struct Bucket {
    var index: Int
    var colorIndex: Int
    var angle: CGFloat = 0
    var position: CGPoint = .zero
    var previousPosition: CGPoint = .zero
    var velocity: CGPoint = .zero
    var contents: [SettledBall] = []
    /// Decaying 1 -> 0 white flash.
    var flash: CGFloat = 0
    /// Decaying 1 -> 0 squash-and-stretch on impact.
    var squash: CGFloat = 0
    /// Set when the bucket hits capacity; counts down to the pop.
    var clearTimer: CGFloat?
}

struct Ball {
    var id: Int
    var position: CGPoint
    var previousPosition: CGPoint
    var velocity: CGPoint
    var radius: CGFloat
    var trail: [CGPoint] = []
    var trailTimer: CGFloat = 0
    var age: CGFloat = 0
    /// Set on the first floor contact; the ball then fades out.
    var dying = false
    var fade: CGFloat = 1
    /// Guards against counting the same ball as a miss twice.
    var counted = false
}

enum ParticleKind {
    case spark
    case dust
    case confetti
}

struct Particle {
    var position: CGPoint
    var velocity: CGPoint
    var life: CGFloat
    var maxLife: CGFloat
    var size: CGFloat
    var color: Color
    var kind: ParticleKind
    var spin: CGFloat = 0
    var spinVelocity: CGFloat = 0
    var gravity: CGFloat = 1
}

struct FloatText {
    var position: CGPoint
    var text: String
    var life: CGFloat
    var maxLife: CGFloat
    var color: Color
    var size: CGFloat
    var rise: CGFloat
}

struct Ripple {
    var center: CGPoint
    var life: CGFloat
    var maxLife: CGFloat
    var startRadius: CGFloat
    var endRadius: CGFloat
    var width: CGFloat
    var color: Color
}

struct StarDot {
    var position: CGPoint
    var radius: CGFloat
    var brightness: CGFloat
    var drift: CGFloat
}

/// Where a ball dropped right now would cross the ring, and which ring angle a
/// bucket must currently occupy to be waiting there when it arrives.
struct DropPrediction {
    var crossing: CGPoint
    var requiredAngle: CGFloat
    var fallTime: CGFloat
}
