//
//  RootView.swift
//  Orbit Drop
//

import SwiftUI

enum Route: Equatable {
    case menu
    case levels
    case game(Int)
}

struct RootView: View {
    @State private var store = ProgressStore()
    @State private var haptics = HapticsService()
    @State private var sound = SoundService()
    @State private var route: Route = .menu
    @State private var demoWorld: GameWorld?

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Theme.background1.ignoresSafeArea()

            switch route {
            case .menu:
                MenuView(
                    store: store,
                    haptics: haptics,
                    sound: sound,
                    demoWorld: demoWorld,
                    onPlay: { go(.game(store.continueLevel)) },
                    onLevels: { go(.levels) }
                )
                .transition(.opacity)

            case .levels:
                LevelSelectView(
                    store: store,
                    haptics: haptics,
                    demoWorld: demoWorld,
                    onSelect: { level in go(.game(level)) },
                    onBack: { go(.menu) }
                )
                .transition(.opacity)

            case .game(let level):
                GameView(
                    level: level,
                    store: store,
                    haptics: haptics,
                    sound: sound,
                    onExit: { go(.menu) },
                    onLevels: { go(.levels) },
                    onPlay: { next in go(.game(next)) }
                )
                .id(level)
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear(perform: bootstrap)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                haptics.wake()
                sound.wake()
            default:
                sound.suspend()
            }
        }
    }

    private func bootstrap() {
        haptics.enabled = store.hapticsEnabled
        sound.enabled = store.soundEnabled
        haptics.prepare()
        sound.prepare()
        if demoWorld == nil {
            demoWorld = GameWorld(
                spec: LevelCatalog.demoSpec,
                demo: true,
                haptics: haptics,
                sound: sound
            )
        }
    }

    private func go(_ destination: Route) {
        haptics.uiTap()
        sound.uiTap()
        withAnimation(.easeInOut(duration: 0.24)) {
            route = destination
        }
    }
}

#Preview {
    RootView()
}
