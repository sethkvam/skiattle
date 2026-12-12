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
every frame. Include a cheaper middle distance if silhouettes jump. Avoid a second set of
lidar trees from street.gd. Keep the independent TreeCollision data intact.

## Touches

game/v3/forest.gd, shared tree meshes, V12 provider, tree visual indexing and tests.

## Done when

- [ ] Round-trip mixed tiles and empty cells. Check one visible representation per tree at steady state, stable variants on re-entry and exact transform counts. tree_collision_city passes.
- [ ] Compare Interlaken, Kinnear and a free camera jump to a wooded area away from the courses. Inspect close branch tips, visibility through forks and transitions at speed.
- [ ] Record active stands, triangles, worst frame, load and memory after two loops. Verify unloading returns to the same bound.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.
