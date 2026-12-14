# V8: Review the combined Seattle look and set budgets

State: open
Status: ready-for-human
Lane: Look
Needs: V5, V6, V7, V11, V13
Branch: chore/v3-rollout-review

## Task

Run the production city with all approved layers active. Resolve conflicting colour,
visibility and distance choices across the skier, HUD, landmarks, streets and skyline.
Tune the busiest stretch first. Keep a per-layer fallback. V16 owns resort adoption.
Do not extrapolate by adding the separate prototype timings.

Use the James Street follow-ups in the [rollout plan](../docs/V3-ROLLOUT.md) as the street
reference. Compare the combined city against the latest pass with trees and signs together.

## Touches

Seattle environment, shader and provider settings, rider figure colours, HUD presentation and capture notes.

## Done when

- [x] Inspect the views at frames 270 and 525, an elevated roof view and an off-route block. Reverse across a cell boundary and check that fine props fade before roof silhouettes.
- [ ] Compare the full capture.gd set and both V3 routes against the approved references. Check a free ride, map jump, dense block, forest and open hill in motion.
- [x] Record combined timing and memory against the shared targets on the Mac and on `your-desktop` (`D:\dev\skiattle`, writing nothing to `C:`). Document the first layer reduced on a slower preset and retest it.
- [ ] Check unchanged traces and settings. Obtain owner approval of the combined city before resort adoption.

## Comments

### 2026-11-03

Filed from the owner's notes.

### 2026-12-12

Rescoped after the two V3 rides. Follow the [shared rollout checks](../docs/V3-ROLLOUT.md).

### 2026-12-13 — Built, measured on the Mac

README, "One look across Seattle (V8)", has the figures, the layer costs, the way to turn each layer off and the limits. The test is
`game/tools/test_one_look.gd`, the `one_look` step of `tools/validate.sh` (all mode, 47 s). `game/tools/capture_look.gd` draws the stills and
times the layers.

What changed in the game. No rider, pilot, terrain, course or collision file did:

- **Powder** (`snow_contact.gd`): follows the map's `CityLight`, so it no longer glows at the blue hour or under cloud. Day and morning are V3's colours.
- **Roof kits** (`street_detail.gd`): a tower's roof pieces faded before the fine props at its foot, in 32 readings over the two routes. They now fade by
  their true height over the street, taken from a viewer 20 m up (`VIEWER_M`), so a camera from the ground to 20 m up finds them at nothing as their cell comes up.
  A camera higher than that is a known limit: the review of this branch found a 45 m camera met the roof pieces whole, 1.000, with the fade measured from the ground; with
  the 20 m allowance the 45 m flight along James Street draws 0.000 of every batch at arrival, though by arithmetic a camera that high still sees a batch
  113 m over the street about a third drawn if its cell comes up at the full 160 m.
- **HUD** (`hud.gd`, `scoring.gd`): the progress, boost and health bars have a dark track (80 % opaque) and a light fill, 3.6:1 at least over black, sunlit snow and Color.WHITE, up from 2.1 to 2.7:1. The survival
  arrow has a black outline. The rider's colours stay: the legs read at 3:1 or better in all 28 stills measured.
- **Cells**: no change. At most 110 of 160 held with both kinds up, none turned away, and no thrash at the edge.

The boxes:

1. **Views, reversal and fades: done.** Looked at as stills in all four lights. The test reverses across an edge and checks the fade order in every cell.
2. **References: half done.** `capture.gd`'s 53 views were looked at by day and at the blue hour, and V3's stage 5 was recorded again and set beside the
   same frames of both routes. A free ride, a helicopter hop (the map jump) and a survival were looked at as stills only. Someone has to watch a dense block, the
   forest, an open hill and a jump *in motion*.
3. **Timing: the Mac is done, Windows is pending.** High at 1920 × 1080 on an M3 Pro, median and p95 in ms:

   | Light | James Street | Interlaken |
   |---|---|---|
   | Blue hour | 8.9, 11.4 | 9.4, 12.4 |
   | Day | 10.5, 12.8 | 13.0, 15.3 |
   | Overcast | 10.6, 12.8 | 12.9, 15.1 |
   | Morning | 11.5, 13.8 | 12.3, 14.8 |

   That is inside 14 and 16.7 ms. Memory is 2.8 GB static and 3.7 GB video. The first layer to reduce is the near cells: with `SKIATTLE_NEAR_DETAIL=off` High's day
   reads 9.8, 12.2 and 11.0, 14.0. Low and Medium ship without them, at 5.9 and 9.7 ms at the median on the slower route. **`your-desktop` hasn't been timed.** Commands: README, "Repeating both
   descents", with `--production --only-timing`.
4. **Traces and settings: done. The owner's approval is pending,** and V16 waits on it.

