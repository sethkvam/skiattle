# I22: A face met at a slant never stalls the rider

State: open
Status: blocked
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

- [ ] `test_contracts.gd` rides a 1.0 m step with its face 6°, 15° and 30° off square, and those claims hold on every
  profile.
- [ ] `make rides` passes, with `tools/ride_trace.sh compare` naming each run that changed and the ride review answered.

## Comments

### 2026-12-07

Filed by I15. Its ride review's script for these rides, `review_step.gd` with `yaw=`, was scratch and isn't kept.
