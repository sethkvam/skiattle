# V6: Light the city

State: open
Status: blocked
Lane: Look
Needs: V3
Branch: -

## Task

Use the lighting Godot already has. SDFGI, VoxelGI, volumetric fog, reflections, and 4.7's HDR output and `AreaLight3D`
(see V3's comment for what's new). Today only Ultra turns on any indirect light, as screen-space SSIL, and the default
High has none. Snow is the game's main surface and reflects a lot of light, so bounce light should show more here than
in most games.

Find what holds up at this scale. Dynamic light across a whole city is the likeliest place for Godot to fall short of
Lumen, in an agent's untested judgement from 2026-11-03, so measure that: SDFGI's reach over a map this size, light leaking
through thin walls and flat-shaded boxes, and the cost on the owner's M3 Pro under Metal. Add a new preset or settings
where it earns them, and keep Medium as `test_settings.gd` expects it unless the test says otherwise.

No rider, autopilot or collider changes, so no ride may move.

## Touches

`game/assets/environment.tres`, `game/scripts/settings.gd`, `game/scripts/settings_screen.gd`, `game/tools/test_settings.gd`,
README (Graphics settings).

## Done when

- [ ] Each of SDFGI, VoxelGI, volumetric fog, reflections, HDR output and `AreaLight3D` is tried, with its cost and captures in the README, and a kept-or-rejected reason.
- [ ] `tools/bench.gd` on the Mac and the desktop stays under 16.7 ms at p95 on the preset V4 names.
- [ ] `test_settings.gd` passes, and a full `tools/ride_trace.sh` is byte-identical to `main`.
- [ ] The owner has looked at it on a display.

## Comments

### 2026-11-03

Filed from the owner's notes. It waits on V3, so it runs only after the owner has chosen to stay in Godot.
