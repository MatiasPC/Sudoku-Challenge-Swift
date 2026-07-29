//
//  LevelSelectView.swift
//  Orbit Drop
//

import SwiftUI

struct LevelSelectView: View {
    var store: ProgressStore
    var haptics: HapticsService
    var demoWorld: GameWorld?
    var onSelect: (Int) -> Void
    var onBack: () -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        ZStack {
            if let demoWorld {
                DemoBackdrop(world: demoWorld)
            }
            Theme.background1.opacity(0.9).ignoresSafeArea()

            VStack(spacing: 0) {
                header
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 26) {
                        ForEach(0..<LevelCatalog.worldCount, id: \.self) { world in
                            worldSection(world)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
        }
    }

    private var header: some View {
        HStack {
            CircleIconButton(systemName: "chevron.left", action: onBack)
            Spacer()
            VStack(spacing: 1) {
                Text("LEVELS")
                    .font(Theme.display(19))
                    .foregroundStyle(Theme.ink)
                    .tracking(2)
                Text("\(store.totalStars) / \(store.maxStars) stars")
                    .font(Theme.label(11, .semibold))
                    .foregroundStyle(Theme.gold)
            }
            Spacer()
            Color.clear.frame(width: 40, height: 40)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }

    private func worldSection(_ world: Int) -> some View {
        let levels = LevelCatalog.levels(inWorld: world)
        let tint = Theme.worldTint(world)
        let unlocked = levels.contains { store.isUnlocked($0) }
        let earned = levels.reduce(0) { $0 + store.starCount(for: $1) }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(tint)
                    .frame(width: 9, height: 9)
                    .shadow(color: tint.opacity(0.8), radius: 6)
                Text(LevelCatalog.worldName(world))
                    .font(Theme.display(15))
                    .foregroundStyle(unlocked ? Theme.ink : Theme.inkFaint)
                    .tracking(2.4)
                Spacer()
                Text("\(earned)/\(levels.count * 3)")
                    .font(Theme.mono(12, .bold))
                    .foregroundStyle(Theme.inkSoft)
                Image(systemName: "star.fill")
                    .font(Theme.label(9, .bold))
                    .foregroundStyle(Theme.gold.opacity(0.8))
            }

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(levels, id: \.self) { level in
                    levelCard(level, tint: tint)
                }
            }
        }
    }

    private func levelCard(_ level: Int, tint: Color) -> some View {
        let unlocked = store.isUnlocked(level)
        let stars = store.starCount(for: level)
        let isNext = level == store.continueLevel && unlocked

        return Button {
            if unlocked {
                onSelect(level)
            } else {
                haptics.uiLocked()
            }
        } label: {
            VStack(spacing: 5) {
                if unlocked {
                    Text("\(level)")
                        .font(Theme.mono(22))
                        .foregroundStyle(Theme.ink)
                } else {
                    Image(systemName: "lock.fill")
                        .font(Theme.label(16, .bold))
                        .foregroundStyle(Theme.inkFaint)
                }

                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { index in
                        Image(systemName: index < stars ? "star.fill" : "star")
                            .font(.system(size: 7, weight: .black))
                            .foregroundStyle(index < stars ? Theme.gold : Color.white.opacity(0.16))
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(unlocked ? tint.opacity(0.16) : Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(
                        isNext ? Theme.gold : (unlocked ? tint.opacity(0.45) : Color.white.opacity(0.07)),
                        lineWidth: isNext ? 2 : 1
                    )
            )
            .shadow(color: isNext ? Theme.gold.opacity(0.35) : .clear, radius: 12)
        }
        .buttonStyle(.plain)
    }
}
