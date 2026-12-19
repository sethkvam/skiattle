# T8: The ground and a feature touched together

State: closed
Lane: Rider
Needs: T6
Branch: night/T8-the-ground-and-a-feature-touched-together

## Task

T6 found why a ride can still end differently by what rode before it, and fixed it for the trees. Before a motion,
`move_and_slide()` pushes the body out of everything it overlaps, and Godot's Jolt module reads each contact's depth after the
pushes from the ones before it (`_body_motion_recover` in `modules/jolt_physics/spaces/jolt_physics_direct_space_state_3d.cpp`,
Godot 4.7.2). So the order a query meets two bodies in moves where the rider ends up. Jolt meets them broadphase layer by layer,
static before kinematic, and within a layer in the order of a tree that follows each body's history. T6 made the trees' cells
kinematic, so a trunk always comes after the ground.

Two static bodies still meet in their history's order, and the ground's history is what rode before: Terrain3D moves its
collision shapes round the camera, and each move changes where its body sits in the static layer's tree. The pair that shows is
the ground and a built feature (`features.gd`), which share many ticks on the event courses and the banked slalom. T6's records
(README, "What rode before a ride"):

- The Legendary Banked Slalom at Baker on skis rides 64.62 s alone and first in Baker's reverse, and 64.83 s last in Baker's
  order. The two part in the second to tick 3180, which holds its only ticks with Terrain3D and Baker's features both within the
  safe margin (3169 and 3172). Before T6 it rode 64.62 s all three ways, the same on every tick, so T6 made this part: with the
  trees' cells out of the static layer, the ground's own moves decide where it sits beside the features in that layer's tree
  (inferred). It is the one ride of 822 that parts in reverse after T6.
- On the snowskate the same run went from 144.05 s with 8 falls to 184.10 s with 5 in Baker's order, on a tick it met the ground
  and a feature; it rides that way alone and in reverse too.

What T6 ruled out:

- **Putting Terrain3D's body in Jolt's "big" static layer**, which a static body joins when its bounds reach 1,000 m
  (`JoltShapedObject3D::_is_big()`), by giving it a far-off shape. Terrain3D 1.0.2's `update()` takes every shape on its body for
  one of its heightmaps, disables those out of range and refills them (`src/terrain_3d_collision.cpp`), so it would take the
  extra shape over.

What might work, unmeasured:

- **Features as `AnimatableBody3D`**: a `StaticBody3D` subclass, so `collider_name()`, `web.gd` and every `is StaticBody3D` check
  hold, but kinematic, so Jolt puts it in the trees' layer, after the ground. A feature and a trunk would then share a layer.
- The same for the street spots (`spots.gd`) and for the glb models' colliders, if a ride shows a tie with one of them.

## Touches

`game/scripts/features.gd`, perhaps `game/scripts/spots.gd`, `game/tools/test_tree_collision.gd` or a test of its own, the README's
"What rode before a ride". A change that can move a ride needs a ride review (`AGENTS.md`).

## Done when

- [x] The Legendary Banked Slalom at Baker keeps its tick hash alone and in Baker's order on skis, on the board and on the snowskate,
  or the README says why it can't and what it would cost.
- [x] Each map ridden in the reverse of its order keeps every ride's tick hash on all three profiles, or the README names the rides
  that part and why.
- [x] `tools/ride_order.sh` still passes, and `tools/ride_trace.sh diff` shows every other ride unchanged or explained.
- [x] `tools/validate.sh` passes.
- [x] The `ride-reviewer` read it, if a ride moved, and the PR answers each finding.

## Comments

### 2026-11-08

Filed from T6, whose records and probes are on its PR.

### 2026-11-23

Triaged by the owner: ready for an agent, at a low priority (after the Rider lane's I tasks) and time-boxed to one
session. Try features as `AnimatableBody3D` first. If that doesn't keep the Legendary Banked Slalom's tick hash in
Baker's order, write the cost and the reason into the README's Known limits and close this with the boxes that ran.
The snowskate's 144.05 s to 184.10 s on the same run is out of scope: it rides that way alone, in order and in reverse,
so it is a changed result, not a ride that depends on what rode before it.

### 2026-12-19

Done in 1b837bd (each feature an `AnimatableBody3D`, with a tie check in `test_features.gd`), 7f61221 and 238e990 (the rider's step-up,
below), and 1031ec6 (the last review's fixes).

- The banked slalom keeps its tick hash alone, in Baker's order and in its reverse: 64.52 s on skis, 65.47 s on the board, 138.23 s
  with 5 falls on the snowskate.
- Each map in reverse: 840 of 840 rides keep their hash on the three profiles, 838 on `main`.
- `tools/ride_trace.sh diff` against `main` at 0620d1f: 7 of 840 rides moved, named in the README's "What rode before a ride". No pass or
  fail changed, and no ride's count of falls. The final step-up was recorded on Crystal (skis and board in both orders, the snowskate in
  order: 695 of 695 as before it). For the other maps that is inferred from a wider rule recorded on all 840, in both orders.
- The gate, as `AGENTS.md` has it for a change that moves a ride: `make rides` (`RIDE_JOBS=3`), `validate: ok (quick) in 129 s` and
  `validate: partial: 11 steps passed in 732 s`, with 45/45, 75/75 and 139/139 on skis and the board and every order the same in
  `ride_order`; then the 15 steps that ride features, rivals or the step-up, `validate: partial: 15 steps passed in 1400 s`.
- Three ride reviews. The first found rival Kai pinned on the Admiral Way cross's third berm, at a face of 59°, so the step-up now takes a
  model's or a feature's face from 55.6°. The second found that the first fix also climbed the terrain's hillsides; 238e990 leaves the
  terrain out. The third found nothing above Low. The PR answers each finding.

Left for others: T9, the 56–60° faces the rider still can't step up. The main checkout needs `make scenes` after the merge.
