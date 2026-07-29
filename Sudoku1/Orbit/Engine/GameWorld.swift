//
//  GameWorld.swift
//  Orbit Drop
//
//  The whole simulation. Deliberately *not* @Observable: the view steps it once
//  per frame inside a TimelineView and reads it straight afterwards, so there is
//  no per-frame SwiftUI invalidation and no "modifying state during view update".
//

import CoreGraphics
import Foundation
import SwiftUI

final class GameWorld {
    // MARK: Configuration

    let spec: LevelSpec
    /// Demo worlds autoplay behind the menu: no scoring, no ammo, no feedback.
    let demo: Bool
    private let haptics: HapticsService
    private let sound: SoundService

    // MARK: Timing

    private var lastTimestamp: TimeInterval = -1
    private(set) var elapsed: CGFloat = 0
    private(set) var phase: GamePhase = .intro
    private(set) var phaseTime: CGFloat = 0

    // MARK: World

    private(set) var layout = Layout()
    private(set) var buckets: [Bucket] = []
    private(set) var balls: [Ball] = []
    private(set) var particles: [Particle] = []
    private(set) var floats: [FloatText] = []
    private(set) var ripples: [Ripple] = []
    private(set) var starField: [StarDot] = []

    private(set) var ringAngle: CGFloat = 0
    private var direction: CGFloat = 1
    private var directionTarget: CGFloat = 1
    private var reverseTimer: CGFloat = 0
    private var reverseWarned = false
    private var spinUp: CGFloat = 0
    /// 0 -> 1 in the moments before the ring flips, for the on-screen warning.
    private(set) var reverseWarning: CGFloat = 0

    // MARK: Score

    private(set) var score = 0
    private(set) var landed = 0
    private(set) var missed = 0
    private(set) var combo = 0
    private(set) var bestCombo = 0
    private(set) var ammoLeft = 0
    private(set) var clears = 0

    // MARK: Feel

    private(set) var shake: CGFloat = 0
    private var shakeDirection = CGPoint(x: 1, y: 0)
    private var shakePhase: CGFloat = 0
    private(set) var comboPop: CGFloat = 0
    private(set) var nozzleFlash: CGFloat = 0
    private(set) var screenFlash: CGFloat = 0
    private(set) var ringPulse: CGFloat = 0

    private var dropCooldown: CGFloat = 0
    private var nextBallID = 0
    private var endBeat: CGFloat = 0
    private var starsFired = 0

    /// Populated the instant a level ends; the view commits it to the store.
    private(set) var result: LevelResult?
    var resultCommitted = false

    /// World times at which each results-card star lands.
    private static let starBeats: [CGFloat] = [0.70, 0.92, 1.14]
    private static let dropInterval: CGFloat = 0.16
    private static let overlayDelay: CGFloat = 0.35

    // MARK: Init

    init(spec: LevelSpec, demo: Bool, haptics: HapticsService, sound: SoundService) {
        self.spec = spec
        self.demo = demo
        self.haptics = haptics
        self.sound = sound
        buildBuckets()
    }

    private func buildBuckets() {
        buckets = (0..<spec.bucketCount).map { Bucket(index: $0, colorIndex: $0) }
        ammoLeft = demo ? Int.max : spec.ammo
    }

    // MARK: Derived state

    var overlayVisible: Bool {
        (phase == .complete || phase == .failed) && phaseTime >= GameWorld.overlayDelay
    }

    /// Time since the results card appeared, for deterministic entrance animation.
    var overlayTime: CGFloat { max(0, phaseTime - GameWorld.overlayDelay) }

    var comboMultiplier: Int { min(6, 1 + combo / 4) }

    var targetProgress: CGFloat {
        guard spec.target > 0, spec.target != .max else { return 0 }
        return clamp(CGFloat(landed) / CGFloat(spec.target), 0, 1)
    }

    var currentOmega: CGFloat {
        var omega = spec.baseSpeed
        if spec.wobble > 0 {
            omega *= 1 + spec.wobble * sin(elapsed * 1.9)
        }
        // A gentle squeeze as the level nears its target keeps the last few
        // balls tense instead of routine.
        omega *= 1 + 0.14 * targetProgress
        return omega * direction * spinUp
    }

