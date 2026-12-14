# V16: Apply the shared winter treatment to the three ski areas

State: open
Status: ready-for-human
Lane: Baker
Needs: V8
Branch: chore/v3-rollout-review

## Task

Adapt the proven Seattle render components to Baker, Stevens and Crystal using the
shared resort builder. Reuse snow, contact and tree providers with each area's terrain
and tree metadata. Preserve local treelines, lift visibility, trail markings and sky.
V10's `snow_mask` keeps the areas'
`ROCK`, `ROAD` and `CANOPY` as they are. Keep Seattle storefronts and street placements out. Start with Baker as a smoke check.

## Touches

game/scripts/resort.gd, shared visual providers, resort capture and setup tests. build_resort_scene.gd needed no change.

## Done when

- [ ] Rebuild all three areas. Compare a treed run, open snow and a lift approach per area with capture_resorts.gd and a moving chase view. Check skis and board.
- [x] Pass tree_collision_baker, tree_collision_stevens and tree_collision_crystal. Verify a Seattle to resort to Seattle switch releases old cells, tracks and materials.
- [ ] Record timing and memory per area and compare rides against main. Leave unavailable display checks open.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-13 — Built, measured on the Mac

On High and Ultra, Baker, Stevens and Crystal have V10's snow, V11's tracks and powder and V13's crowns, from Seattle's own scripts. Low and Medium
are as built, and the preset switches them live. No street kit, storefront or street site goes to an area. README: "The winter pass (V16)".

1. **Comparison: half done.** The three areas were rebuilt (`make resort-scenes`, 8 s) and drawn on High and Medium: a run through the trees and an open
   one by the chase camera on skis and on the board, and a lift approach each, 54 stills. An agent looked at them. Nobody has watched a ride *in motion*, so the box stays open.
2. **Collisions and the switch: done.** `resort_winter` goes Seattle, Baker, Stevens, Crystal, Seattle: the last map's cells, tracks, materials and meshes are
   freed on each leg, with no orphan, the same 10,556 nodes and the same 3 listeners on Settings at the end.
3. **Timing, memory and rides: Windows is pending.** High at 1920 × 1080 on an M3 Pro, 45 s on skis, median and p95 in ms, then static and video memory:

   | Area | Through the trees | Open | The thickest trees | Memory |
   |---|---|---|---|---|
   | Baker | 11.2, 14.0 | 10.3, 13.4 | 11.1, 14.2 | 333, 804 MB |
   | Stevens | 10.7, 13.7 | 10.5, 13.4 | 11.9, 14.8 | 335, 802 MB |
   | Crystal | 13.7, 16.2 | 11.0, 13.8 | 12.5, 15.3 | 549, 989 MB |

   That is inside 14 and 16.7 ms, but I-5 at Crystal only just: its worst ten seconds have a p95 of 17.1. **`your-desktop` hasn't been timed**:
   `capture_resorts.gd -- --time`. The rides were compared with `ad7ef2b`, the rollout's base, not with `main`.

Two things to know when reviewing:

- **Crystal's crowns reach 60 % as far** (`CROWN_REACH` in `resort.gd`), because at Seattle's distances I-5 took 15.2 ms. The plain cones start at 108 m there, not 180.
- **`snow_surface.gd` now dresses the material the terrain wears instead of a copy.** Handing Terrain3D another material makes it build its collision body again, and
  Baker's Legendary Banked Slalom then rode about a millimetre differently from tick 3180. This changes V10's code for Seattle too, whose rides are the same.
  `test_snow.gd` and `test_resort_winter.gd` now check that the collision body stays, and both fail on the old way.

For the owner: ride Nosedive, Outerlimits and I-5 on High. Judge where Crystal's cones start, the dark green ground under the trees, and the snow burning out to white toward the sun
below Stevens' Hogsback Express. V8's look, which this follows, still waits for approval.

Checks, on an M3 Pro, on the final code (last lines):

