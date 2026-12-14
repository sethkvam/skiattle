# V6: Carry blue hour and weather across Seattle

State: open
Status: blocked
Lane: Look
Needs: V10, V5
Branch: chore/v3-rollout-review

## Task

Share the sky, sun, fog, window emission and snow response from game/v3/winter.gd
with normal Seattle rendering. Keep the existing time and preset controls authoritative.
Use blue hour as the reference and retain distinct morning and overcast looks. Restore
prior environment state on exit. Preserve Medium as built. V15 owns optional trials.

**A light setting.** Add `"light": ["day", "dusk", "morning", "overcast"]` to `OPTIONS` and every entry of `PRESETS` in
`game/scripts/settings.gd`, with its labels and row in `settings_screen.gd`. `low` and `medium` default to `"day"`, the
light the game has today, so `Medium (as before)` and `_medium_is_as_built()` still hold. `high` and `ultra` default to
`"dusk"`, V4's signature blue hour. `SKIATTLE_LIGHT` overrides the light for one run and leaves the saved file alone, as
`SKIATTLE_PRESET` does. A settings file saved before this has no `light` key, and `read_file()` fills a missing key from
High: take it from the preset the file names instead, and `"day"` for a custom one, so a saved Medium stays Medium.

**One environment per map.** `environment.tres` is shared by every map. Duplicate `WorldEnvironment.environment` for each
map instance before changing it. `apply_map()` sets the sun's direction and the sky again on every settings change, so
the light has to be applied there and not only once at load.

**Snowfall on the camera.** Attach the overcast flakes to the active camera, or to a node that tracks it. Never parent
them to `Ride.chase`: the free camera, the scope and the heli view would ride without snow.

## Touches

