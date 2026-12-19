# T9: A face of 56 to 60 degrees pins the rider

State: open
Status: needs-triage
Lane: Rider
Needs: T8
Branch: -

## Task

Filed by T8 (2026-12-19). The rider has two limits for a wall. Godot's slide takes a face past `floor_max_angle` (55°) for one
and stops the body there. `rider.gd` calls a contact a wall only where its normal's `y` is under `WALL_NORMAL_Y` (0.5, 60°), and only
then takes the speed or crashes the rider. At a face between the two, the body stops and the rider keeps its speed, and nothing
ends it. T8 closed the gap for what the rider can step up (`STEP_UP`, 0.5 m) on a model or a feature. A taller face still pins it, and
so does one of any height on the terrain, as before: stepping up those lifts the rider up a hillside (`test_rider_physics.gd`,
`_rough_hillside()`). T8's third ride review rode a 0.45 m ledge at 57° and 59° on the terrain's shape: pinned at all three speeds.

T8 rode a plain ledge on level ground head on, on skis, nobody driving, for 2.5 s at each of three speeds. A 2.0 m face:

| Face | 4 m/s | 10 m/s | 18 m/s |
|---|---|---|---|
| 54° and 55.5° | slides back down | rides up it | rides up it |
| 57°, 59°, 59.9° | pinned, still at 3.0 m/s | pinned, still at 8.3 m/s | pinned, still at 14.6 m/s |
| 61° and up | stops | crashes | crashes |

The body stands within 0.2 m of the foot of the face for the rest of the 2.5 s. With a rival the event pays for it: `race_ride.gd`
counts a rival as still by its velocity, so it never takes a pinned one off, and T8's Kai held the cross for its whole 770 s limit.

Decide what such a face is, and have both limits say it. The smallest change is one limit: a wall is what the slide takes for a wall. That
makes a hit on a 56–60° face cost its speed or crash, as at 61°, so it can add falls where the maps have such faces (the 3× ground under
a stairway reaches 63°; a path's bank is 45–60°). `autopilot.gd` and `test_features.gd` read `WALL_NORMAL_Y` too, and `walker.gd`'s own
step-up has the same gap (0.5 against a 55° floor; found by T8's second ride review, not ridden). Also count a
rival as still by how far it moved, as `test_runs.gd` does.

## Touches

`game/scripts/rider.gd` (`WALL_NORMAL_Y` and where it's read), `game/scripts/walker.gd` (its step-up), `game/scripts/autopilot.gd` (`_find_step()`), `game/scripts/race_ride.gd` (the
still rival), `game/tools/test_rider_physics.gd` (`_leaning_ledge()`, with a tall face), the README. The rider means a ride review (`AGENTS.md`).

## Done when

- [ ] `test_rider_physics.gd` rides a 2 m face at 57° and 59°, on a model and on the terrain's shape, at 4, 10 and 18 m/s on all three
  profiles, and the rider never stands at it with its speed kept. The check fails on `main`.
- [ ] A rival that doesn't move is taken off whatever its velocity reads, shown by a test.
- [ ] `tools/ride_trace.sh compare`, on all three profiles, names every ride that moved, and no pass is lost.
- [ ] `tools/validate.sh` passes, with `make rides`.
- [ ] The `ride-reviewer` read it and the PR answers each finding.

## Comments

### 2026-12-19

Filed from T8, whose ride review found the pin on Admiral's third berm. Its second review found that a step-up from 55° also climbs a
tall face whose facets vary, 0.3–0.4 m at a time: lifted 0.5 m, the body clears any face up to 59°, and only the landing's slope stops it.
