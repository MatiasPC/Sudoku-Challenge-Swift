//
//  GameRenderer.swift
//  Orbit Drop
//
//  Draws a GameWorld into a SwiftUI Canvas. Read-only: it never mutates the
//  world, so the same routine renders both the playable board and the muted
//  autoplay demo behind the menu.
//

import CoreGraphics
import Foundation
import SwiftUI

enum GameRenderer {

    static func draw(world: GameWorld, context: GraphicsContext, size: CGSize, dimmed: Bool) {
        var ctx = context
        let layout = world.layout
        guard layout.isValid else {
            fillBackground(&ctx, size: size)
            return
        }

        fillBackground(&ctx, size: size)
        drawStarField(&ctx, world: world, dimmed: dimmed)

        let shake = world.shakeOffset
        ctx.translateBy(x: shake.x, y: shake.y)

        if dimmed { ctx.opacity = 0.45 }

        drawRingGlow(&ctx, world: world)
        drawTrack(&ctx, world: world, dimmed: dimmed)
        drawFloor(&ctx, world: world, size: size)

        if !dimmed { drawGuide(&ctx, world: world) }

        // Painter's order along the ring so lower buckets overlap higher ones.
        for bucket in world.buckets.sorted(by: { $0.position.y < $1.position.y }) {
            drawBucket(&ctx, bucket: bucket, world: world)
        }

        drawRipples(&ctx, world: world)
        drawBalls(&ctx, world: world)
        drawParticles(&ctx, world: world)
        drawDispenser(&ctx, world: world, dimmed: dimmed)

        if !dimmed { drawFloatingText(&ctx, world: world) }

        if world.screenFlash > 0.001 {
            var flash = ctx
            flash.blendMode = .plusLighter
            flash.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .color(Color.white.opacity(world.screenFlash * 0.5))
            )
        }
    }

    // MARK: Background

    private static func fillBackground(_ ctx: inout GraphicsContext, size: CGSize) {
        ctx.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(
                Theme.backgroundGradient,
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: size.height)
            )
        )
    }

    private static func drawStarField(_ ctx: inout GraphicsContext, world: GameWorld, dimmed: Bool) {
        let drift = world.ringAngle * 6
        for dot in world.starField {
            let y = dot.position.y + drift * dot.drift
            let wrapped = y.truncatingRemainder(dividingBy: max(1, world.layout.size.height))
            let point = CGPoint(x: dot.position.x, y: wrapped < 0 ? wrapped + world.layout.size.height : wrapped)
            let rect = CGRect(
                x: point.x - dot.radius,
                y: point.y - dot.radius,
                width: dot.radius * 2,
                height: dot.radius * 2
            )
            ctx.fill(
                Path(ellipseIn: rect),
                with: .color(Color.white.opacity(dot.brightness * (dimmed ? 0.5 : 1)))
            )
        }
    }

    private static func drawRingGlow(_ ctx: inout GraphicsContext, world: GameWorld) {
        let layout = world.layout
        let radius = layout.ringRadius * 1.9
        let rect = CGRect(
            x: layout.ringCenter.x - radius,
            y: layout.ringCenter.y - radius,
            width: radius * 2,
            height: radius * 2
        )
        var glow = ctx
        glow.blendMode = .plusLighter
        glow.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(
                Gradient(colors: [
                    Color(red: 0.30, green: 0.42, blue: 0.95).opacity(0.16 + 0.10 * world.ringPulse),
                    Color(red: 0.30, green: 0.42, blue: 0.95).opacity(0)
                ]),
                center: layout.ringCenter,
                startRadius: 0,
                endRadius: radius
            )
        )
    }

    private static func drawTrack(_ ctx: inout GraphicsContext, world: GameWorld, dimmed: Bool) {
        let layout = world.layout
        let rect = CGRect(
            x: layout.ringCenter.x - layout.ringRadius,
            y: layout.ringCenter.y - layout.ringRadius,
            width: layout.ringRadius * 2,
            height: layout.ringRadius * 2
        )
        let base = 0.10 + 0.22 * world.ringPulse
        ctx.stroke(
            Path(ellipseIn: rect),
            with: .color(Color.white.opacity(base)),
            style: StrokeStyle(lineWidth: 1.5, dash: [3, 9], dashPhase: world.ringAngle * layout.ringRadius)
        )

        // A hot arc that pulses through the ring when it is about to reverse.
        guard world.reverseWarning > 0.01, !dimmed else { return }
        ctx.stroke(
            Path(ellipseIn: rect),
            with: .color(Theme.danger.opacity(0.55 * world.reverseWarning)),
            style: StrokeStyle(lineWidth: 2.5 + 2 * world.reverseWarning, lineCap: .round)
        )
    }

    private static func drawFloor(_ ctx: inout GraphicsContext, world: GameWorld, size: CGSize) {
        let layout = world.layout
        let y = layout.floorY
        var line = Path()
        line.move(to: CGPoint(x: 0, y: y))
        line.addLine(to: CGPoint(x: size.width, y: y))
        ctx.stroke(line, with: .color(Color.white.opacity(0.12)), lineWidth: 1)

        ctx.fill(
            Path(CGRect(x: 0, y: y, width: size.width, height: max(0, size.height - y))),
            with: .linearGradient(
                Gradient(colors: [Color.white.opacity(0.05), Color.white.opacity(0)]),
                startPoint: CGPoint(x: 0, y: y),
                endPoint: CGPoint(x: 0, y: size.height)
            )
        )
    }

    // MARK: Aiming guide

    private static func drawGuide(_ ctx: inout GraphicsContext, world: GameWorld) {
        let layout = world.layout
        guard let prediction = world.prediction() else { return }

        var line = Path()
        line.move(to: CGPoint(x: prediction.crossing.x, y: layout.nozzleY + 6))
        line.addLine(to: prediction.crossing)
        ctx.stroke(
            line,
            with: .color(Color.white.opacity(0.13)),
            style: StrokeStyle(lineWidth: 1.5, dash: [2, 7])
        )

        guard world.spec.showGuide, world.phase == .playing else { return }

        // The reticle marks where a bucket has to be *right now* to be waiting
        // under the ball when it arrives. Line one up and tap.
        let marker = CGPoint.onCircle(
            center: layout.ringCenter,
            radius: layout.ringRadius,
            angle: prediction.requiredAngle
        )
        let breathe = 1 + 0.12 * sin(world.elapsed * 6)
        let radius = layout.halfOuter * 0.85 * breathe

        ctx.stroke(
            Path(ellipseIn: CGRect(x: marker.x - radius, y: marker.y - radius, width: radius * 2, height: radius * 2)),
            with: .color(Theme.gold.opacity(0.55)),
            style: StrokeStyle(lineWidth: 2, dash: [5, 5])
        )
        let dot = radius * 0.16
        ctx.fill(
            Path(ellipseIn: CGRect(x: marker.x - dot, y: marker.y - dot, width: dot * 2, height: dot * 2)),
            with: .color(Theme.gold.opacity(0.85))
        )
    }

    // MARK: Buckets

    private static func drawBucket(_ ctx: inout GraphicsContext, bucket: Bucket, world: GameWorld) {
        let layout = world.layout
        let color = Theme.bucketColor(bucket.colorIndex)
        let halfMouth = layout.halfMouth
        let halfOuter = layout.halfOuter
        let depth = layout.depth
        let wall = layout.wall

        var body = ctx
        body.translateBy(x: bucket.position.x, y: bucket.position.y)
        body.scaleBy(x: 1 + 0.08 * bucket.squash, y: 1 - 0.11 * bucket.squash)

        // Glow pad underneath, brighter as the bucket fills.
        let fillRatio = CGFloat(bucket.contents.count) / CGFloat(max(1, world.spec.capacity))
        let glowRadius = halfOuter * 2.4
        var glow = body
        glow.blendMode = .plusLighter
        glow.fill(
            Path(ellipseIn: CGRect(x: -glowRadius, y: -glowRadius * 0.8, width: glowRadius * 2, height: glowRadius * 1.6)),
            with: .radialGradient(
                Gradient(colors: [
                    color.opacity(0.14 + 0.20 * fillRatio + 0.30 * bucket.flash),
                    color.opacity(0)
                ]),
                center: .zero,
                startRadius: 0,
                endRadius: glowRadius
            )
        )

        // Contents, clipped to the interior so they read as being *inside*.
        var interior = body
        interior.clip(to: Path(CGRect(
            x: -halfMouth,
            y: -depth / 2 - layout.ballRadius,
            width: halfMouth * 2,
            height: depth - wall + layout.ballRadius
        )))
        for content in bucket.contents {
            let target = layout.slotOffset(content.slot)
            let t = easeOutBack(content.settle)
            let point = CGPoint(
                x: lerp(content.entry.x, target.x, easeOutCubic(content.settle)),
                y: lerp(content.entry.y, target.y, t)
            )
            drawSphere(&interior, center: point, radius: layout.ballRadius * 0.92, color: color, alpha: 1)
        }

        let cup = cupPath(halfMouth: halfMouth, halfOuter: halfOuter, depth: depth, wall: wall)
        body.fill(
            cup,
            with: .linearGradient(
                Gradient(colors: [
                    color.opacity(0.98),
                    color.opacity(0.62)
                ]),
                startPoint: CGPoint(x: 0, y: -depth / 2),
                endPoint: CGPoint(x: 0, y: depth / 2)
            )
        )

        if bucket.flash > 0.01 {
            body.fill(cup, with: .color(Color.white.opacity(bucket.flash * 0.75)))
        }

        // Rim highlight along the top of both walls.
        var rim = Path()
        rim.move(to: CGPoint(x: -halfOuter + 1, y: -depth / 2 + 1.2))
        rim.addLine(to: CGPoint(x: -halfMouth - 1, y: -depth / 2 + 1.2))
        rim.move(to: CGPoint(x: halfMouth + 1, y: -depth / 2 + 1.2))
        rim.addLine(to: CGPoint(x: halfOuter - 1, y: -depth / 2 + 1.2))
        body.stroke(rim, with: .color(Color.white.opacity(0.7)), style: StrokeStyle(lineWidth: 2, lineCap: .round))

        // "One more and it pops" tell.
        if bucket.contents.count == world.spec.capacity - 1, bucket.clearTimer == nil {
            let breathe = 0.35 + 0.35 * (0.5 + 0.5 * sin(world.elapsed * 9))
            body.stroke(cup, with: .color(Color.white.opacity(breathe)), lineWidth: 1.6)
        }
    }

    /// A closed U: down the outside, around the base, up the far wall, then back
    /// down the inside face. Non-zero fill gives clean walls and an open mouth.
    private static func cupPath(halfMouth: CGFloat, halfOuter: CGFloat, depth: CGFloat, wall: CGFloat) -> Path {
        let outerCorner = min(wall * 2.2, depth * 0.34)
        let innerCorner = min(wall * 1.4, halfMouth * 0.5)
        let top = -depth / 2
        let bottom = depth / 2
        let innerBottom = bottom - wall

        var path = Path()
        path.move(to: CGPoint(x: -halfOuter, y: top))
        path.addLine(to: CGPoint(x: -halfOuter, y: bottom - outerCorner))
        path.addQuadCurve(
            to: CGPoint(x: -halfOuter + outerCorner, y: bottom),
            control: CGPoint(x: -halfOuter, y: bottom)
        )
        path.addLine(to: CGPoint(x: halfOuter - outerCorner, y: bottom))
        path.addQuadCurve(
            to: CGPoint(x: halfOuter, y: bottom - outerCorner),
            control: CGPoint(x: halfOuter, y: bottom)
        )
        path.addLine(to: CGPoint(x: halfOuter, y: top))
        path.addLine(to: CGPoint(x: halfMouth, y: top))
        path.addLine(to: CGPoint(x: halfMouth, y: innerBottom - innerCorner))
        path.addQuadCurve(
            to: CGPoint(x: halfMouth - innerCorner, y: innerBottom),
            control: CGPoint(x: halfMouth, y: innerBottom)
        )
        path.addLine(to: CGPoint(x: -halfMouth + innerCorner, y: innerBottom))
        path.addQuadCurve(
            to: CGPoint(x: -halfMouth, y: innerBottom - innerCorner),
            control: CGPoint(x: -halfMouth, y: innerBottom)
        )
        path.addLine(to: CGPoint(x: -halfMouth, y: top))
        path.closeSubpath()
        return path
    }

    // MARK: Balls

    private static func drawBalls(_ ctx: inout GraphicsContext, world: GameWorld) {
        for ball in world.balls {
            let alpha = clamp(ball.fade, 0, 1)

            if ball.trail.count > 1 {
                var trail = ctx
                trail.blendMode = .plusLighter
                let count = ball.trail.count
                for (index, point) in ball.trail.enumerated() {
                    let t = CGFloat(index) / CGFloat(count - 1)
                    let radius = ball.radius * (0.22 + 0.55 * t)
                    trail.fill(
                        Path(ellipseIn: CGRect(
                            x: point.x - radius, y: point.y - radius,
                            width: radius * 2, height: radius * 2
                        )),
                        with: .color(Theme.ball.opacity(0.16 * t * alpha))
                    )
                }
            }

            var glow = ctx
            glow.blendMode = .plusLighter
            let glowRadius = ball.radius * 2.6
            glow.fill(
                Path(ellipseIn: CGRect(
                    x: ball.position.x - glowRadius, y: ball.position.y - glowRadius,
                    width: glowRadius * 2, height: glowRadius * 2
                )),
                with: .radialGradient(
                    Gradient(colors: [Theme.ball.opacity(0.22 * alpha), Theme.ball.opacity(0)]),
                    center: ball.position,
                    startRadius: 0,
                    endRadius: glowRadius
                )
            )

            drawSphere(&ctx, center: ball.position, radius: ball.radius, color: Theme.ball, alpha: alpha)
        }
    }

    private static func drawSphere(_ ctx: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color, alpha: CGFloat) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        ctx.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(
                Gradient(colors: [
                    Color.white.opacity(0.95 * alpha),
                    color.opacity(0.98 * alpha),
                    color.opacity(0.72 * alpha)
                ]),
                center: CGPoint(x: center.x - radius * 0.32, y: center.y - radius * 0.36),
                startRadius: 0,
                endRadius: radius * 1.5
            )
        )
        let spec = radius * 0.24
        ctx.fill(
            Path(ellipseIn: CGRect(
                x: center.x - radius * 0.38 - spec,
                y: center.y - radius * 0.44 - spec,
                width: spec * 2, height: spec * 2
            )),
            with: .color(Color.white.opacity(0.85 * alpha))
        )
    }

    // MARK: Effects

    private static func drawParticles(_ ctx: inout GraphicsContext, world: GameWorld) {
        var layer = ctx
        layer.blendMode = .plusLighter

        for particle in world.particles {
            let t = clamp(particle.life / particle.maxLife, 0, 1)
            switch particle.kind {
            case .spark, .dust:
                let radius = particle.size * (0.4 + 0.6 * t)
                layer.fill(
                    Path(ellipseIn: CGRect(
                        x: particle.position.x - radius, y: particle.position.y - radius,
                        width: radius * 2, height: radius * 2
                    )),
                    with: .color(particle.color.opacity(t))
                )
            case .confetti:
                var piece = ctx
                piece.translateBy(x: particle.position.x, y: particle.position.y)
                piece.rotate(by: .radians(Double(particle.spin)))
                piece.scaleBy(x: 1, y: max(0.25, abs(cos(particle.spin * 1.7))))
                piece.fill(
                    Path(roundedRect: CGRect(
                        x: -particle.size / 2, y: -particle.size / 4,
                        width: particle.size, height: particle.size / 2
                    ), cornerRadius: particle.size * 0.14),
                    with: .color(particle.color.opacity(min(1, t * 2.2)))
                )
            }
        }
    }

    private static func drawRipples(_ ctx: inout GraphicsContext, world: GameWorld) {
        var layer = ctx
        layer.blendMode = .plusLighter
        for ripple in world.ripples {
            let t = 1 - clamp(ripple.life / ripple.maxLife, 0, 1)
            let radius = lerp(ripple.startRadius, ripple.endRadius, easeOutCubic(t))
            layer.stroke(
                Path(ellipseIn: CGRect(
                    x: ripple.center.x - radius, y: ripple.center.y - radius,
                    width: radius * 2, height: radius * 2
                )),
                with: .color(ripple.color.opacity(0.55 * (1 - t))),
                lineWidth: ripple.width * (1 - t) + 0.5
            )
        }
    }

    private static func drawFloatingText(_ ctx: inout GraphicsContext, world: GameWorld) {
        for item in world.floats {
            let t = 1 - clamp(item.life / item.maxLife, 0, 1)
            let y = item.position.y - item.rise * easeOutCubic(t)
            let opacity = t < 0.15 ? t / 0.15 : 1 - easeInCubic((t - 0.15) / 0.85)
            let scale = 0.8 + 0.35 * easeOutBack(min(1, t * 4))
            ctx.draw(
                Text(item.text)
                    .font(Theme.display(item.size * scale))
                    .foregroundStyle(item.color.opacity(clamp(opacity, 0, 1))),
                at: CGPoint(x: item.position.x, y: y),
                anchor: .center
            )
        }
    }

    // MARK: Dispenser

    private static func drawDispenser(_ ctx: inout GraphicsContext, world: GameWorld, dimmed: Bool) {
        let layout = world.layout
        let x = world.nozzleX
        let y = layout.nozzleY
        let recoil = world.nozzleFlash * 4

        let bodyWidth = layout.mouthWidth * 1.15
        let bodyHeight = layout.depth * 0.72
        let bodyRect = CGRect(
            x: x - bodyWidth / 2,
            y: y - bodyHeight - 14 - recoil,
            width: bodyWidth,
            height: bodyHeight
        )

        // Hopper.
        ctx.fill(
            Path(roundedRect: bodyRect, cornerRadius: bodyHeight * 0.32),
            with: .linearGradient(
                Gradient(colors: [Theme.panelHi, Theme.panel]),
                startPoint: CGPoint(x: 0, y: bodyRect.minY),
                endPoint: CGPoint(x: 0, y: bodyRect.maxY)
            )
        )
        ctx.stroke(
            Path(roundedRect: bodyRect, cornerRadius: bodyHeight * 0.32),
            with: .color(Color.white.opacity(0.18)),
            lineWidth: 1.2
        )

        // Funnel down to the nozzle tip.
        let throat = layout.ballRadius * 1.5
        var funnel = Path()
        funnel.move(to: CGPoint(x: x - bodyWidth * 0.30, y: bodyRect.maxY - 1))
        funnel.addLine(to: CGPoint(x: x - throat, y: y - recoil))
        funnel.addLine(to: CGPoint(x: x + throat, y: y - recoil))
        funnel.addLine(to: CGPoint(x: x + bodyWidth * 0.30, y: bodyRect.maxY - 1))
        funnel.closeSubpath()
        ctx.fill(funnel, with: .color(Theme.panel))
        ctx.stroke(funnel, with: .color(Color.white.opacity(0.14)), lineWidth: 1.2)

        // Glowing tip, punched brighter on every drop.
        var tip = ctx
        tip.blendMode = .plusLighter
        let tipRadius = throat * (1.1 + world.nozzleFlash * 1.4)
        tip.fill(
            Path(ellipseIn: CGRect(
                x: x - tipRadius, y: y - recoil - tipRadius,
                width: tipRadius * 2, height: tipRadius * 2
            )),
            with: .radialGradient(
                Gradient(colors: [
                    Theme.ball.opacity(0.35 + 0.5 * world.nozzleFlash),
                    Theme.ball.opacity(0)
                ]),
                center: CGPoint(x: x, y: y - recoil),
                startRadius: 0,
                endRadius: tipRadius
            )
        )

        // A ball peeking out of the throat while there is still ammo.
        if dimmed || world.ammoLeft > 0 {
            drawSphere(
                &ctx,
                center: CGPoint(x: x, y: bodyRect.maxY - layout.ballRadius * 0.2),
                radius: layout.ballRadius * 0.9,
                color: Theme.ball,
                alpha: 0.9
            )
        }
    }
}
