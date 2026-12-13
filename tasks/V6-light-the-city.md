# V6: Carry blue hour and weather across Seattle

State: open
Status: blocked
Lane: Look
Needs: V10, V5
Branch: -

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

- [ ] Pass settings including repeated changes of preset, light and scene. Verify no duplicate sun, weather emitter or material mutation across maps.
- [ ] Check each preset's default light, `SKIATTLE_LIGHT`, an unknown value, and a Medium and a custom file saved before the setting existed. `_medium_is_as_built()` passes unchanged.
- [ ] Check that one snowfall emitter follows the chase, free, scope and heli cameras and goes when the light changes.
- [ ] Pair both descents and Kerry Park in all three lights. Check snow contrast, warm windows, skyline separation, rider visibility and HUD readability.
- [ ] Record shared performance and trace checks. Obtain owner display review.

## Comments

### 2026-11-03

Filed from the owner's notes. It waits on V3, so it runs only after the owner has chosen to stay in Godot.

### 2026-12-12

Rescoped after the two V3 rides. Follow the [shared rollout checks](../docs/V3-ROLLOUT.md).

### 2026-12-12 — Contract locked

The light setting, its preset defaults, the per-map environment and the camera-following snowfall are approved.
