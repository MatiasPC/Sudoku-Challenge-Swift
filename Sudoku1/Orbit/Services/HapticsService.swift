//
//  HapticsService.swift
//  Orbit Drop
//
//  Core Haptics patterns tuned per game event. Every call is best-effort: on a
//  device without the Taptic Engine (or if the engine dies) it silently falls
//  back to UIKit feedback generators, and failing that, to nothing at all.
//

import CoreGraphics
import CoreHaptics
import Foundation
import UIKit

final class HapticsService {
    private var engine: CHHapticEngine?
    private var supportsHaptics = false
    private var needsRestart = false
    private var prepared = false

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private let notifier = UINotificationFeedbackGenerator()

    var enabled = true

    // MARK: Lifecycle

    func prepare() {
        guard !prepared else { return }
        prepared = true
        supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics

        guard supportsHaptics else {
            lightImpact.prepare()
            mediumImpact.prepare()
            return
        }

        do {
            let engine = try CHHapticEngine()
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = true
            engine.stoppedHandler = { [weak self] _ in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.needsRestart = true }
                }
            }
            engine.resetHandler = { [weak self] in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.needsRestart = true }
                }
            }
            try engine.start()
            self.engine = engine
        } catch {
            supportsHaptics = false
            lightImpact.prepare()
            mediumImpact.prepare()
        }
    }

    /// Warms the engine up so the first tap of a level is not late.
    func wake() {
        guard enabled else { return }
        if supportsHaptics {
            ensureRunning()
        } else {
            lightImpact.prepare()
            mediumImpact.prepare()
        }
    }

    func stop() {
        engine?.stop(completionHandler: nil)
        needsRestart = true
    }

    private func ensureRunning() {
        guard let engine else { return }
        guard needsRestart else { return }
        needsRestart = false
        try? engine.start()
    }

    // MARK: Primitives

    private func play(_ events: [CHHapticEvent], curves: [CHHapticParameterCurve] = []) {
        guard enabled, supportsHaptics, let engine else { return }
        ensureRunning()
        do {
            let pattern = try CHHapticPattern(events: events, parameterCurves: curves)
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            needsRestart = true
        }
    }

    private func transient(_ intensity: Float, _ sharpness: Float, at time: TimeInterval = 0) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: clamp(intensity, 0, 1)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: clamp(sharpness, 0, 1))
            ],
            relativeTime: time
        )
    }

    private func continuous(_ intensity: Float, _ sharpness: Float, at time: TimeInterval, duration: TimeInterval) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: clamp(intensity, 0, 1)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: clamp(sharpness, 0, 1))
            ],
            relativeTime: time,
            duration: duration
        )
    }

    private func fallback(_ generator: UIImpactFeedbackGenerator, intensity: CGFloat = 1) {
        guard enabled, !supportsHaptics else { return }
        generator.impactOccurred(intensity: clamp(intensity, 0.1, 1))
    }

    // MARK: Game events

    /// The tap that releases a ball. Deliberately tiny — it fires constantly.
    func drop() {
        guard enabled else { return }
        play([transient(0.34, 0.72)])
        fallback(lightImpact, intensity: 0.45)
    }

    /// A ball landing in a bucket. Intensity and sharpness both climb with the
    /// combo so a hot streak physically feels hotter in the hand.
    func caught(combo: Int, perfect: Bool) {
        guard enabled else { return }
        let heat = Float(clamp(CGFloat(combo) / 14.0, 0, 1))
        let intensity = 0.52 + 0.44 * heat
        let sharpness = 0.42 + 0.40 * heat

        if perfect {
            // Two beats a hair apart read as a crisp double-click, not a buzz.
            play([
                transient(min(1, intensity + 0.15), min(1, sharpness + 0.20)),
                transient(min(1, intensity + 0.05), 0.95, at: 0.055)
            ])
            fallback(rigidImpact)
        } else {
            play([transient(intensity, sharpness)])
            fallback(mediumImpact, intensity: CGFloat(intensity))
        }
    }

    /// Ball clanging off a bucket rim.
    func rim() {
        guard enabled else { return }
        play([transient(0.28, 0.98)])
        fallback(lightImpact, intensity: 0.35)
    }

    /// Ball hitting the floor. Dull and low — the opposite of a catch.
    func miss() {
        guard enabled else { return }
        play([
            continuous(0.55, 0.05, at: 0, duration: 0.16),
            transient(0.30, 0.10, at: 0.02)
        ])
        fallback(mediumImpact, intensity: 0.7)
    }

    /// A bucket filling up and popping. The big one.
    func bucketClear() {
        guard enabled else { return }
        var events: [CHHapticEvent] = [
            continuous(0.85, 0.30, at: 0, duration: 0.22),
            transient(1.0, 0.55, at: 0)
        ]
        for i in 0..<3 {
            events.append(transient(0.75 - Float(i) * 0.15, 0.75 + Float(i) * 0.08, at: 0.075 + 0.055 * Double(i)))
        }
        let curve = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                .init(relativeTime: 0, value: 1.0),
                .init(relativeTime: 0.22, value: 0.0)
            ],
            relativeTime: 0
        )
        play(events, curves: [curve])
        fallback(rigidImpact)
    }

    /// Fires 0.55s before the ring flips direction, as a fair warning.
    func reverseWarning() {
        guard enabled else { return }
        play([
            transient(0.30, 0.85),
            transient(0.30, 0.85, at: 0.11)
        ])
        fallback(lightImpact, intensity: 0.4)
    }

    /// One per star as it lands on the results card.
    func star(_ index: Int) {
        guard enabled else { return }
        let intensity = Float(0.65 + 0.12 * Double(index))
        play([
            transient(intensity, 0.55 + Float(index) * 0.15),
            transient(intensity * 0.6, 0.90, at: 0.06)
        ])
        fallback(rigidImpact, intensity: CGFloat(intensity))
    }

    func win() {
        guard enabled else { return }
        var events: [CHHapticEvent] = []
        for i in 0..<4 {
            events.append(transient(0.55 + Float(i) * 0.13, 0.45 + Float(i) * 0.16, at: 0.085 * Double(i)))
        }
        events.append(continuous(0.7, 0.4, at: 0.34, duration: 0.30))
        play(events)
        guard !supportsHaptics else { return }
        notifier.notificationOccurred(.success)
    }

    func lose() {
        guard enabled else { return }
        play([
            continuous(0.6, 0.12, at: 0, duration: 0.34),
            transient(0.45, 0.20, at: 0.16),
            transient(0.32, 0.10, at: 0.30)
        ])
        guard !supportsHaptics else { return }
        notifier.notificationOccurred(.error)
    }

    /// Menu buttons, toggles, level cards.
    func uiTap() {
        guard enabled else { return }
        play([transient(0.45, 0.60)])
        fallback(lightImpact, intensity: 0.6)
    }

    func uiLocked() {
        guard enabled else { return }
        play([
            transient(0.30, 0.20),
            transient(0.22, 0.20, at: 0.08)
        ])
        guard !supportsHaptics else { return }
        notifier.notificationOccurred(.warning)
    }
}
