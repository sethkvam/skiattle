# T8: The ground and a feature touched together

State: open
Status: needs-triage
Lane: Rider
Needs: T6
Branch: -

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

- The Legendary Banked Slalom at Baker on skis rides 64.62 s alone and 64.83 s last in Baker's order, parting at tick 3180, a
  tick after Terrain3D and Baker's features both lie within the safe margin (ticks 3169 and 3172). On `main` before T6 it rode
  64.62 s both ways and parted only between two of the trace's rows. T6 took the trees' cells out of the static layer, which
  changed that layer's tree, and the tie now falls the other way in one of the two orders.
- On the snowskate the same run went from 144.05 s with 8 falls to 184.10 s with 5, on a tick it met the ground and a feature.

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

- [ ] The Legendary Banked Slalom at Baker keeps its tick hash alone and in Baker's order on skis, on the board and on the snowskate,
  or the README says why it can't and what it would cost.
- [ ] Each map ridden in the reverse of its order keeps every ride's tick hash on all three profiles, or the README names the rides
  that part and why.
- [ ] `tools/ride_order.sh` still passes, and `tools/ride_trace.sh diff` shows every other ride unchanged or explained.
- [ ] `tools/validate.sh` passes.
- [ ] The `ride-reviewer` read it, if a ride moved, and the PR answers each finding.

## Comments

### 2026-11-08

Filed from T6, whose records and probes are on its PR.
