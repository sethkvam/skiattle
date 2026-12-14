# V13: Stream the Interlaken crowns across Seattle

State: open
Status: ready-for-human
Lane: Look
Needs: V12
Branch: chore/v3-rollout-review

## Task

Use game/v3/forest.gd's six seeded meshes with V12. Index the existing t_ and d_
transforms by cell once during export or tile loading. Retain each original transform and
a stable ID. Switch between original and detailed stands without rewriting a kilometre tile
every frame. Avoid a second set of lidar trees from street.gd. Keep the independent
TreeCollision data intact.

**Three levels.** The detailed crown inside 80 to 100 m, a middle crown of about 300 to 500 triangles past it, then the
original tile mesh. Keep the near radius that tight: the V3 stands were 500 trees on one route, and the city has 893,796.

**A shadow budget.** Say which levels cast shadows and how far, and measure the shadow pass by itself in a dense stand.

**Mask only the active tiles.** Hide the originals under a detailed stand in the tiles the camera is in or near. Change a
tile's mask when its cells change, and never rebuild a full tile's `MultiMesh` in a frame.

## Touches

game/v3/forest.gd, shared tree meshes, V12 provider, tree visual indexing, tests and tools/validate.sh.

## Done when

- [x] Round-trip mixed tiles and empty cells. Check one visible representation per tree at steady state, stable variants on re-entry and exact transform counts. The test is a step of `tools/validate.sh`. tree_collision_city passes.
- [ ] Compare Interlaken, Kinnear and a free camera jump to a wooded area away from the courses. Inspect close branch tips, visibility through forks and transitions at speed.
- [ ] Report each level's triangles and radius and the shadow pass's cost. Assert in the test that a still camera rewrites no tile and a moving one rewrites only active tiles.
- [ ] Record active stands, triangles, worst frame, load and memory after two loops. Verify unloading returns to the same bound.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-12 — Contract locked

The middle crown is now required. The 80 to 100 m radius, the shadow budget and active-tile masking are approved.

### 2026-12-12 — Built

`game/scripts/winter_trees.gd` (the provider), `game/scripts/tree_crowns.gd` (the crowns), three shader files,
`game/tools/test_winter_trees.gd` (the `winter_trees` step of `tools/validate.sh`, about 25 s, in `city` and the full gate).
`seattle.gd` registers it. README, "Winter trees near the camera (V13)", has the design, the figures and the limits.
`settings.gd`, `visual_cells.gd` and `tree_collision.gd` are unchanged.

- **The mask is a shader's, not a buffer's.** A tile's node carries 256 bits as instance uniforms, so no `MultiMesh` is ever
  written. A cell's bit is set in the same call that adds its crowns. A tile with no bit set wears its own material.
- **Levels:** detailed 6,580 (conifer) and 1,682 (broadleaf) triangles to 80–100 m, middle 482 and 488 to 150–180 m, then the tile.
  Cells load at 196 m and go at 240 m.
- **Shadow budget:** the middle crown casts for itself and the detailed one, to 165 m. The detailed crown casts none.
- **The V3 study** still plants its own crowns, so `v3/winter.gd` detaches these from its stage 2 on.

Why three boxes stay open:

- **Box 2 (looking).** Needs the owner, or a display run in motion. I looked at stills only, High at 1080p: Interlaken, the dense
  conifers at (6816, -12384), Kinnear and the ravine, crowns on and off. The same trees stood in the same places, with no holes
  and no shader error. Look at the swap to the tile's fuller, darker cone between 150 and 180 m, at speed, and at branch tips up close.
- **Box 3 (the shadow pass's cost).** The triangles and radii are reported, and the test asserts that a still camera writes no tile and a
  moving one writes only the tiles whose cells changed. The shadow pass hasn't been timed: the still frames sat at the display's 144 Hz
  cap. Only its draws are known (315 to 1,060 at Interlaken, 8.5 to 9.8 M triangles).
- **Box 4 (worst frame, load and memory after two loops).** The test shows the same cells, trees, batches, bytes and nodes after the last
  two of three loops, headless. The worst frame, the load time and real memory need a display run on the Mac and on
  `your-desktop`.

In box 1, every one of the city's 445 tiles holds both kinds, so tiles with one kind or none are tested by leaving a file out.

Checks, with each run's last line:

- `tools/validate.sh --only tree_collision_city,visual_cells,winter_trees`: `validate: partial: 3 steps passed in 27 s`.
- `tools/validate.sh quick`: `validate: ok (quick) in 119 s`.
- `tools/validate.sh --only settings,snow,free_ride,facades`: `validate: partial: 4 steps passed in 151 s`. `start_check` and `tools` passed too.
- `tools/ride_trace.sh` on the city's 21 ski runs, `SKIATTLE_NEAR_DETAIL` off and then on: `same: city_ski.trace (21 runs, 4751 seconds)`.
- The test fails as it should with the join on leaving removed and with the mark never cleared.
- **`capture_riders` fails, and it fails on d77f0a0 too** (2 of 2 runs each way): `seattle.gd`'s `set_facade_detail()` (V5) is called by
  Settings before the map's `_ready()` has made the materials, so it logs a script error. Not fixed here.

### 2026-12-12 — Reviewed and merged to the rollout branch

- **A box for each batch.** `custom_aabb` and the visibility range go by a batch's own trees and not its whole cell's. At Interlaken 61
  detailed and 158 middle batches are in reach, from 92 and 187. The shadow passes cull by the same boxes; their draws haven't
  been counted again.
- **`detach()` waits for running tasks once.** It freed the crowns' node with tasks running and waited for each twice, which Godot
  logs as `Invalid Task ID`. The test counts the engine's errors there now.
- **The detailed crowns are compared with `v3/forest.gd`'s meshes** in the test: vertices, normals, colours and triangles.
- **`capture_riders` passes** on the merged branch, where `seattle.gd` waits for its materials.
