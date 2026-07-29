//
//  MenuView.swift
//  Orbit Drop
//

import Foundation
import SwiftUI

struct MenuView: View {
    var store: ProgressStore
    var haptics: HapticsService
    var sound: SoundService
    var demoWorld: GameWorld?
    var onPlay: () -> Void
    var onLevels: () -> Void

    @State private var showSettings = false
    @State private var hapticsOn = true
    @State private var soundOn = true

    var body: some View {
        ZStack {
            if let demoWorld {
                DemoBackdrop(world: demoWorld)
            } else {
                LinearGradient(
                    gradient: Theme.backgroundGradient,
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            }

            LinearGradient(
                colors: [
                    Theme.background1.opacity(0.30),
                    Theme.background1.opacity(0.86),
                    Theme.background1.opacity(0.97)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 24)
                title
                Spacer(minLength: 12)
                stats
                    .padding(.horizontal, 30)
                Spacer(minLength: 24)
                controls
                    .padding(.horizontal, 30)
                    .padding(.bottom, 26)
            }

            if showSettings {
                settingsSheet
            }
        }
        .onAppear {
            hapticsOn = store.hapticsEnabled
            soundOn = store.soundEnabled
        }
    }

    // MARK: Pieces

    private var title: some View {
        VStack(spacing: 6) {
            Text("ORBIT")
                .font(Theme.display(58))
                .foregroundStyle(Theme.ink)
                .tracking(6)
                .shadow(color: Theme.gold.opacity(0.35), radius: 24)

            Text("DROP")
                .font(Theme.display(58))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Theme.gold, Theme.bucketColor(5)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .tracking(6)

            Text("Time the tap. Fill the buckets.")
                .font(Theme.label(14, .medium))
                .foregroundStyle(Theme.inkSoft)
                .padding(.top, 6)
        }
    }

    private var stats: some View {
        HStack(spacing: 10) {
            StatTile(
                label: "Stars",
                value: "\(store.totalStars)/\(store.maxStars)",
                tint: Theme.gold
            )
            StatTile(
                label: "Best total",
                value: compact(store.totalScore)
            )
            StatTile(
                label: "Balls sunk",
                value: compact(store.totalCaught),
                tint: Theme.bucketColor(2)
            )
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            PrimaryButton(
                title: store.highestUnlocked > 1 ? "CONTINUE" : "PLAY",
                subtitle: store.hasFinishedGame
                    ? "All \(LevelCatalog.count) levels cleared"
                    : "Level \(store.continueLevel) · \(LevelCatalog.worldName((store.continueLevel - 1) / 10))",
                icon: "play.fill",
                action: onPlay
            )

            HStack(spacing: 12) {
                SecondaryButton(title: "LEVELS", icon: "square.grid.3x3.fill", action: onLevels)
                SecondaryButton(title: "OPTIONS", icon: "slider.horizontal.3") {
                    haptics.uiTap()
                    sound.uiTap()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                        showSettings = true
                    }
                }
            }
        }
    }

    private var settingsSheet: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture { dismissSettings() }

            Panel {
                VStack(spacing: 14) {
                    Text("OPTIONS")
                        .font(Theme.display(22))
                        .foregroundStyle(Theme.ink)
                        .tracking(2)

                    ToggleRow(title: "Haptics", icon: "iphone.radiowaves.left.and.right", isOn: $hapticsOn) { value in
                        store.setHapticsEnabled(value)
                        haptics.enabled = value
                        haptics.uiTap()
                    }

                    ToggleRow(title: "Sound", icon: "speaker.wave.2.fill", isOn: $soundOn) { value in
                        store.setSoundEnabled(value)
                        sound.enabled = value
                        sound.uiTap()
                    }

                    Text("Haptics use the Taptic Engine and are the best part — leave them on.")
                        .font(Theme.label(11, .medium))
                        .foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 6)

                    SecondaryButton(title: "DONE") { dismissSettings() }
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: 340)
            .padding(.horizontal, 26)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
        }
    }

    private func dismissSettings() {
        haptics.uiTap()
        withAnimation(.easeOut(duration: 0.2)) { showSettings = false }
    }

    private func compact(_ value: Int) -> String {
        if value >= 1_000_000 { return String(format: "%.1fM", Double(value) / 1_000_000) }
        if value >= 10_000 { return String(format: "%.1fk", Double(value) / 1_000) }
        return "\(value)"
    }
}