    var nozzleX: CGFloat {
        guard spec.movingNozzle else { return layout.ringCenter.x }
        let amplitude = layout.ringRadius * 0.74
        return layout.ringCenter.x + amplitude * sin(elapsed * spec.nozzleSpeed * 2)
    }

    var nozzlePoint: CGPoint { CGPoint(x: nozzleX, y: layout.nozzleY) }

    var shakeOffset: CGPoint {
        guard shake > 0 else { return .zero }
        let amplitude = shake * shake * 11
        return shakeDirection * (sin(shakePhase) * amplitude)
    }

    // MARK: Frame entry point

    func step(now: TimeInterval, size: CGSize) {
        configure(size: size)
        guard layout.isValid else { return }

        if lastTimestamp < 0 { lastTimestamp = now }
        // Clamped so a stall (or coming back from the background) can never
        // teleport a ball through a bucket.
        let dt = clamp(CGFloat(now - lastTimestamp), 0, 1.0 / 24.0)
        lastTimestamp = now
        advance(dt: dt)
    }

    private func configure(size: CGSize) {
        guard size.width > 1, size.height > 1, size != layout.size else { return }
        layout = Layout.make(size: size, bucketCount: spec.bucketCount)
        positionBuckets(dt: 0)
        for index in buckets.indices {
            buckets[index].previousPosition = buckets[index].position
        }
        buildStarField()
    }

    private func advance(dt: CGFloat) {
        phaseTime += dt

        switch phase {
        case .paused:
            return
        case .intro:
            spinUp = smoothstep(phaseTime / 0.85)
            if phaseTime >= 1.0 {
                phase = .playing
                phaseTime = 0
                reverseTimer = spec.reversePeriod
            }
        case .playing:
            spinUp = 1
        case .complete, .failed:
            spinUp = max(0.22, spinUp - dt * 0.7)
        }

        elapsed += dt
        updateRing(dt: dt)
        positionBuckets(dt: dt)
        updateBucketState(dt: dt)

        if phase == .playing {
            dropCooldown -= dt
            if demo { autoPilot() }
        }

        updateBalls(dt: dt)
        updateEffects(dt: dt)

        if phase == .playing, !demo { checkEndConditions(dt: dt) }
        if phase == .complete { fireStarFeedback() }
    }

    // MARK: Ring

    private func updateRing(dt: CGFloat) {
        if spec.reverses, phase == .playing {
            reverseTimer -= dt
            if reverseTimer <= 0.55, !reverseWarned {
                reverseWarned = true
                if !demo {
                    haptics.reverseWarning()
                    sound.warn()
                }
            }
            if reverseTimer <= 0 {
                directionTarget = -directionTarget
                reverseTimer = spec.reversePeriod
                reverseWarned = false
            }
            reverseWarning = reverseTimer <= 0.55 ? clamp(1 - reverseTimer / 0.55, 0, 1) : 0
        }

        // Exponential approach glides through zero, so a flip reads as a
        // deceleration, a beat of stillness, then a spin the other way.
        direction += (directionTarget - direction) * min(1, dt * 5)
        ringAngle = (ringAngle + currentOmega * dt).truncatingRemainder(dividingBy: 2 * .pi)
    }

    private func positionBuckets(dt: CGFloat) {
        let count = buckets.count
        guard count > 0 else { return }
        let step = 2 * CGFloat.pi / CGFloat(count)
        let inverseDt = dt > 0 ? 1 / dt : 0

        for index in buckets.indices {
            buckets[index].previousPosition = buckets[index].position
            let angle = ringAngle + CGFloat(index) * step
            buckets[index].angle = angle
            buckets[index].position = .onCircle(
                center: layout.ringCenter,
                radius: layout.ringRadius,
                angle: angle
            )
            buckets[index].velocity = (buckets[index].position - buckets[index].previousPosition) * inverseDt
        }
    }

