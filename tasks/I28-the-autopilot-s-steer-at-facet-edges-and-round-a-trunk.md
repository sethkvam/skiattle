# I28: The autopilot's steer at facet edges and round a trunk

State: open
Status: blocked
Lane: Rider
Needs: I18
Branch: -

## Task

Filed by I18 on 2026-12-15, from its ride review. Two parts of I18's steering in `autopilot.gd` move from tick to
tick where the rider does not:

- **The track follows each facet's normal.** I18 steers by the heading laid in the snow's plane (`drive()`), from
  `Rider.ground_normal`, the raw normal of the triangle under the rider. Crossing Terrain3D's 2 m triangles the steer
  flips: down The Canyon on skis, 77 reversals of more than 0.4 in one tick against 8 on `main`, and a mean |steer| of
  0.154 against 0.096; before Queens' lip at 1,399–1,400 m it goes from +0.41 to −0.10 in three ticks. On the snowskate
  the track gives way to the heading at the 19.3° its edges hold, a step of up to about 0.14 of steer (inferred).
- **The dodge changes sides on one trunk.** `_dodge()` keeps its side only while the cast stays blocked: every early
  return clears `_dodging`, so a trunk lost from the cast for a tick and met again is decided afresh. On five wooded city
  runs, on both profiles, the review counted 14 reversals on the same trunk within 2–15 ticks: Highland Park at 276 m,
  730 m and 2,240 m, High Point at 1,571, 2,499 and 3,452 m, and Capitol Hill at 2,000 m (twice in 12 ticks). None
  ended in a hit. Its key, `[hit.collider_id, hit.shape]`, doesn't name a trunk: `tree_collision.gd` makes one body per
  64 m cell under one node, with shape indices that restart in each cell, so two trunks in neighbouring cells can share
  it (seen 0 times in 1,410 dodging ticks in the city); `hit.rid` with the shape would. Its reach leaves out the turn's
  limit by edge hold (`rider.gd`'s steering), which binds only on the snowskate.

Steer by a track that holds still across a facet edge, for example from the snow's smoothed normal (Terrain3D's
`get_normal()`) or the normal over the plank's length; keep the dodge's side for one trunk until the rider is past it,
keyed by the body's `rid` and the shape.

## Touches

`game/scripts/autopilot.gd` (`drive()`'s track, `_dodge()`).

## Done when

- [ ] Down The Canyon on skis the steer reverses by more than 0.4 in one tick no more often than on `main` at 6028731
  (8 times), and no trunk sees the dodge change sides before the rider is past it, on the five wooded city runs.
- [ ] `make rides` passes with no more falls than `main` on either profile; `tools/ride_trace.sh compare` names each run
  that changed, and the ride review is answered.

## Comments
