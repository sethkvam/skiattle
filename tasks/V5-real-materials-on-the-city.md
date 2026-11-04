# V5: Real materials on the city's walls and snow

State: open
Status: blocked
Lane: Look
Needs: V3
Branch: -

## Task

Roll out across the city what V3 proves on one block: PBR brick, stone and glass, normal maps, weathering and good
snow. Today `shaders/building.gdshader` gives every ordinary building one vertex colour, a regular window grid and a
white roof. Godot should match Unreal closely here, per object, so this is about content, and it's probably the largest gain
per hour. Both are an agent's judgement from 2026-11-03, untested until V3.

Keep what depends on the shader working:

- `scripts/walker.gd` reads a facade's style from the meshes' vertex alpha, to tell what can be climbed, and C1's climb
  assumes the shader's window every 3.4 m. A wall that looks climbable must still be climbable.
- `pipeline/90_preview.py` mirrors the shader's rules, so change it to match or say it no longer does.
- Tiling must not shimmer at distance. The window grid is box-filtered by its screen footprint for that reason.

The rider, autopilot and colliders don't change, so no ride may move.

## Touches

`game/shaders/`, `game/assets/` materials, `pipeline/90_preview.py`, the terrain's snow material.

## Done when

- [ ] Captures of the Kerry Park view and three street views, before and after, on High.
- [ ] `tools/bench.gd` on the Mac and the desktop stays under 16.7 ms at p95 on the preset V4 names, with the cost in the README.
- [ ] A full `tools/ride_trace.sh` is byte-identical to `main`, and `test_walker.gd` passes.
- [ ] The owner has looked at it on a display.

## Comments

### 2026-11-03

Filed from the owner's notes. It waits on V3, so it runs only after the owner has chosen to stay in Godot.
