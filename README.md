# Orbit Drop

A one-thumb arcade game for iOS. A ring of buckets orbits the centre of the
screen; you tap to release a ball from the dispenser above and time it so a
bucket is waiting underneath when the ball arrives. Land enough balls to clear
the level, unlock the next one, and watch the ring spin faster.

Built with SwiftUI — a `Canvas` renderer driven by `TimelineView(.animation)`,
a hand-rolled physics step, Core Haptics patterns per event, and a tiny
synthesiser so there are no audio assets to ship.

> The `Sudoku*.swift` files are an unrelated earlier exercise and are left
> untouched. The app entry point now launches the game.

## Playing

| | |
|---|---|
| **Tap anywhere** | Release a ball |
| **Goal** | Land the level's target number of balls |
| **Budget** | Each level gives a fixed number of balls; misses eat into it |
| **Combo** | Consecutive catches raise the multiplier up to ×6 — and the haptics and pitch climb with it |
| **Perfect** | Land dead centre for bonus points and a sharper double-click |
| **Clear** | Fill a bucket to capacity and it pops for a big bonus |
| **Stars** | 3 = near-flawless, 2 = half the miss budget spent, 1 = cleared |

## Difficulty

60 levels across six worlds, generated from a curve in `LevelCatalog` rather
than hand-authored, so the whole ramp can be retuned in one place.

| World | Levels | Twist |
|---|---|---|
| ORIGIN | 1–10 | Timing reticle shown |
| PULSE | 11–20 | Reticle gone, faster ring |
| REVERSE | 21–30 | Ring periodically stops and spins the other way |
| DRIFT | 31–40 | Dispenser slides across the top |
| STORM | 41–50 | Ring speed wobbles |
| SINGULARITY | 51–60 | Everything at once, fewest buckets |

Ring speed ramps 0.85 → 3.3 rad/s, buckets drop 6 → 3, and required accuracy
climbs from ~55% to ~75%. Every tenth level is a boss: one fewer bucket and a
12% speed bump. Speed also creeps up 14% within a level as you approach the
target, so the last few balls are the tense ones.

## Feel

The haptics are the point, so they are event-specific rather than one generic
buzz:

- **Drop** — a tiny click; it fires constantly, so it stays out of the way.
- **Catch** — intensity *and* sharpness scale with the combo; a hot streak
  physically feels hotter.
- **Perfect** — two transients 55ms apart, which reads as a crisp double-click.
- **Rim** — a very sharp, very light tick when a ball clangs off a bucket edge.
- **Miss** — a dull low continuous thud: the deliberate opposite of a catch.
- **Bucket clear** — a continuous swell with a decaying intensity curve plus
  three chasing transients.
- **Stars** — one beat per star as it lands on the results card.

Everything degrades gracefully: without a Taptic Engine it falls back to
`UIImpactFeedbackGenerator`, and if Core Haptics fails entirely it goes quiet
rather than breaking.

Audio is synthesised into PCM buffers at launch. Catches walk up a major
pentatonic scale with the combo, so a streak is always consonant. The session
is `.ambient` + `.mixWithOthers` — the game never interrupts your music.

## Architecture

```
Sudoku1/Orbit/
  Support/    Math helpers, palette and type scale
  Model/      LevelCatalog (difficulty curve), ProgressStore (UserDefaults)
  Engine/     Entities (value types), GameWorld (the whole simulation)
  Services/   HapticsService (Core Haptics), SoundService (AVAudioEngine synth)
  Render/     GameRenderer (Canvas drawing)
  UI/         RootView, MenuView, LevelSelectView, GameView, Overlays
```

Two decisions worth knowing about:

**`GameWorld` is deliberately not `@Observable`.** It is stepped once per frame
from inside the `Canvas` renderer — the only place the exact pixel size is
known — and the HUD, rebuilt each frame by the surrounding `TimelineView`,
simply reads whatever the last step left behind. No per-frame SwiftUI
invalidation, and no "modifying state during view update".

**Overlay animation is driven by the world clock**, not SwiftUI implicit
animation, so results cards stay smooth while the board keeps rendering
underneath at full frame rate.

Collision is a swept test against each bucket's mouth plane (evaluated in the
bucket's own frame, so a fast-moving bucket stays honest) plus circle-vs-AABB
against two walls and a base. Rim clangs fall out of the same maths for free.

## Building

Open `Sudoku1.xcodeproj` and run. iOS 26 deployment target, portrait only,
no dependencies. Haptics and sound need a physical device — the Simulator has
neither.

The asset catalog ships with an empty `AppIcon` slot ready for artwork.
