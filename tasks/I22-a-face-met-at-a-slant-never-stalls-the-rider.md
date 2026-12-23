# I22: A face met at a slant never stalls the rider

State: closed
Lane: Rider
Needs: I15
Branch: night/I22-a-face-met-at-a-slant-never-stalls-the-rider

## Task

Filed by I15 on 2026-12-07, from its ride review's one-off rides on `test_contracts.gd`'s made-up ground. The
autopilot counts the rider stuck (`_stuck`) while it moves under 0.6 m/s, and hops after a second, or from I15 on, at a
step it can hop up, backs off and rides at it after a quarter of a second (`HOP_STALL_S`). Pushing into a 1.0 m step
whose face is turned 6° or 15° off square to the line, on skis, the rider never stalls: it jitters along the face
within 3 cm of it at 0.8–1.0 m/s for the whole 30 s, so `_stuck` never reaches 0.25 s and it never hops. `test_runs.gd`
counts a stuck spell by the distance moved, and its spell stays under 0.1 s too, so a run held there would read as
moving until its time ran out. At 3° and 10° the rider gets up after 12.0 and 19.2 s, but with 3.05 s and 6.9 s under
0.6 m/s, past `STUCK_S`'s 3 s: it stalls late. On `main` before I15 the rider jitters the same way at 6° and 15°, and at
3° and 10° its hop where it stands never gets it up. The contract test's step claims meet only square faces, so it
doesn't see this.

Count the rider stuck at a face it is pressed against, as well as by its speed: for example by what it makes good
along the line, or by its push into the face, so that it stalls at a slanted face as at a square one. The face's
normal that `_find_step()` reads already gives the way back from it.

## Touches

`game/scripts/autopilot.gd` (`_stuck`, `_find_step()`), `game/tools/test_contracts.gd` (step claims at slanted faces).

## Done when

- [x] `test_contracts.gd` rides a 1.0 m step with its face 6°, 15° and 30° off square, and those claims hold on every
  profile.
- [x] `make rides` passes, with `tools/ride_trace.sh compare` naming each run that changed and the ride review answered.

## Comments

### 2026-12-07

Filed by I15. Its ride review's script for these rides, `review_step.gd` with `yaw=`, was scratch and isn't kept.

### 2026-12-23

Done. While the rider pushes into a face steeper than 60° and is no more than 0.15 m from where it met it, `_stuck` counts
at any speed (`_held_at_face()`); 0.15 m is what 0.6 m/s covers in `HOP_STALL_S`. The hop where it stands starts the count
again as it lets go.

On today's main the angles that never stall had moved from the 6° and 15° above: in one-off rides at a 1.0 m step for 20 s,
at 30 angles from 0 to 60°, 26 of 90 rides on the three planks never got up, all at 1–13°. Now all 90 do, with at most
1.5 s under 0.6 m/s and no fall. `test_contracts.gd` rides 3°, 6°, 10°, 15° and 30° on every profile and slides the rider
along a wall, which mustn't count as stuck: 136 claims, 136 hold. On main's autopilot skis fail at 3°, 6°, 10° and 15°.

The rides: `tools/ride_trace.sh compare` names one run of the 560 on skis and the board, Capitol Hill's fall line on the
board: 278.88 s (280.55), 5 falls as before, its longest stuck spell 0.85 s (1.52). On the snowskate, which the gate
doesn't ride, 7 of 280 moved: the Legendary Banked Slalom, High Point's, Capitol Hill's and Queen Anne's fall lines, Gold
Hills, Big Shot and Cabin Run, with the same passes and 67 falls (64).

The ride review (`ride-reviewer`) read the first version and found two defects, both one bug: the point the rider met the
face at was taken again in the frame it was dropped, so a slide along a wall at 9 m/s counted as stuck and jumped, and
Capitol Hill's fall line on the board failed with an 8.3 m/s hit. `0e57dd7` fixes it, and the wall claim fails on the
version before it. Its third finding, README figures not yet committed, went in with the same commit. The fix itself had
no second review: the traces above were recorded on it.

Closed by `21a538c` (the count at a face, the slanted claims), `0e57dd7` (the slide along a face), `3c0b459` (the README)
and the commit with this note. Checks, all passing: `make rides` (quick in 140 s; 11 ride steps in 724 s, the city 21/21, the start and order checks, 45/45, 75/75 and 139/139 on skis and the board), `rivals` (352 s), `free_ride`,
`events`, `resort_events`, `banked_slalom`, `heli`, `puget_sound`, `net`, `biathlon`, `survival`, `ride_mode`, `secrets`
and `secrets_restart`, and `tools/ride_trace.sh` before and after on all three planks.