    private func updateBucketState(dt: CGFloat) {
        for index in buckets.indices {
            buckets[index].flash = max(0, buckets[index].flash - dt * 3.2)
            buckets[index].squash = max(0, buckets[index].squash - dt * 4.0)

            for slot in buckets[index].contents.indices {
                buckets[index].contents[slot].settle = min(1, buckets[index].contents[slot].settle + dt * 5.5)
            }

            if let timer = buckets[index].clearTimer {
                let remaining = timer - dt
                if remaining <= 0 {
                    performClear(at: index)
                } else {
                    buckets[index].clearTimer = remaining
                }
            }
        }
    }

    // MARK: Input

    func drop() {
        guard phase == .playing else { return }
        guard dropCooldown <= 0 else { return }
        guard demo || ammoLeft > 0 else { return }

        dropCooldown = GameWorld.dropInterval
        if !demo { ammoLeft -= 1 }

        let origin = nozzlePoint
        var ball = Ball(
            id: nextBallID,
            position: origin,
            previousPosition: origin,
            velocity: CGPoint(x: 0, y: 40),
            radius: layout.ballRadius
        )
        ball.trail = [origin]
        nextBallID += 1
        balls.append(ball)

        nozzleFlash = 1
        if !demo {
            haptics.drop()
            sound.drop()
        }
    }

    func pause() {
        guard phase == .playing || phase == .intro else { return }
        phase = .paused
        phaseTime = 0
    }

    func resume() {
        guard phase == .paused else { return }
        phase = .playing
        phaseTime = 0
        lastTimestamp = -1
    }

    func restart() {
        balls.removeAll()
        particles.removeAll()
        floats.removeAll()
        ripples.removeAll()
        buildBuckets()
        positionBuckets(dt: 0)
        for index in buckets.indices { buckets[index].previousPosition = buckets[index].position }

        phase = .intro
        phaseTime = 0
        elapsed = 0
        lastTimestamp = -1
        ringAngle = 0
        direction = 1
        directionTarget = 1
        reverseTimer = spec.reversePeriod
        reverseWarned = false
        reverseWarning = 0
        spinUp = 0

        score = 0
        landed = 0
        missed = 0
        combo = 0
        bestCombo = 0
        clears = 0
        dropCooldown = 0
        endBeat = 0
        starsFired = 0
        shake = 0
        comboPop = 0
        nozzleFlash = 0
        screenFlash = 0
        ringPulse = 0
        result = nil
        resultCommitted = false
    }

    // MARK: Balls

    private func updateBalls(dt: CGFloat) {
        guard !balls.isEmpty else { return }

        var index = 0
        while index < balls.count {
            var ball = balls[index]
            ball.previousPosition = ball.position
            ball.velocity.y += layout.gravity * dt
            ball.velocity.x *= 1 - min(1, dt * 0.7)
            ball.position += ball.velocity * dt
            ball.age += dt

            ball.trailTimer -= dt
            if ball.trailTimer <= 0 {
                ball.trail.append(ball.position)
                if ball.trail.count > 9 { ball.trail.removeFirst() }
                ball.trailTimer = 0.016
            }

            if !ball.dying, resolveBuckets(&ball) {
                balls.remove(at: index)
                continue
            }

            resolveWalls(&ball)
            resolveFloor(&ball)

            if ball.dying {
                ball.fade -= dt / 0.45
                if ball.fade <= 0 {
                    balls.remove(at: index)
                    continue
                }
            }

            balls[index] = ball
            index += 1
        }
    }

