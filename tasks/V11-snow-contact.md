# V11: Give the active rider tracks and powder across Seattle

State: open
Status: ready-for-human
Lane: Look
Needs: V10
Branch: feat/v11-snow-contact-tracks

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

- [x] Run a synthetic contact sequence through turns, braking, airtime, water, a grind, a wallride, a crash, walking, respawn, heli, bus and a profile switch, for all six profiles. Prove no bridging segments, stale spray or growth after two buffer wraps. The test is a step of `tools/validate.sh`.
- [x] Check the cut on a side slope, a bridge, a pier, a roof and a kicker: it lies on the surface the rider stands on.
- [ ] Compare skis and board on Interlaken and a second Seattle descent. Check close chase and distant views, including a pause and restart. Record peak instances and timing.
- [x] Verify ride_mode, and add a step to `tools/validate.sh` that rides the same seeded run through the `Ride` node with the effects on and off and fails unless the traces are byte-identical, as `sound`, `sound_off` and `sound_same` do. `test_runs.gd` takes the `Ride` node out, so the ride runs can't see this.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-12 — Contract locked

The ring, `ground_normal` placement, the six profiles and the determinism step are approved.

### 2026-12-12 — Built, third box open

`ride_setup.gd` adds `scripts/snow_contact.gd` to the `Ride` node on the Seattle map. It reads the rider after each tick and
writes nothing to it. README, "Tracks and powder (V11)", has the widths, the rules, the numbers and the known limits.
`rider.gd`, `autopilot.gd`, `rider_profile.gd`, `riders/*.tres` and `settings.gd` are unchanged.

**What a reset keeps.** A respawn ends the track and drops the powder, and the tracks already cut stay on the hill. The count at
the start of a run, a stage or a free-ride clears them all, so a restart is on fresh snow. A preset change away from High
and Ultra frees everything, and coming back starts empty.

**`place()` takes skins off**, so a respawn on `splitboard_skins` goes on with the board's single track.

**For V6, V8 and V16.** The tracks follow `Settings.changed` and `Settings.wants_snow_surface()`, with nothing added to
`settings.gd`. Their colours are V3's and don't follow a light yet. `SnowContact.attach()` refuses a map whose `map_key` isn't
`seattle`: V16 lifts that. `groove.gdshader` moved from `game/v3/` to `game/shaders/`, and `v3/winter.gd` draws its own
tracks from the shared mesh and powder while the game's stand down.

Checks, on an M3 Pro:

- `tools/validate.sh quick`: `validate: ok (quick) in 133 s`, `ride_mode` in it.
- `--only settings,snow,snow_contact,snow_contact_off,snow_contact_same`: `validate: partial: 5 steps passed in 63 s`. The two
  seeded rides through the `Ride` node, ski and board, are the same over 3,962 ticks.
- `--only ride_mode,spot_book,secrets,free_ride,walker,bus,snow_contact,heli`: `validate: partial: 8 steps passed in 499 s`.
- `tools/ride_trace.sh` on the city, ski and snowboard, on `f5435c8` and after: both the same byte for byte, 21 of 21 runs each.
- `test_snow_contact.gd` fails when the ring stops at its last slot, when a respawn or a profile switch isn't noticed, and
  a follower that nudges the rider's velocity changes the trace.
- One display run on High at 1280 × 720, James Street on skis and the board: no script or shader error, the tracks
  and plumes drawn. That is a smoke check, not the third box.

**Open.** The third box. On a display, compare skis and the board on Interlaken and a second descent, close and from far, with a
pause and a restart, and take `tools/v3_compare.py --production` before and after. Look at the burst on a landing, whose sizes are choices,
and at the faint line between two of a board's wide grooves in the sun. Headless can't read a particle or a MultiMesh, so the
test sees the emitters restarted and off after a move, not an empty sky. `ride_setup.gd` is on the ride reviewer's list
(`.claude/agents/ride-reviewer.md`), and that review has not run: this task's brief allowed no subagents.
