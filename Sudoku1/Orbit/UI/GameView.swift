//
//  GameView.swift
//  Orbit Drop
//
//  The world is stepped once per frame from inside the Canvas renderer, which
//  is the only place the exact pixel size is known. GameWorld is a plain class,
//  so that mutation never invalidates SwiftUI; the HUD is rebuilt every frame by
//  the surrounding TimelineView and simply reads whatever the last step left.
//

import CoreGraphics
import SwiftUI

struct GameView: View {
    let level: Int
    var store: ProgressStore
    var haptics: HapticsService
    var sound: SoundService
    var onExit: () -> Void
    var onLevels: () -> Void
    var onPlay: (Int) -> Void

    @State private var world: GameWorld
    @State private var showPause = false
    @State private var touchDown = false
    @Environment(\.scenePhase) private var scenePhase

    init(
        level: Int,
        store: ProgressStore,
        haptics: HapticsService,
        sound: SoundService,
        onExit: @escaping () -> Void,
        onLevels: @escaping () -> Void,
        onPlay: @escaping (Int) -> Void
    ) {
        self.level = level
        self.store = store
        self.haptics = haptics
        self.sound = sound
        self.onExit = onExit
        self.onLevels = onLevels
        self.onPlay = onPlay
        _world = State(initialValue: GameWorld(
            spec: LevelCatalog.spec(for: level),
            demo: false,
            haptics: haptics,
            sound: sound
        ))
    }

    private var spec: LevelSpec { world.spec }