    /// Returns true when the ball was caught and should be removed.
    private func resolveBuckets(_ ball: inout Ball) -> Bool {
        let halfMouth = layout.halfMouth
        let halfOuter = layout.halfOuter
        let depth = layout.depth
        let wall = layout.wall
        let radius = ball.radius
        let mouthY = -depth / 2

        for index in buckets.indices {
            let bucket = buckets[index]

            // Broad phase — generous enough to cover a full frame of travel.
            if abs(ball.position.x - bucket.position.x) > halfOuter + radius + 6 { continue }
            if abs(ball.position.y - bucket.position.y) > depth + radius + 80 { continue }

            let accepting = bucket.contents.count < spec.capacity && bucket.clearTimer == nil
            if accepting, ball.velocity.y > 0 {
                // Swept test against the mouth plane, both endpoints taken in the
                // bucket's own frame so a fast-moving bucket stays honest.
                let currentY = (ball.position.y - bucket.position.y) + radius
                let previousY = (ball.previousPosition.y - bucket.previousPosition.y) + radius

                if previousY <= mouthY, currentY > mouthY {
                    let span = currentY - previousY
                    let t = span > 0.0001 ? clamp((mouthY - previousY) / span, 0, 1) : 0
                    let previousX = ball.previousPosition.x - bucket.previousPosition.x
                    let currentX = ball.position.x - bucket.position.x
                    let crossing = lerp(previousX, currentX, t)

                    if abs(crossing) <= halfMouth - radius * 0.45 {
                        catchBall(in: index, crossing: crossing)
                        return true
                    }
                }
            }

            // Solid geometry: two walls and a base. Hitting the top of a wall is
            // the rim clang, and it falls out of the same maths for free.
            let leftWall = CGPoint(x: bucket.position.x - (halfMouth + wall / 2), y: bucket.position.y)
            let rightWall = CGPoint(x: bucket.position.x + (halfMouth + wall / 2), y: bucket.position.y)
            let base = CGPoint(x: bucket.position.x, y: bucket.position.y + depth / 2 - wall / 2)
            let wallHalf = CGSize(width: wall / 2, height: depth / 2)
            let baseHalf = CGSize(width: halfOuter, height: wall / 2)

            var impact: CGFloat = 0
            impact = max(impact, resolveBox(&ball, center: leftWall, half: wallHalf, boxVelocity: bucket.velocity))
            impact = max(impact, resolveBox(&ball, center: rightWall, half: wallHalf, boxVelocity: bucket.velocity))
            impact = max(impact, resolveBox(&ball, center: base, half: baseHalf, boxVelocity: bucket.velocity))

            if impact > 160, !ball.dying, !demo {
                haptics.rim()
                sound.rim()
            }
        }
        return false
    }

    /// Circle vs axis-aligned box. Returns the impact speed, or 0 for no contact.
    private func resolveBox(_ ball: inout Ball, center: CGPoint, half: CGSize, boxVelocity: CGPoint) -> CGFloat {
        let delta = ball.position - center
        let closest = CGPoint(
            x: clamp(delta.x, -half.width, half.width),
            y: clamp(delta.y, -half.height, half.height)
        )
        var offset = delta - closest
        var distance = offset.length

        if distance >= ball.radius { return 0 }

        if distance < 0.0001 {
            // Centre is inside the box; push out along the shallowest axis.
            let overlapX = half.width - abs(delta.x)
            let overlapY = half.height - abs(delta.y)
            if overlapX < overlapY {
                offset = CGPoint(x: delta.x >= 0 ? 1 : -1, y: 0)
            } else {
                offset = CGPoint(x: 0, y: delta.y >= 0 ? 1 : -1)
            }
            distance = 0.0001
        }

        let normal = offset * (1 / distance)
        ball.position = center + closest + normal * ball.radius

        let relative = ball.velocity - boxVelocity
        let normalSpeed = relative.dot(normal)
        guard normalSpeed < 0 else { return 0 }

        let restitution: CGFloat = 0.42
        let reflected = relative - normal * (normalSpeed * (1 + restitution))
        ball.velocity = reflected * 0.97 + boxVelocity
        return -normalSpeed
    }

    private func resolveWalls(_ ball: inout Ball) {
        let radius = ball.radius
        if ball.position.x - radius < 0 {
            ball.position.x = radius
            ball.velocity.x = abs(ball.velocity.x) * 0.5
        } else if ball.position.x + radius > layout.size.width {
            ball.position.x = layout.size.width - radius
            ball.velocity.x = -abs(ball.velocity.x) * 0.5
        }
    }

