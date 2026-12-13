# V10: Carry the V3 snow surface across Seattle

State: open
Status: blocked
Lane: Look
Needs: V3, V9
Branch: chore/v3-rollout-review

## Task

Extract the snow includes and terrain setup from game/v3/winter.gd into a shared
rendering component. Attach once per Seattle terrain including free ride. Keep the V3
reference reproducible. Use world coordinates and fade fine grain with distance. Preserve
Terrain3D region blending, non-snow surfaces and existing preset choices. If generated shader
anchors change, report the incompatibility and restore the original material.

**A snow mask.** V3's splice dresses every terrain pixel. Derive an explicit `snow_mask` from Terrain3D's colour map and
scale the grain, the wind ridges, the roughness and the snow's light by it. `SNOW` and `GROOMED` are snow. These keep the
colour and shading they have today: Seattle's `SHORE`, `CANOPY` and the landmark plazas the modules paint
(`pipeline/50_export_engine.py`), and the ski areas' `ROCK`, `ROAD` and `CANOPY` (`pipeline/r50_export.py`). Decide how
`BARE`, the greyed snow under leafless crowns, reads and say so.

**A borrowed material.** Duplicate the `Terrain3DMaterial` with `duplicate(true)` before touching it and put the original
back in `_exit_tree()`. A shallow copy shares `_shader_parameters` with the original, so parameters leak into it. Hold the
copy until the original is assigned: Terrain3D's meshes still point at it. `game/v3/winter.gd` does both since Wave 0.

## Touches

game/v3/snow*.gdshaderinc, game/v3/winter.gd, game/shaders/, Seattle terrain setup, settings tests, a new
game/tools/ splice test and tools/validate.sh.

## Done when

- [x] A focused headless test, its own step in `tools/validate.sh`, covers the splice (one include after repeated setup), teardown, a missing anchor, no generated shader and the original material, parameters included, on every fallback. The settings step passes.
- [x] Check `snow_mask` against each named colour of both exporters, and on a display compare a beach, a wooded park, a landmark plaza and a ski area's rock and road before and after.
- [ ] Compare shade, crest, distant shimmer and a region seam on James Street and a free ride outside V3 in morning, dusk and overcast. Record the incremental cost.
- [x] Check a scene switch leaves other maps unchanged. Terrain height and collision data are identical.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-12 — Contract locked

The colour-map mask, the borrowed material and the gate's splice test are approved.

### 2026-12-12 — Built, third box open

Seattle now wears the snow on every run and in free-ride: `seattle.gd` attaches `scripts/snow_surface.gd`, which splices
`shaders/snow.gdshaderinc` and `shaders/snow_light.gdshaderinc` (moved from `game/v3/`) into a deep copy of the terrain's
material. README, "Seattle's snow (V10)", has the mask's limits, the pictures' numbers and the frame times.

**`BARE` is snow.** It is the greyed snow under leafless crowns, and a skier rides over it as snow, so it takes the full
grain and light and keeps its grey from the colour map. `SHORE` and the Quad's petals are nearly as bright and stay out on
their warmth. The Interlaken ravine and the other wooded parks would otherwise switch between two kinds of snow at every crown.

