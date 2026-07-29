//
//  Theme.swift
//  Orbit Drop
//

import CoreGraphics
import SwiftUI

enum Theme {
    // MARK: Surfaces

    static let background0 = Color(red: 0.058, green: 0.065, blue: 0.125)
    static let background1 = Color(red: 0.014, green: 0.018, blue: 0.042)
    static let panel = Color(red: 0.105, green: 0.115, blue: 0.200)
    static let panelHi = Color(red: 0.165, green: 0.180, blue: 0.290)

    // MARK: Ink

    static let ink = Color.white
    static let inkSoft = Color.white.opacity(0.62)
    static let inkFaint = Color.white.opacity(0.26)

    // MARK: Accents

    static let gold = Color(red: 1.00, green: 0.80, blue: 0.30)
    static let danger = Color(red: 1.00, green: 0.38, blue: 0.44)
    static let ball = Color(red: 0.97, green: 0.98, blue: 1.00)

    /// Bucket colours cycle around the ring so neighbours never repeat.
    static let bucketPalette: [Color] = [
        Color(red: 1.00, green: 0.42, blue: 0.44),
        Color(red: 1.00, green: 0.71, blue: 0.27),
        Color(red: 0.44, green: 0.93, blue: 0.63),
        Color(red: 0.35, green: 0.78, blue: 1.00),
        Color(red: 0.72, green: 0.56, blue: 1.00),
        Color(red: 1.00, green: 0.54, blue: 0.82)
    ]

    static func bucketColor(_ index: Int) -> Color {
        let count = bucketPalette.count
        return bucketPalette[((index % count) + count) % count]
    }

    static let worldTints: [Color] = [
        Color(red: 0.35, green: 0.78, blue: 1.00),
        Color(red: 0.44, green: 0.93, blue: 0.63),
        Color(red: 1.00, green: 0.71, blue: 0.27),
        Color(red: 1.00, green: 0.54, blue: 0.82),
        Color(red: 0.72, green: 0.56, blue: 1.00),
        Color(red: 1.00, green: 0.42, blue: 0.44)
    ]

    static func worldTint(_ world: Int) -> Color {
        let count = worldTints.count
        return worldTints[clamp(world, 0, count - 1)]
    }

    // MARK: Type

    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black, design: .rounded)
    }

    static func label(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }

    // MARK: Shared gradients

    static var backgroundGradient: Gradient {
        Gradient(colors: [background0, background1])
    }
}