    private func resolveFloor(_ ball: inout Ball) {
        guard ball.position.y + ball.radius >= layout.floorY else { return }
        ball.position.y = layout.floorY - ball.radius
        let impact = ball.velocity.y
        ball.velocity.y = -abs(ball.velocity.y) * 0.30
        ball.velocity.x *= 0.62

        guard !ball.counted else { return }
        ball.counted = true
        ball.dying = true
        registerMiss(at: ball.position, impact: impact)
    }

    // MARK: Scoring events

    private func catchBall(in index: Int, crossing: CGFloat) {
        let slot = buckets[index].contents.count
        buckets[index].contents.append(
            SettledBall(slot: slot, entry: CGPoint(x: crossing, y: -layout.depth / 2))
        )
        buckets[index].squash = 1
        buckets[index].flash = max(buckets[index].flash, 0.5)

        let bucket = buckets[index]
        let color = Theme.bucketColor(bucket.colorIndex)
        spawnSparks(at: CGPoint(x: bucket.position.x + crossing, y: bucket.position.y - layout.depth / 2),
                    color: color, count: 9, speed: 150)

        if buckets[index].contents.count >= spec.capacity {
            buckets[index].clearTimer = 0.13
        }

        guard !demo else { return }

        landed += 1
        combo += 1
        bestCombo = max(bestCombo, combo)
        comboPop = 1
        ringPulse = 1

        let perfect = abs(crossing) < layout.mouthWidth * 0.17
        let multiplier = comboMultiplier
        let points = (perfect ? 150 : 100) * multiplier
        score += points

        haptics.caught(combo: combo, perfect: perfect)
        sound.caught(combo: combo, perfect: perfect)

        floats.append(FloatText(
            position: CGPoint(x: bucket.position.x, y: bucket.position.y - layout.depth * 0.9),
            text: "+\(points)",
            life: 0.85,
            maxLife: 0.85,
            color: perfect ? Theme.gold : Theme.ink,
            size: perfect ? 24 : 19,
            rise: 52
        ))

        if perfect {
            floats.append(FloatText(
                position: CGPoint(x: bucket.position.x, y: bucket.position.y - layout.depth * 1.5),
                text: "PERFECT",
                life: 0.7,
                maxLife: 0.7,
                color: Theme.gold,
                size: 15,
                rise: 34
            ))
            ripples.append(Ripple(
                center: bucket.position,
                life: 0.5, maxLife: 0.5,
                startRadius: layout.halfOuter,
                endRadius: layout.halfOuter * 3.2,
                width: 3,
                color: Theme.gold
            ))
        }

        addShake(perfect ? 0.42 : 0.28, direction: CGPoint(x: 0, y: 1))
    }

    private func performClear(at index: Int) {
        var bucket = buckets[index]
        let color = Theme.bucketColor(bucket.colorIndex)

        for content in bucket.contents {
            let offset = layout.slotOffset(content.slot)
            let origin = bucket.position + offset
            spawnSparks(at: origin, color: color, count: 12, speed: 300)
        }

        bucket.contents.removeAll()
        bucket.clearTimer = nil
        bucket.flash = 1
        bucket.squash = 1
        buckets[index] = bucket

        ripples.append(Ripple(
            center: bucket.position,
            life: 0.62, maxLife: 0.62,
            startRadius: layout.halfOuter * 0.6,
            endRadius: layout.halfOuter * 5,
            width: 5,
            color: color
        ))

        guard !demo else { return }

        clears += 1
        let bonus = 250 * comboMultiplier
        score += bonus

        floats.append(FloatText(
            position: CGPoint(x: bucket.position.x, y: bucket.position.y - layout.depth * 1.3),
            text: "CLEAR +\(bonus)",
            life: 1.0,
            maxLife: 1.0,
            color: color,
            size: 22,
            rise: 66
        ))

        haptics.bucketClear()
        sound.clear()
        addShake(1.0, direction: CGPoint(x: 0.4, y: 1))
        screenFlash = 0.30
        ringPulse = 1
    }

