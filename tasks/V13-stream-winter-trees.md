# V13: Stream the Interlaken crowns across Seattle

State: open
Status: blocked
Lane: Look
Needs: V12
Branch: -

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

- [ ] Round-trip mixed tiles and empty cells. Check one visible representation per tree at steady state, stable variants on re-entry and exact transform counts. The test is a step of `tools/validate.sh`. tree_collision_city passes.
- [ ] Compare Interlaken, Kinnear and a free camera jump to a wooded area away from the courses. Inspect close branch tips, visibility through forks and transitions at speed.
- [ ] Report each level's triangles and radius and the shadow pass's cost. Assert in the test that a still camera rewrites no tile and a moving one rewrites only active tiles.
- [ ] Record active stands, triangles, worst frame, load and memory after two loops. Verify unloading returns to the same bound.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-12 — Contract locked

The middle crown is now required. The 80 to 100 m radius, the shadow budget and active-tile masking are approved.
