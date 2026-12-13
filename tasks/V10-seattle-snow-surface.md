# V10: Carry the V3 snow surface across Seattle

State: open
Status: blocked
Lane: Look
Needs: V3, V9
Branch: -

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

- [ ] A focused headless test, its own step in `tools/validate.sh`, covers the splice (one include after repeated setup), teardown, a missing anchor, no generated shader and the original material, parameters included, on every fallback. The settings step passes.
- [ ] Check `snow_mask` against each named colour of both exporters, and on a display compare a beach, a wooded park, a landmark plaza and a ski area's rock and road before and after.
- [ ] Compare shade, crest, distant shimmer and a region seam on James Street and a free ride outside V3 in morning, dusk and overcast. Record the incremental cost.
- [ ] Check a scene switch leaves other maps unchanged. Terrain height and collision data are identical.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-12 — Contract locked

The colour-map mask, the borrowed material and the gate's splice test are approved.