    private func registerMiss(at position: CGPoint, impact: CGFloat) {
        spawnDust(at: position, strength: clamp(impact / 900, 0.3, 1))
        guard !demo else { return }

        missed += 1
        combo = 0
        haptics.miss()
        sound.miss()
        addShake(0.45, direction: CGPoint(x: 0, y: 1))

        floats.append(FloatText(
            position: CGPoint(x: position.x, y: position.y - 26),
            text: "MISS",
            life: 0.6,
            maxLife: 0.6,
            color: Theme.danger,
            size: 17,
            rise: 30
        ))
    }

    // MARK: Level end

    private func checkEndConditions(dt: CGFloat) {
        if landed >= spec.target {
            finish(success: true)
            return
        }
        if ammoLeft <= 0, balls.isEmpty {
            endBeat += dt
            if endBeat >= 0.35 { finish(success: false) }
        }
    }

    private func finish(success: Bool) {
        phase = success ? .complete : .failed
        phaseTime = 0
        starsFired = 0

        var bonus = 0
        var stars = 0
        if success {
            bonus = ammoLeft * 40 + bestCombo * 15 + clears * 100
            score += bonus
            stars = spec.stars(forMisses: missed)
        }

        result = LevelResult(
            level: spec.index,
            score: score,
            stars: stars,
            caught: landed,
            target: spec.target,
            missed: missed,
            bestCombo: bestCombo,
            ammoLeft: ammoLeft,
            bonus: bonus,
            clears: clears,
            success: success
        )

        if success {
            spawnConfetti()
            haptics.win()
            sound.win()
            screenFlash = 0.45
            addShake(0.8, direction: CGPoint(x: 0.6, y: 1))
        } else {
            haptics.lose()
            sound.lose()
        }
    }

    private func fireStarFeedback() {
        guard let result, result.stars > 0 else { return }
        while starsFired < result.stars,
              starsFired < GameWorld.starBeats.count,
              phaseTime >= GameWorld.starBeats[starsFired] {
            haptics.star(starsFired)
            sound.star(starsFired)
            starsFired += 1
        }
    }

    // MARK: Effects

    private func updateEffects(dt: CGFloat) {
        shake = max(0, shake - dt * 2.6)
        shakePhase += dt * 58
        comboPop = max(0, comboPop - dt * 2.4)
        nozzleFlash = max(0, nozzleFlash - dt * 4.5)
        screenFlash = max(0, screenFlash - dt * 2.2)
        ringPulse = max(0, ringPulse - dt * 2.8)

        var particleIndex = 0
        while particleIndex < particles.count {
            particles[particleIndex].life -= dt
            if particles[particleIndex].life <= 0 {
                particles.remove(at: particleIndex)
                continue
            }
            particles[particleIndex].velocity.y += layout.gravity * 0.45 * particles[particleIndex].gravity * dt
            particles[particleIndex].velocity = particles[particleIndex].velocity * (1 - min(1, dt * 1.1))
            particles[particleIndex].position += particles[particleIndex].velocity * dt
            particles[particleIndex].spin += particles[particleIndex].spinVelocity * dt
            particleIndex += 1
        }

        var floatIndex = 0
        while floatIndex < floats.count {
            floats[floatIndex].life -= dt
            if floats[floatIndex].life <= 0 {
                floats.remove(at: floatIndex)
                continue
            }
            floatIndex += 1
        }

        var rippleIndex = 0
        while rippleIndex < ripples.count {
            ripples[rippleIndex].life -= dt
            if ripples[rippleIndex].life <= 0 {
                ripples.remove(at: rippleIndex)
                continue
            }
            rippleIndex += 1
        }
    }

    private func addShake(_ amount: CGFloat, direction: CGPoint) {
        let length = direction.length
        guard length > 0 else { return }
        shakeDirection = direction * (1 / length)
        shakePhase = 0
        shake = min(1.2, shake + amount)
    }