game/assets/environment.tres, sky and lighting shaders, game/scripts/settings.gd, settings_screen.gd and game/tools/test_settings.gd (the gate's `settings` step).

## Done when

- [x] Pass settings including repeated changes of preset, light and scene. Verify no duplicate sun, weather emitter or material mutation across maps.
- [x] Check each preset's default light, `SKIATTLE_LIGHT`, an unknown value, and a Medium and a custom file saved before the setting existed. `_medium_is_as_built()` passes unchanged.
- [x] Check that one snowfall emitter follows the chase, free, scope and heli cameras and goes when the light changes.
- [ ] Pair both descents and Kerry Park in all three lights. Check snow contrast, warm windows, skyline separation, rider visibility and HUD readability.
- [ ] Record shared performance and trace checks. Obtain owner display review.

## Comments

### 2026-11-03

Filed from the owner's notes. It waits on V3, so it runs only after the owner has chosen to stay in Godot.

### 2026-12-12

Rescoped after the two V3 rides. Follow the [shared rollout checks](../docs/V3-ROLLOUT.md).

### 2026-12-12 — Contract locked

The light setting, its preset defaults, the per-map environment and the camera-following snowfall are approved.

### 2026-12-12 — Built, the display boxes open

On `feat/v6-light-the-city`, from `chore/v3-rollout-review` at `f5435c8`. README, "Seattle's light (V6)", has the four
looks side by side, the presets, the saved files and the limits.

**What it is.** `game/scripts/city_light.gd` is one node a map. It holds the map's own deep copy of `environment.tres` and the
table of lights, and `Settings.apply_map()` calls `apply(light, effects)` on it after everything else a setting changes.
`seattle.gd` attaches it; `apply_map()` attaches one to a ski area, which keeps its day until V16 but no longer writes
its preset into the environment all the maps share. `v3/dusk_sky.gdshader` moved to `shaders/winter_sky.gdshader`, code
unchanged, as V10 moved the snow's includes; `winter.gd` loads it from there.

**Choices.**

- **Snow falls in overcast alone,** on High and Ultra, as the contract above says ("the overcast flakes", "goes when the light
  changes"). The default blue hour and the morning have clear skies.
- **Rooms are lit at dusk and in the morning alone.** V3 lit 18 % of them at 0.25 in overcast; the brief for this slice
  asks for none.
- **The effects follow the shadow tier,** as V5's window rooms and V10's snow do. A light picked by hand on Medium changes
  the sky, sun and haze, and its windows stay dark.
- **The sun's width stays the preset's.** V3 set 0.53° in the morning and 0 otherwise.
- **An unknown light in a file** is treated as a missing one: the light of the preset the file names, or the day.
- **A saved High moves to the blue hour,** since the light follows the preset the file names.

**The V3 study** stands the map's light aside (`hold_day()`) at every stage and gives it back on leaving. What `setup()` leaves
on the environment, sky, sun and snow parameters, and its snowfall, is the same as on `f5435c8` at stages 1, 3 and 5, in
dusk, morning and overcast, on Medium, High and Ultra (27 setups dumped headless from each tree and compared). Its stage 0
is the shipped game, so it wears the blue hour on High unless `SKIATTLE_LIGHT=day`.

**The snowfall's cameras.** `test_city_light.gd` uses the game's chase and free cameras and two plain ones. The helicopter and
biathlon tests were also run once on High in overcast with a probe beside them: `ChaseCamera`, `Camera` (the free one), `Scope`
(12,788 frames) and `HeliCamera` (5,531) each had exactly one snowfall, at most 0.00002 m off its place, and the ski areas
had none.

**Rides.** `tools/ride_trace.sh` on the city, ski and snowboard: the same byte for byte as on `f5435c8`, 21 of 21 runs
passing on each, on High at dusk and again on High in overcast with the snow falling.
`same: city_ski.trace (21 runs, 4751 seconds)`, `same: city_snowboard.trace (21 runs, 4878 seconds)`. The ski areas' runs weren't
traced.

**A first look on the Mac's display.** Ten stills at 1920 x 1080: Kerry Park and James Street, with no rider and no HUD, in the four
lights on High and at dusk on Medium. No shader or script error was logged. At dusk V5's windows are lit on High and dark on
Medium, and the towers stand clear of the sunset. One thing to judge: **the flakes are the study's 3.3 cm boxes in plain shaded
white, and in a still the near ones read as grey cubes against the pale sky.** They are left as the study had them, for the
owner to judge; a small round unshaded flake would be a change to `_let_it_snow()` alone.

**Open, for a display and the owner.** The last two boxes. Nothing has been drawn in motion or timed:

- Both descents and Kerry Park in dusk, morning and overcast (`SKIATTLE_LIGHT`, or Light on the settings screen): snow
  contrast, warm windows, the skyline, the rider and the HUD's text against a dusk street.
- Whether Medium at the blue hour is worth offering.
- The snowfall in motion. Flakes travel with the camera, so they don't streak.
- `tools/v3_compare.py --production --light dusk` (and `morning`, `overcast`, `day`) on the Mac and on `your-desktop`.

`Needs:` stay open, so this stays `blocked` and merges to the rollout branch only.

Checks, last lines as run:

- `tools/validate.sh quick`: `validate: ok (quick) in 116 s, load 9.04`
- `tools/validate.sh --only settings,snow,facades,city_light`: `validate: partial: 4 steps passed in 61 s, load 7.67`
- `tools/validate.sh --only tracker,tools` (with `tools/test_tools.sh`): `validate: partial: 2 steps passed in 34 s, load 12.99`
- `tools/tracker.sh check`: `tracker: ok (128 tasks)`

### 2026-12-12 — Reviewed and merged to the rollout branch

These replace what the choices above say of them:

- **Windows light up on every preset.** Medium and Low at the blue hour and in the morning have lit flat panes: two values in the
  facade shader and no draw call. Only the falling snow still goes by `LIGHT_EFFECTS_SHADOWS`.
- **Flakes are soft unshaded quads,** 5 cm wide and as bright as the overcast sky at its horizon. None is drawn within 0.6 m of the
  lens, and their box stands 6 m before a level camera. No display has drawn them yet.
- **No snow inside the secret buildings.** `Secrets.is_indoors()` looks straight up for the building's own ceiling. The Underground's
  ramps and the Space Needle's deck count as outdoors.
- **`CityLight.lit`** says when the map's light changes. V7's lamps follow it, at the blue hour alone, and stay off while a study
  holds the day.
- **`bench.gd` records the light** each pass wore.

### 2026-12-14 — Owner spot check on overcast snowfall under Ultra TAA

Owner rode overcast Seattle on Ultra (with TAA) and judged the quad snowfall acceptable ("its fine"). Boxes 4 and 5 remain open for full multi-light review and approval.