- `tools/validate.sh quick`: `validate: ok (quick) in 114 s, load 4.62`.
- `tools/validate.sh --only tree_collision_baker,tree_collision_stevens,tree_collision_crystal,resort_winter,resort_winter_off,resort_winter_same,settings,snow,snow_contact,snow_contact_off,snow_contact_same,winter_trees,one_look`:
  `validate: partial: 13 steps passed in 168 s, load 8.41`.
- `tools/validate.sh --only city_light,bus,banked_slalom,resort_events,heli,free_ride,street_detail,scenes`: `validate: partial: 8 steps passed in 284 s, load 6.60`.
- `SKIATTLE_PRESET=low tools/validate.sh --only resort_winter,snow`: `validate: partial: 2 steps passed in 49 s, load 4.94`.
- `tools/ride_trace.sh diff` against `ad7ef2b`: `same` for all eight traces on skis and the board: Baker 45 runs, Stevens 75, Crystal 139 and the city 21.
- `tools/check_copies.py`: `check_copies: the pipeline's and the shaders' 67 copies of the game's numbers match it in 73 places`. `python3 -I tools/check_scenes.py`:
  `scenes: ok, each built from the files beside it (Seattle 21, baker 45/45, stevens 75/75, crystal 139/139 runs) in 0.04 s`. `tools/tracker.sh check`: `tracker: ok (128 tasks)`.
- The player's saves hash the same before and after the display runs.

### 2026-12-13 — Reviewed and merged into the rollout branch

- `snow_surface.gd` holds the material it dressed, so freeing the terrain first no longer leaves snow on the scene file's material. It also counts the surfaces on each
  material: two instances of one map share it, and the snow now stays until the last of them leaves, in either order. `test_snow.gd` checks both and fails on the old code.
- `test_resort_winter.gd` asserts each area's reach: 1.0 at Baker and Stevens, 0.6 at Crystal.
- Crystal's tree shadows change from crown to cone at 99 m with no dither. It is in the README's known limits; nobody has looked for it in motion.

Boxes 1 and 3 stay open, as above. Checks on `chore/v3-rollout-review` with V15 and V16 merged, on an M3 Pro (last lines):

- `tools/validate.sh --only settings,snow,visual_cells,walker,facades,snow_contact,snow_contact_off,snow_contact_same,winter_trees,tree_collision_city,tree_collision_baker,tree_collision_stevens,tree_collision_crystal,city_light,street_detail,capture_riders,secrets,free_ride,one_look,resort_winter,resort_winter_off,resort_winter_same`:
  `validate: partial: 22 steps passed in 377 s, load 5.64`.
- `SKIATTLE_PRESET=low tools/validate.sh --only snow,resort_winter,one_look`: `validate: partial: 3 steps passed in 90 s, load 5.55`.
- `tools/validate.sh quick`: `validate: ok (quick) in 105 s, load 5.63`.
- `tools/check_copies.py`: `check_copies: the pipeline's and the shaders' 67 copies of the game's numbers match it in 73 places`. `python3 -I tools/check_scenes.py`:
  `scenes: ok, each built from the files beside it (Seattle 21, baker 45/45, stevens 75/75, crystal 139/139 runs) in 0.04 s`. `tools/test_tools.sh`: `test_tools: all pass`.
  `tools/tracker.sh check`: `tracker: ok (128 tasks)`.

### 2026-12-14 — Owner in-motion spot checks

- **Crystal I-5 (99 m shadow / 108 m cone transition):** Owner checked in motion on High and judged it acceptable ("looks ok I think").
- **Stevens Hogsback sun glare:** Owner tried to locate it in-game and flagged that the ski-resort map is too hard to read and has no compass; filed [U8](U8-slopes-style-resort-map-and-compass.md) to overhaul the resort map and add a compass (mimicking the Slopes app).

Boxes 1 and 3 remain open (Stevens Hogsback check and `your-desktop` `capture_resorts.gd -- --time`).
