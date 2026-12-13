# V16: Apply the shared winter treatment to the three ski areas

State: open
Status: blocked
Lane: Baker
Needs: V8
Branch: -

## Task

Adapt the proven Seattle render components to Baker, Stevens and Crystal using the
shared resort builder. Reuse snow, contact and tree providers with each area's terrain
and tree metadata. Preserve local treelines, lift visibility, trail markings and sky.
V10's `snow_mask` keeps the areas'
`ROCK`, `ROAD` and `CANOPY` as they are. Keep Seattle storefronts and street placements out. Start with Baker as a smoke check.

## Touches

game/tools/build_resort_scene.gd, shared visual providers, resort capture and setup tests.

## Done when

- [ ] Rebuild all three areas. Compare a treed run, open snow and a lift approach per area with capture_resorts.gd and a moving chase view. Check skis and board.
- [ ] Pass tree_collision_baker, tree_collision_stevens and tree_collision_crystal. Verify a Seattle to resort to Seattle switch releases old cells, tracks and materials.
- [ ] Record timing and memory per area and compare rides against main. Leave unavailable display checks open.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.