    var body: some View {
        TimelineView(.animation) { timeline in
            ZStack {
                // The board steps and draws inside the same closure, using the
                // canvas's own full-screen size — so simulation coordinates and
                // pixels can never drift apart across safe-area insets.
                Canvas(opaque: true, colorMode: .nonLinear, rendersAsynchronously: false) { context, size in
                    world.step(now: timeline.date.timeIntervalSinceReferenceDate, size: size)
                    GameRenderer.draw(world: world, context: context, size: size, dimmed: false)
                }
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .gesture(dropGesture)

                hud
                    .allowsHitTesting(!world.overlayVisible && !showPause)

                if world.phase == .intro {
                    introBanner
                }

                if !store.seenTutorial && world.phase == .playing && world.elapsed < 5 {
                    tutorialHint
                }

                if world.overlayVisible, let result = world.result {
                    ResultOverlay(
                        result: result,
                        spec: spec,
                        progress: world.overlayTime,
                        isNewBest: result.success && result.score > store.bestScore(for: level),
                        hasNext: level < LevelCatalog.count,
                        onRetry: retry,
                        onNext: next,
                        onLevels: { commit(); onLevels() }
                    )
                }

                if showPause {
                    PauseOverlay(
                        level: level,
                        spec: spec,
                        onResume: resume,
                        onRetry: retry,
                        onQuit: { commit(); onExit() }
                    )
                }
            }
        }
        .background(Theme.background1.ignoresSafeArea())
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active else { return }
            commit()
            if world.phase == .playing || world.phase == .intro {
                world.pause()
                showPause = true
            }
        }
        .onDisappear(perform: commit)
    }

    // MARK: Input

    private var dropGesture: some Gesture {
        // minimumDistance 0 means this fires on touch-down, not on lift, which
        // is the difference between "responsive" and "laggy" for a timing game.
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard !world.overlayVisible, !showPause else { return }
                guard !touchDown else { return }
                touchDown = true
                world.drop()
                store.markTutorialSeen()
            }
            .onEnded { _ in touchDown = false }
    }

    // MARK: HUD

    private var hud: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                CircleIconButton(systemName: "pause.fill", size: 38, action: pause)

                Spacer()

                VStack(spacing: 2) {
                    Text("\(world.score)")
                        .font(Theme.mono(30))
                        .foregroundStyle(Theme.ink)
                        .contentTransition(.numericText())
                    Text("LEVEL \(level) · \(LevelCatalog.worldName(spec.world))")
                        .font(Theme.label(10, .bold))
                        .foregroundStyle(Theme.inkSoft)
                        .tracking(1.4)
                }

                Spacer()

                ammoBadge
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)

            progressBar
                .padding(.horizontal, 18)
                .padding(.top, 12)

            comboBadge
                .padding(.top, 14)

            Spacer()

            if world.reverseWarning > 0.05 {
                reverseBanner
                    .padding(.bottom, 26)
            }
        }
        .padding(.top, 12)
    }

    private var ammoBadge: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(Theme.ball)
                .frame(width: 9, height: 9)
            Text("\(world.ammoLeft)")
                .font(Theme.mono(17))
                .foregroundStyle(world.ammoLeft <= 3 ? Theme.danger : Theme.ink)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(Capsule().fill(Color.white.opacity(0.09)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.13), lineWidth: 1))
    }

    private var progressBar: some View {
        VStack(spacing: 5) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.10))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Theme.bucketColor(2), Theme.gold],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, proxy.size.width * world.targetProgress))
                        .shadow(color: Theme.gold.opacity(0.5), radius: 8)
                }
            }
            .frame(height: 7)

            HStack {
                Text("\(world.landed) / \(spec.target)")
                    .font(Theme.mono(11, .bold))
                    .foregroundStyle(Theme.inkSoft)
                Spacer()
                if world.missed > 0 {
                    Text("\(world.missed) missed")
                        .font(Theme.label(11, .bold))
                        .foregroundStyle(Theme.danger.opacity(0.85))
                }
            }
        }
    }

    @ViewBuilder
    private var comboBadge: some View {
        if world.combo >= 2 {
            let pop = 1 + 0.28 * world.comboPop
            HStack(spacing: 6) {
                Text("COMBO")
                    .font(Theme.label(11, .black))
                    .tracking(1.6)
                    .foregroundStyle(Theme.ink.opacity(0.8))
                Text("×\(world.comboMultiplier)")
                    .font(Theme.mono(19))
                    .foregroundStyle(Theme.gold)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Capsule().fill(Theme.gold.opacity(0.14)))
            .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.45), lineWidth: 1))
            .scaleEffect(pop)
            .shadow(color: Theme.gold.opacity(0.35 * Double(world.comboPop)), radius: 14)
        }
    }

    private var reverseBanner: some View {
        Text("REVERSING")
            .font(Theme.display(15))
            .tracking(3)
            .foregroundStyle(Theme.danger)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Capsule().fill(Theme.danger.opacity(0.16)))
            .opacity(Double(0.4 + 0.6 * world.reverseWarning))
            .scaleEffect(0.9 + 0.1 * world.reverseWarning)
    }

    private var introBanner: some View {
        let t = clamp(world.phaseTime / 0.45, 0, 1)
        return VStack(spacing: 6) {
            Text("LEVEL \(level)")
                .font(Theme.display(44))
                .foregroundStyle(Theme.ink)
                .tracking(3)
            Text(LevelCatalog.worldName(spec.world))
                .font(Theme.label(14, .bold))
                .tracking(4)
                .foregroundStyle(Theme.worldTint(spec.world))
            Text("Sink \(spec.target) balls")
                .font(Theme.label(14, .medium))
                .foregroundStyle(Theme.inkSoft)
                .padding(.top, 4)
        }
        .scaleEffect(0.85 + 0.15 * easeOutBack(t))
        .opacity(Double(t) * Double(1 - clamp((world.phaseTime - 0.7) / 0.3, 0, 1)))
        .allowsHitTesting(false)
    }

    private var tutorialHint: some View {
        VStack {
            Spacer()
            HStack(spacing: 8) {
                Image(systemName: "hand.tap.fill")
                Text("Tap anywhere to drop a ball")
                    .font(Theme.label(14, .semibold))
            }
            .foregroundStyle(Theme.ink.opacity(0.85))
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background(Capsule().fill(Color.black.opacity(0.35)))
            .padding(.bottom, 70)
        }
        .allowsHitTesting(false)
        .opacity(Double(1 - clamp((world.elapsed - 4) / 1, 0, 1)))
    }

    // MARK: Actions

    private func pause() {
        haptics.uiTap()
        world.pause()
        showPause = true
    }

    private func resume() {
        haptics.uiTap()
        showPause = false
        world.resume()
    }

    private func retry() {
        haptics.uiTap()
        sound.uiTap()
        commit()
        showPause = false
        world.restart()
    }

    private func next() {
        haptics.uiTap()
        commit()
        onPlay(min(LevelCatalog.count, level + 1))
    }

    /// Persisting is idempotent and happens on every exit path — button, quit,
    /// or the app going to the background mid-results.
    private func commit() {
        guard let result = world.result, !world.resultCommitted else { return }
        world.resultCommitted = true
        store.record(result)
    }
}