For the owner: the 24 stills of `capture_look.gd` (about a minute, `game/captures/look/`), then a ride down James Street and Interlaken on High in each light. Judge
the bough across the camera at Interlaken's frame 300 (V3 has it too) and the flat white decks and piers.

Checks, on an M3 Pro, run again after the review's fixes on `chore/v3-rollout-review` (last lines):

- `tools/validate.sh quick`: `validate: ok (quick) in 108 s, load 4.74`.
- `tools/validate.sh --only survival`: `validate: partial: 1 steps passed in 199 s, load 5.25` (`survival: PASS in 198.6s`).
- `tools/validate.sh --only one_look,street_detail,ride_mode,settings,snow,snow_contact`: `validate: partial: 6 steps passed in 127 s, load 4.79`.
- From the earlier, pre-review run (the review's fixes touch `street_detail.gd`, `hud.gd`, `capture_look.gd` and two tests):
  - `tools/validate.sh --only settings,snow,visual_cells,walker,facades,snow_contact,snow_contact_off,snow_contact_same,winter_trees,tree_collision_city,city_light,street_detail,capture_riders,secrets,free_ride,one_look`:
    `validate: partial: 16 steps passed in 332 s, load 4.65`.
  - `one_look` also passed under `SKIATTLE_PRESET=low SKIATTLE_LIGHT=day` beside 24 busy processes, in 80.7 s. It failed, as it should, with the cap cut to 90, the powder unhooked from the light and a stray
    listener on Settings.
  - `tools/ride_trace.sh diff` against 5363b80, cells forced on: `same` for `city_ski.trace` and `city_snowboard.trace`, 21 of 21 each.
- After the review: `tools/check_copies.py`: `check_copies: the pipeline's and the shaders' 67 copies of the game's numbers match it in 73 places`. `python3 -I tools/check_scenes.py`:
  `scenes: ok, each built from the files beside it (Seattle 21, baker 45/45, stevens 75/75, crystal 139/139 runs) in 0.03 s`. `tools/test_tools.sh`: `test_tools: all pass`. `tools/tracker.sh check`: `tracker: ok (128 tasks)`.
- Arrivals, from `one_look`: 113 cells of kits came up on James Street and 40 in the ravine, and the most of any batch Godot drew on the frame its cell came up was 0.000 on both;
  flown 45 m up (`ROOF_M`) along James Street, 113 cells, 0.000 too. With `VIEWER_M` at 0 the roof pieces arrived at 1.000 on that flight, so the test sees it.
- The player's saves hash the same before and after the display runs.

Committed with this: the `.uid` files V11 and V12 left out (`snow_contact`, `groove`, `visual_cells` and their tests). `lobby`, `net`, `net_ride`, `test_net`, `probe_chase_camera` and
`game/v3/` still have none. They came from elsewhere and are left for `main`.

### 2026-12-14 — Windows timing on `your-desktop`

Measured on `your-desktop` (`D:\dev\skiattle`, commit `db20726`, RTX 4070 SUPER, Ryzen 7 5800X3D, 24 GB RAM, Windows 11,
Godot 4.7-stable Vulkan Forward+, `.tools/windows.env` sourced, all caches and outputs on `D:`):

- `SKIATTLE_WINDOW=fullscreen python3 -I tools/v3_compare.py --production --out D:/tmp/v3_compare_prod_20261214_0953` (High, `1920 × 1080`, preset default light, exit 0):
  - James Street (`james-s0`): load 19,076 ms, median 2.747 ms, p95 3.931 ms, worst 10 s p95 4.051 ms, static 2,845.4 MB, video 3,646.6 MB, 1,800 frames, 0.00 m drift.
  - Interlaken (`interlaken-s0`): load 18,874 ms, median 3.124 ms, p95 4.427 ms, worst 10 s p95 4.526 ms, static 2,842.7 MB, video 3,645.7 MB, 1,800 frames, 0.00 m drift.
- `"$GODOT" --path game --script res://tools/bench.gd` (`1920 × 1032` windowed, vsync off, exit 0, `D:\dev\skiattle\game\bench\bench-20261214T100302.md`):
  - All stops p50 / p95 ms: Low 1.85 / 2.21, Medium 2.64 / 3.10, High 2.42 / 3.22, Ultra 3.09 / 4.73 (highest single-stop p95: 5.06 ms on Ultra day at `crystal_base`). All presets hold 60 fps (`p95 < 16.7 ms`).

Box 3 is now ticked. Boxes 2 and 4 remain open for the owner's in-motion review and approval.

### 2026-12-14 — Owner spot check on Interlaken frame 300

Owner checked Interlaken frame 300's conifer bough in motion on High and judged it acceptable ("its ok"). Boxes 2 and 4 remain open for full motion review and combined-city approval.