**For V6 and V11.** `SnowSurface.attach(map)` returns the map's one surface. `apply_light("day" | "morning" | "dusk" |
"overcast")` picks the V3 study's values and `set_light_params()` sets any of `PARAMS`. Another shader gets the same snow from
the two includes (the note at the top of `snow.gdshaderinc`). `pr_snow_diffuse()` and `pr_snow_specular()` read no varyings.

**A `light()` replaces the engine's for the whole terrain**, so the ground outside the mask uses a copy of Godot 4.7.2's
Burley and GGX terms. A Godot upgrade should repeat the mask-at-0 comparison.

Checks, on an M3 Pro:

- `test_snow.gd` passes in about 15 s. It fails with a shallow copy, with no restore, and with a mask that lets the shore in.
- Display, High, 1920 × 1080, eleven still views: mask held at 0 against the built material, and the V3 reference against
  the old splice, are each within 1 of 255, but for one pixel in each of two views in the first. Looked at a beach on the
  Sound, a wooded slope, Red Square, and Baker's rock and road.
- `v3/descent.gd -- stage=5` on the display rides James Street to 1,026.6 m in its minute, with no script or shader error.
- `tools/ride_trace.sh` on the city, ski and snowboard, before and after: both traces the same byte for byte, 21 of 21
  runs each. Heights at 81 points are equal with the snow on and off. Baker keeps its own material after Seattle closes.

**Open.** The third box: production has only `day` until V6, so James Street and a free ride outside V3 have not been
compared in morning, dusk and overcast, and nobody has judged distant shimmer in motion. One region seam was looked at, in
`day`, and shows no line. The still views cost roughly 0 to 1.5 ms on High and under 1 ms on Low, on a busy machine; the
moving passes with `tools/v3_compare.py --production` and Windows have not run.

**For the owner.** Settled in the review below: Low and Medium keep the plain ground, as `docs/V3-ROLLOUT.md` says.

`Needs: V3` stays, and V3 is still open, so this stays `blocked` and merges to the rollout branch only.

### 2026-12-12 — Review fixes

- **Presets.** The surface follows the shadow setting: `Settings.SNOW_SURFACE_SHADOWS` is `["high", "ultra"]`.
  `seattle.gd` attaches it only then, and `Settings.apply_map()` attaches or frees it as the preset changes, which puts the
  map's own material back by identity in `_exit_tree()`. `v3/winter.gd` still dresses stage 5 on every preset: it attaches
  its own surface and pins it (`SnowSurface.pinned`), so a preset change leaves it until the study leaves. README, "Seattle's
  snow (V10)", no longer carves out Low and Medium. `test_snow.gd` switches Seattle Low, Medium, High, Ultra, Low, High, checks
  the original material (object and parameters) and the uniforms each time, a Low preset with each shadow tier, and the
  pinned surface.
- **Lamps.** `snow_light.gdshaderinc` tints the penumbra blue for a directional light only (`LIGHT_IS_DIRECTIONAL`), so V7's
  omni and spot lights no longer ring blue at the edge of their pool, and the snow's specular is scaled by `SPECULAR_AMOUNT`
  as the ground's is. Headless compiles no shader: look at a street lamp on a display (still open, with the third box).
- **Mask at 0.** `pr_snow_scale` (default 1) multiplies `pr_snow`; set it to 0 to repeat the mask-at-0 parity check with no
  shader edit. README documents the check.
- **Lights reset.** `apply_light()` puts every parameter a light changes back to its `PARAMS` value before applying the
  light's, keeping `pr_everywhere` and `pr_snow_scale`. Tested: a changed `pr_sss` returns on `day`.
- **No drift in the paints.** `test_snow.gd` reads every `NAME = (r, g, b)` of `50_export_engine.py` and `r50_export.py`
  and every `[list(NAME),` a pipeline module hands over as `ground_paint`, and fails on one that its tables don't classify,
  or on a pipeline file that writes `ground_paint` and isn't listed in `PAINTERS`.
- **Nits.** The snow step's timeout is 300 s. One snow include without the other is a splice failure, not a second copy
  (tested). `snow_surface.gd.uid` and `test_snow.gd.uid` are committed, as most scripts' are.

Checks, last lines as run:

- `tools/validate.sh quick`: `validate: ok (quick) in 137 s, load 5.80`
- `tools/validate.sh --only settings`: `validate: partial: 1 steps passed in 17 s, load 5.59`
- `tools/validate.sh --only settings,snow`: `validate: partial: 2 steps passed in 33 s, load 4.84`
- `tools/test_tools.sh`: `test_tools: all pass`; `tools/tracker.sh check`: `tracker: ok (128 tasks)`

The third box stays open. The frame cost in the README is measured with the surface forced on Low; Low and Medium no longer
ship it.

### 2026-12-12 — Wave 1 integration

Merged into `chore/v3-rollout-review` with V12, V5 and V14.

- `test_snow.gd` points `Settings.path` at its scratch folder and applies High before it loads Seattle, so it passes whatever the
  player saved and under `SKIATTLE_PRESET=low`.
- `winter.gd` takes the surface away when it leaves, if it attached it and the preset then doesn't want one. Before, plain ground came
  back only at the next preset change. It goes in a deferred call, since the map can't drop a child while it is dropping the study.
  Tested both ways: a study that leaves on Low, and one begun on Low that leaves on High.
- `SKIATTLE_PRESET=low tools/validate.sh --only snow`: `validate: partial: 1 steps passed in 18 s, load 3.98`.
