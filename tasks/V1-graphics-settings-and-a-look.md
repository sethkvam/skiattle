# V1: Graphics settings and a look pass

State: closed
Lane: Look
Needs: -
Branch: build-v1

## Task

*Owner idea: "better graphics / resolution".* The game renders Forward+ in a fixed
1920×1080 window with 4× MSAA, a procedural sky, distance fog and one sun whose shadows
reach 3 km, and it has no settings. Add a settings screen off the run picker: window
mode and resolution, render scale with Godot's upscalers, anti-aliasing (MSAA, TAA,
FXAA), shadow quality and distance, and Low/Medium/High/Ultra presets, saved in user
data like best times. Then a look pass, keeping each change only where it holds frame
time: ambient occlusion under eaves, trees and decks; shadow cascades that stay sharp
near the skier (3 km spreads them thin); a physical sky with the sun where it stands
over Seattle at a stated winter date and hour. Apply the sun and shadow settings at
runtime so the scene builders stay as they are. Measure the map side of "resolution"
too: the ground at its 1 m master spacing instead of the engine's 2 m (memory, load
time, frame time), and hand the switch to the City map lane if it fits. The skier is
built from capsules; a posed figure is a follow-up that S3 and C1 need.

## Touches

new `scripts/settings.gd` and its screen, `project.godot` (rendering), `assets/environment.tres`, `shaders/`, new `tools/bench.gd`, one entry in the run picker (coordinate with the Game mode lane).

## Done when

- [x] A headless test applies each preset, reloads it from disk and reads the viewport, environment and light values back.
- [x] `bench.gd` flies a fixed camera path (downtown, the Kerry Park view, a ski area base) and writes frame-time p50 and p95 per preset; headless it checks only that the path runs.
- [x] The owner runs it on a display and renders `capture.gd` views before and after.
- [x] High holds 60 fps (p95 under 16.7 ms) at 1080p on the owner's Mac, or the PR names the setting that misses.

## Comments

### 2026-10-23

PR #9 (`build-v1`) merged the settings screen, the presets and the NOAA sun, and the
headless checks pass. Left for the owner, on a display: `bench.gd`'s frame times per
preset and `capture.gd`'s views before and after (README, "Running the bench and the
captures"). Close this task when High's p95 is measured.

Closed. The owner ran `bench.gd` on a display (M3 Pro with 18 GB, Metal, 1920 × 1080,
vsync off; `game/bench/bench-20261023T224453.md`, which git ignores, so its table is now in
the README) and `capture.gd` at Medium, main's look, and High (7baf861,
`game/captures-medium/` and `game/captures-high/`). High holds 60 fps: p95 9.42 ms over all
stops. Ultra holds it too, at 14.34 ms, against the README's prediction. GPU times read
0.00 ms under Metal, a known limit in the README. `tools/tracker.sh check` passes.