    private func spawnSparks(at position: CGPoint, color: Color, count: Int, speed: CGFloat) {
        guard particles.count < 260 else { return }
        for _ in 0..<count {
            let angle = CGFloat.random(in: 0..<(2 * .pi))
            let magnitude = speed * CGFloat.random(in: 0.35...1.15)
            let life = CGFloat.random(in: 0.28...0.6)
            particles.append(Particle(
                position: position,
                velocity: CGPoint(x: cos(angle) * magnitude, y: sin(angle) * magnitude - speed * 0.35),
                life: life,
                maxLife: life,
                size: layout.ballRadius * CGFloat.random(in: 0.18...0.42),
                color: color,
                kind: .spark,
                gravity: 0.7
            ))
        }
    }

    private func spawnDust(at position: CGPoint, strength: CGFloat) {
        guard particles.count < 260 else { return }
        let count = Int(6 + 8 * strength)
        for _ in 0..<count {
            let angle = CGFloat.random(in: (-CGFloat.pi)...0)
            let magnitude = 180 * strength * CGFloat.random(in: 0.4...1.2)
            let life = CGFloat.random(in: 0.25...0.5)
            particles.append(Particle(
                position: position,
                velocity: CGPoint(x: cos(angle) * magnitude, y: sin(angle) * magnitude * 0.55),
                life: life,
                maxLife: life,
                size: layout.ballRadius * CGFloat.random(in: 0.2...0.5),
                color: Color.white.opacity(0.5),
                kind: .dust,
                gravity: 0.25
            ))
        }
    }

    private func spawnConfetti() {
        let width = layout.size.width
        for _ in 0..<90 {
            let life = CGFloat.random(in: 1.4...2.6)
            particles.append(Particle(
                position: CGPoint(x: CGFloat.random(in: 0...width), y: CGFloat.random(in: -120...(-10))),
                velocity: CGPoint(x: CGFloat.random(in: -70...70), y: CGFloat.random(in: 80...260)),
                life: life,
                maxLife: life,
                size: CGFloat.random(in: 5...11),
                color: Theme.bucketColor(Int.random(in: 0..<Theme.bucketPalette.count)),
                kind: .confetti,
                spin: CGFloat.random(in: 0..<(2 * .pi)),
                spinVelocity: CGFloat.random(in: -7...7),
                gravity: 0.14
            ))
        }
    }

    private func buildStarField() {
        var random = SeededRandom(seed: 0x0B17_D200)
        starField = (0..<70).map { _ in
            StarDot(
                position: CGPoint(
                    x: random.range(0, layout.size.width),
                    y: random.range(0, layout.size.height)
                ),
                radius: random.range(0.6, 1.9),
                brightness: random.range(0.10, 0.42),
                drift: random.range(0.2, 1.0)
            )
        }
    }

    // MARK: Aiming assist

    /// Where a ball dropped now would meet the ring, and the ring angle a bucket
    /// must currently sit at to arrive there at the same moment.
    func prediction() -> DropPrediction? {
        guard layout.isValid else { return nil }
        let center = layout.ringCenter
        let radius = layout.ringRadius
        let dx = nozzleX - center.x
        guard abs(dx) < radius * 0.94 else { return nil }

        let dy = (radius * radius - dx * dx).squareRoot()
        let landingAngle = atan2(dx, dy)
        let mouthY = center.y - dy - layout.depth * 0.5
        let fall = mouthY - layout.nozzleY
        guard fall > 0, layout.gravity > 0 else { return nil }

        let v0: CGFloat = 40
        let time = (-v0 + (v0 * v0 + 2 * layout.gravity * fall).squareRoot()) / layout.gravity

        return DropPrediction(
            crossing: CGPoint(x: nozzleX, y: mouthY),
            requiredAngle: landingAngle - currentOmega * time,
            fallTime: time
        )
    }

    /// Drives the menu's background demo. Drops whenever a bucket is sweeping
    /// through the angle that would put it under the ball on arrival.
    private func autoPilot() {
        guard dropCooldown <= 0, let prediction = prediction() else { return }
        let window = abs(currentOmega) * (1.0 / 60.0) + 0.02
        for bucket in buckets where bucket.contents.count < spec.capacity {
            if abs(angleDelta(bucket.angle, prediction.requiredAngle)) < window {
                drop()
                return
            }
        }
    }
}
