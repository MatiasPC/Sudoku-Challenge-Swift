//
//  SoundService.swift
//  Orbit Drop
//
//  Every sound is synthesised at launch into a PCM buffer — no audio assets to
//  ship, and the catch note can climb a pentatonic scale with the combo, which
//  is most of what makes a streak feel good.
//
//  The session is `.ambient` + `.mixWithOthers`, so the game never interrupts
//  whatever the player is already listening to.
//

import AVFoundation
import Foundation

enum SoundID: Hashable {
    case drop
    case catchNote(Int)
    case perfect
    case rim
    case clear
    case miss
    case win
    case lose
    case warn
    case ui
    case star(Int)
}

final class SoundService {
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [SoundID: AVAudioPCMBuffer] = [:]
    private var format: AVAudioFormat?
    private var nextPlayer = 0
    private var prepared = false
    private var available = false

    var enabled = true

    private static let sampleRate: Double = 44_100
    private static let voiceCount = 8

    /// Major pentatonic, two and a bit octaves. Any subset played in any order
    /// sounds consonant, which is exactly what a combo ladder needs.
    private static let scaleSteps: [Double] = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 26]
    private static let rootFrequency: Double = 523.25 // C5

    // MARK: Lifecycle

    func prepare() {
        guard !prepared else { return }
        prepared = true

        guard let format = AVAudioFormat(standardFormatWithSampleRate: SoundService.sampleRate, channels: 1) else { return }
        self.format = format

        configureSession()
        buildBuffers()

        for _ in 0..<SoundService.voiceCount {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            players.append(node)
        }
        engine.mainMixerNode.outputVolume = 0.85
        engine.prepare()

        do {
            try engine.start()
            players.forEach { $0.play() }
            available = true
        } catch {
            available = false
        }
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true, options: [])
    }

    func wake() {
        guard prepared, enabled, !engine.isRunning else { return }
        try? engine.start()
        players.forEach { $0.play() }
    }

    func suspend() {
        guard engine.isRunning else { return }
        engine.pause()
    }

    // MARK: Playback

    private func play(_ id: SoundID, volume: Float = 1) {
        guard enabled, available, let buffer = buffers[id] else { return }
        if !engine.isRunning {
            try? engine.start()
            players.forEach { $0.play() }
        }
        let node = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        node.volume = clamp(volume, 0, 1)
        node.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        if !node.isPlaying { node.play() }
    }

    func drop() { play(.drop, volume: 0.5) }

    func caught(combo: Int, perfect: Bool) {
        let step = clamp(combo - 1, 0, SoundService.scaleSteps.count - 1)
        play(.catchNote(step), volume: 0.75)
        if perfect { play(.perfect, volume: 0.5) }
    }

    func rim() { play(.rim, volume: 0.45) }
    func miss() { play(.miss, volume: 0.7) }
    func clear() { play(.clear, volume: 0.85) }
    func warn() { play(.warn, volume: 0.5) }
    func win() { play(.win, volume: 0.9) }
    func lose() { play(.lose, volume: 0.75) }
    func uiTap() { play(.ui, volume: 0.45) }
    func star(_ index: Int) { play(.star(clamp(index, 0, 2)), volume: 0.8) }

    // MARK: Synthesis

    private func buildBuffers() {
        for step in 0..<SoundService.scaleSteps.count {
            let freq = SoundService.frequency(step: step)
            buffers[.catchNote(step)] = makeBuffer(duration: 0.38) { t in
                SoundService.pluck(freq, t, decay: 11, bright: 0.30) * 0.55
                    + SoundService.click(t, decay: 260) * 0.10
            }
        }

        buffers[.perfect] = makeBuffer(duration: 0.42) { t in
            let bell = SoundService.pluck(SoundService.rootFrequency * 4, t, decay: 9, bright: 0.12)
            return bell * 0.28 * exp(-t * 2)
        }

        buffers[.drop] = makeBuffer(duration: 0.09) { t in
            SoundService.click(t, decay: 150) * 0.30
                + sin(2 * .pi * 880 * t) * exp(-t * 70) * 0.16
        }

        buffers[.rim] = makeBuffer(duration: 0.16) { t in
            let a = sin(2 * .pi * 1_760 * t) * exp(-t * 42)
            let b = sin(2 * .pi * 2_630 * t) * exp(-t * 55)
            return (a * 0.6 + b * 0.4) * 0.30
        }

        buffers[.miss] = makeBuffer(duration: 0.34) { t in
            let thud = sin(2 * .pi * 96 * t) * exp(-t * 13)
            let body = sin(2 * .pi * 62 * t) * exp(-t * 9)
            let air = SoundService.noise(t) * exp(-t * 26) * 0.18
            return (thud * 0.55 + body * 0.35 + air) * 0.62
        }

        buffers[.clear] = makeBuffer(duration: 0.62) { t in
            // Four-note arpeggio, each note fading into the next.
            var value = 0.0
            for i in 0..<4 {
                let start = Double(i) * 0.055
                guard t >= start else { continue }
                let local = t - start
                value += SoundService.pluck(SoundService.frequency(step: 3 + i * 2), local, decay: 7.5, bright: 0.34) * 0.30
            }
            let shimmer = sin(2 * .pi * SoundService.rootFrequency * 6 * t) * exp(-t * 5) * 0.05
            return value + shimmer
        }

        buffers[.warn] = makeBuffer(duration: 0.22) { t in
            var value = 0.0
            for i in 0..<2 {
                let start = Double(i) * 0.09
                guard t >= start else { continue }
                value += sin(2 * .pi * 1_240 * (t - start)) * exp(-(t - start) * 38) * 0.22
            }
            return value
        }

        for i in 0..<3 {
            let freq = SoundService.frequency(step: 5 + i * 2)
            buffers[.star(i)] = makeBuffer(duration: 0.5) { t in
                SoundService.pluck(freq, t, decay: 6.5, bright: 0.42) * 0.42
                    + sin(2 * .pi * freq * 2 * t) * exp(-t * 4) * 0.10
            }
        }

        buffers[.win] = makeBuffer(duration: 1.10) { t in
            var value = 0.0
            let ladder = [0, 2, 4, 5, 7, 9]
            for (i, step) in ladder.enumerated() {
                let start = Double(i) * 0.075
                guard t >= start else { continue }
                let local = t - start
                value += SoundService.pluck(SoundService.frequency(step: step), local, decay: 4.2, bright: 0.36) * 0.24
            }
            let pad = sin(2 * .pi * SoundService.rootFrequency * 2 * t) * exp(-t * 1.6) * 0.05
            return value + pad
        }

        buffers[.lose] = makeBuffer(duration: 0.75) { t in
            var value = 0.0
            let ladder = [4.0, 2.0, -1.0]
            for (i, semi) in ladder.enumerated() {
                let start = Double(i) * 0.12
                guard t >= start else { continue }
                let local = t - start
                let freq = SoundService.rootFrequency * 0.5 * pow(2, semi / 12)
                value += SoundService.pluck(freq, local, decay: 5.0, bright: 0.20) * 0.30
            }
            return value
        }

        buffers[.ui] = makeBuffer(duration: 0.14) { t in
            SoundService.pluck(SoundService.frequency(step: 4), t, decay: 26, bright: 0.18) * 0.32
        }
    }

    private func makeBuffer(duration: Double, generator: (Double) -> Double) -> AVAudioPCMBuffer? {
        guard let format else { return nil }
        let frameCount = AVAudioFrameCount(duration * format.sampleRate)
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        let total = Int(frameCount)
        let sampleRate = format.sampleRate
        // A short fade at both ends keeps buffer boundaries from clicking.
        let fadeIn = max(1.0, sampleRate * 0.002)
        let fadeOut = max(1.0, sampleRate * 0.010)

        for i in 0..<total {
            let t = Double(i) / sampleRate
            var value = generator(t)
            value *= min(1.0, Double(i) / fadeIn)
            value *= min(1.0, Double(total - i) / fadeOut)
            channel[i] = Float(clamp(value, -0.98, 0.98))
        }
        return buffer
    }

    private static func frequency(step: Int) -> Double {
        let index = clamp(step, 0, scaleSteps.count - 1)
        return rootFrequency * pow(2, scaleSteps[index] / 12)
    }

    /// Sine plus a couple of slightly detuned partials — reads as a marimba.
    private static func pluck(_ frequency: Double, _ t: Double, decay: Double, bright: Double) -> Double {
        guard t >= 0 else { return 0 }
        let envelope = exp(-t * decay) * min(1, t / 0.0035)
        let fundamental = sin(2 * .pi * frequency * t)
        let octave = sin(4 * .pi * frequency * t) * bright
        let partial = sin(2 * .pi * frequency * 3.01 * t) * bright * 0.35
        return (fundamental + octave + partial) * envelope
    }

    private static func click(_ t: Double, decay: Double) -> Double {
        guard t >= 0 else { return 0 }
        return noise(t) * exp(-t * decay)
    }

    /// Deterministic value noise — cheaper than a real RNG and perfectly fine
    /// for the tiny percussive layers it is used in.
    private static func noise(_ t: Double) -> Double {
        let x = sin(t * 129_898.0) * 43_758.5453
        return (x - x.rounded(.down)) * 2 - 1
    }
}
