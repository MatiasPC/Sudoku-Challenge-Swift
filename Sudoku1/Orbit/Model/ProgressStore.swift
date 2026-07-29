//
//  ProgressStore.swift
//  Orbit Drop
//
//  Level unlocks, stars, best scores and the two feedback toggles, persisted in
//  UserDefaults. Small enough that a JSON blob per collection is plenty.
//

import Foundation
import Observation

struct LevelResult {
    var level: Int
    var score: Int
    var stars: Int
    var caught: Int
    var target: Int
    var missed: Int
    var bestCombo: Int
    var ammoLeft: Int
    var bonus: Int
    var clears: Int
    var success: Bool
}

@Observable
final class ProgressStore {
    private enum Key {
        static let unlocked = "orbit.unlocked"
        static let stars = "orbit.stars"
        static let best = "orbit.best"
        static let totalScore = "orbit.totalScore"
        static let totalCaught = "orbit.totalCaught"
        static let haptics = "orbit.haptics"
        static let sound = "orbit.sound"
        static let seenTutorial = "orbit.seenTutorial"
    }

    private let defaults: UserDefaults

    private(set) var highestUnlocked: Int
    private(set) var stars: [Int: Int]
    private(set) var bestScores: [Int: Int]
    private(set) var totalScore: Int
    private(set) var totalCaught: Int
    private(set) var seenTutorial: Bool

    private(set) var hapticsEnabled: Bool
    private(set) var soundEnabled: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        highestUnlocked = max(1, defaults.integer(forKey: Key.unlocked))
        stars = ProgressStore.decode(defaults.data(forKey: Key.stars))
        bestScores = ProgressStore.decode(defaults.data(forKey: Key.best))
        totalScore = defaults.integer(forKey: Key.totalScore)
        totalCaught = defaults.integer(forKey: Key.totalCaught)
        seenTutorial = defaults.bool(forKey: Key.seenTutorial)
        // Both default to on for a first launch; `object(forKey:)` distinguishes
        // "never set" from "explicitly turned off".
        hapticsEnabled = defaults.object(forKey: Key.haptics) as? Bool ?? true
        soundEnabled = defaults.object(forKey: Key.sound) as? Bool ?? true
    }

    // MARK: Queries

    func isUnlocked(_ level: Int) -> Bool { level <= highestUnlocked }

    func starCount(for level: Int) -> Int { stars[level] ?? 0 }

    func bestScore(for level: Int) -> Int { bestScores[level] ?? 0 }

    var totalStars: Int { stars.values.reduce(0, +) }

    var maxStars: Int { LevelCatalog.count * 3 }

    /// The level the big PLAY button should drop you into.
    var continueLevel: Int { min(highestUnlocked, LevelCatalog.count) }

    var hasFinishedGame: Bool { highestUnlocked > LevelCatalog.count }

    // MARK: Mutations

    func record(_ result: LevelResult) {
        totalCaught += result.caught
        defaults.set(totalCaught, forKey: Key.totalCaught)

        guard result.success else { return }

        if result.score > bestScore(for: result.level) {
            totalScore += result.score - bestScore(for: result.level)
            bestScores[result.level] = result.score
            defaults.set(ProgressStore.encode(bestScores), forKey: Key.best)
            defaults.set(totalScore, forKey: Key.totalScore)
        }

        if result.stars > starCount(for: result.level) {
            stars[result.level] = result.stars
            defaults.set(ProgressStore.encode(stars), forKey: Key.stars)
        }

        if result.level >= highestUnlocked {
            highestUnlocked = min(LevelCatalog.count + 1, result.level + 1)
            defaults.set(highestUnlocked, forKey: Key.unlocked)
        }
    }

    func setHapticsEnabled(_ value: Bool) {
        hapticsEnabled = value
        defaults.set(value, forKey: Key.haptics)
    }

    func setSoundEnabled(_ value: Bool) {
        soundEnabled = value
        defaults.set(value, forKey: Key.sound)
    }

    func markTutorialSeen() {
        guard !seenTutorial else { return }
        seenTutorial = true
        defaults.set(true, forKey: Key.seenTutorial)
    }

    func resetAll() {
        highestUnlocked = 1
        stars = [:]
        bestScores = [:]
        totalScore = 0
        totalCaught = 0
        seenTutorial = false
        for key in [Key.unlocked, Key.stars, Key.best, Key.totalScore, Key.totalCaught, Key.seenTutorial] {
            defaults.removeObject(forKey: key)
        }
    }

    // MARK: Coding

    private static func decode(_ data: Data?) -> [Int: Int] {
        guard let data, let raw = try? JSONDecoder().decode([String: Int].self, from: data) else { return [:] }
        var out: [Int: Int] = [:]
        for (key, value) in raw {
            if let k = Int(key) { out[k] = value }
        }
        return out
    }

    private static func encode(_ map: [Int: Int]) -> Data? {
        var raw: [String: Int] = [:]
        for (key, value) in map { raw[String(key)] = value }
        return try? JSONEncoder().encode(raw)
    }
}
