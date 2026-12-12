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

## Touches

game/v3/snow*.gdshaderinc, game/v3/winter.gd, game/shaders/, Seattle terrain setup, settings tests.

## Done when

- [ ] A test covers repeated setup, teardown, a missing anchor and the original material on fallback. The settings step passes.
- [ ] Compare shade, crest, distant shimmer and a region seam on James Street and a free ride outside V3 in morning, dusk and overcast. Record the incremental cost.
- [ ] Check a scene switch leaves other maps unchanged. Terrain height and collision data are identical.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.
