//
//  Overlays.swift
//  Orbit Drop
//
//  Entrance animation is driven by the world clock rather than SwiftUI implicit
//  animation, so it stays perfectly smooth while the board keeps rendering at
//  full frame rate underneath.
//

import CoreGraphics
import SwiftUI

struct ResultOverlay: View {
    var result: LevelResult
    var spec: LevelSpec
    /// Seconds since the card appeared.
    var progress: CGFloat
    var isNewBest: Bool
    var hasNext: Bool
    var onRetry: () -> Void
    var onNext: () -> Void
    var onLevels: () -> Void

    private var entrance: CGFloat { clamp(progress / 0.30, 0, 1) }
    private var starReveal: CGFloat { clamp((progress - 0.30) / 0.66, 0, 1) }
    private var tint: Color { result.success ? Theme.gold : Theme.danger }

    var body: some View {
        ZStack {
            Color.black.opacity(Double(0.66 * entrance))
                .ignoresSafeArea()
                .contentShape(Rectangle())

            Panel {
                VStack(spacing: 16) {
                    header
                    if result.success {
                        StarRow(earned: result.stars, size: 34, spacing: 12, reveal: starReveal)
                            .padding(.vertical, 2)
                    }
                    scoreBlock
                    breakdown
                    buttons
                }
            }
            .frame(maxWidth: 360)
            .padding(.horizontal, 26)
            .scaleEffect(0.86 + 0.14 * easeOutBack(entrance))
            .opacity(Double(entrance))
        }
    }

    private var header: some View {
        VStack(spacing: 5) {
            Text(result.success ? headline : "OUT OF BALLS")
                .font(Theme.display(result.success ? 28 : 24))
                .foregroundStyle(tint)
                .tracking(1.6)
                .multilineTextAlignment(.center)

            Text(result.success
                 ? "Level \(result.level) cleared"
                 : "\(result.caught) of \(result.target) sunk — so close")
                .font(Theme.label(13, .medium))
                .foregroundStyle(Theme.inkSoft)
        }
    }

    private var headline: String {
        switch result.stars {
        case 3: return "FLAWLESS"
        case 2: return "NICE RUN"
        default: return "CLEARED"
        }
    }

    private var scoreBlock: some View {
        VStack(spacing: 2) {
            Text("\(displayedScore)")
                .font(Theme.mono(42))
                .foregroundStyle(Theme.ink)
            if isNewBest && result.success {
                Text("NEW BEST")
                    .font(Theme.label(10, .black))
                    .tracking(2)
                    .foregroundStyle(Theme.gold)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.gold.opacity(0.16)))
            }
        }
    }

    /// Counts up over the first three quarters of a second.
    private var displayedScore: Int {
        let t = easeOutCubic(clamp(progress / 0.75, 0, 1))
        return Int((CGFloat(result.score) * t).rounded())
    }

    private var breakdown: some View {
        HStack(spacing: 8) {
            StatTile(label: "Sunk", value: "\(result.caught)", tint: Theme.bucketColor(2))
            StatTile(label: "Best combo", value: "×\(min(6, 1 + result.bestCombo / 4))", tint: Theme.gold)
            StatTile(label: "Missed", value: "\(result.missed)", tint: result.missed > 0 ? Theme.danger : Theme.ink)
        }
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            if result.success && hasNext {
                PrimaryButton(title: "NEXT LEVEL", icon: "arrow.right", action: onNext)
            } else if result.success {
                PrimaryButton(title: "ALL LEVELS CLEARED", icon: "crown.fill", action: onLevels)
            } else {
                PrimaryButton(title: "TRY AGAIN", tint: Theme.danger, icon: "arrow.counterclockwise", action: onRetry)
            }

            HStack(spacing: 10) {
                if result.success {
                    SecondaryButton(title: "REPLAY", icon: "arrow.counterclockwise", action: onRetry)
                }
                SecondaryButton(title: "LEVELS", icon: "square.grid.3x3.fill", action: onLevels)
            }
        }
        .padding(.top, 2)
    }
}

struct PauseOverlay: View {
    var level: Int
    var spec: LevelSpec
    var onResume: () -> Void
    var onRetry: () -> Void
    var onQuit: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.68)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onResume)

            Panel {
                VStack(spacing: 15) {
                    Text("PAUSED")
                        .font(Theme.display(26))
                        .foregroundStyle(Theme.ink)
                        .tracking(3)

                    Text("Level \(level) · \(LevelCatalog.worldName(spec.world))")
                        .font(Theme.label(13, .medium))
                        .foregroundStyle(Theme.inkSoft)

                    HStack(spacing: 8) {
                        StatTile(label: "Target", value: "\(spec.target)")
                        StatTile(label: "Buckets", value: "\(spec.bucketCount)")
                        StatTile(label: "Misses ok", value: "\(spec.missBudget)", tint: Theme.danger)
                    }

                    PrimaryButton(title: "RESUME", icon: "play.fill", action: onResume)

                    HStack(spacing: 10) {
                        SecondaryButton(title: "RESTART", icon: "arrow.counterclockwise", action: onRetry)
                        SecondaryButton(title: "QUIT", icon: "xmark", action: onQuit)
                    }
                }
            }
            .frame(maxWidth: 360)
            .padding(.horizontal, 26)
        }
        .transition(.opacity)
    }
}
