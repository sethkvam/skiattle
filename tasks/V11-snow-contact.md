# V11: Give the active rider tracks and powder across Seattle

State: open
Status: blocked
Lane: Look
Needs: V10
Branch: -

## Task

Extract the V3 track ring and plume emitters into a visual follower of the active rider.
Use existing contact, speed, slip and brake state. Exclude ghosts and rivals in this pass.
Never feed rendering back into physics.

**A true ring.** V3 stops laying tracks at 12,000 segments (`break`). Overwrite the oldest segment instead, so a long free
ride always has fresh tracks behind it and the history stays bounded.

**The rider's own ground.** V3 samples `Terrain3D.get_height()`, which misses everything built on top of the terrain. Place
each cut from `rider.global_position` and lay it along `rider.ground_normal`. It then follows bridges, piers, roofs, plazas and
`features.gd`'s kickers and berms, and a side slope doesn't tip the groove out of the snow.

**Every plank.** All six profiles in `game/riders/`:

| Profile | Cut |
|---|---|
| `ski`, `ski_skins`, `splitboard_skins` | twin |
| `snowboard`, `splitboard`, `snowskate` | one, scaled to the plank's width |

`ski_skins` and `splitboard_skins` share the kind `skins`. Lay no track and no powder on foot, in a grind, on a wallride, on
water, in the air or in a crash.

**Clean breaks.** Clear the previous contact, and clear and restart the plumes, on respawn, teleport, heli drop, bus arrival,
profile switch, replay seek and map exit. No segment joins the two sides of a jump and no old spray appears at the new place.

## Touches

New game/scripts/ snow follower, groove shader, game/v3/winter.gd, visual setup, a focused test and tools/validate.sh.

## Done when

- [ ] Run a synthetic contact sequence through turns, braking, airtime, water, a grind, a wallride, a crash, walking, respawn, heli, bus and a profile switch, for all six profiles. Prove no bridging segments, stale spray or growth after two buffer wraps. The test is a step of `tools/validate.sh`.
- [ ] Check the cut on a side slope, a bridge, a pier, a roof and a kicker: it lies on the surface the rider stands on.
- [ ] Compare skis and board on Interlaken and a second Seattle descent. Check close chase and distant views, including a pause and restart. Record peak instances and timing.
- [ ] Verify ride_mode, and add a step to `tools/validate.sh` that rides the same seeded run through the `Ride` node with the effects on and off and fails unless the traces are byte-identical, as `sound`, `sound_off` and `sound_same` do. `test_runs.gd` takes the `Ride` node out, so the ride runs can't see this.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-12 — Contract locked

The ring, `ground_normal` placement, the six profiles and the determinism step are approved.
