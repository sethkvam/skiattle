# I9: Contract tests between the autopilot and the rider

State: closed
Lane: Tools
Needs: -
Branch: night/I9-contract-tests-autopilot-and-rider

## Task

The autopilot (`autopilot.gd`), the rivals' bot (`rivals.gd`'s `Bot.plan`) and the pipeline's line planning
(`pipeline/r40_runs.py`, `51_runs.py`) each carry a model of what the rider can do. Each model is typed
separately, not derived from the rider or its profile. When a model and the rider disagree, a fix in one place
moves failures elsewhere. The coupling investigation of 2026-11-11 (the owner's thread) traced four past cases to
such a gap:

- **T1:** carves stopped adding free speed, and the autopilot's short braking horizon had been tuned on that speed.
- **T3 and K4's reroute:** the pipeline's climb costs guessed what the board can climb. The board stalled on I-405,
  and raising its `grip_heel` added falls on other runs.
- **T2 and T5:** one 8° lip number with two meanings. The rider's `SNAP_OFF` leaves only a takeoff; the
  autopilot's `LIP_STEEPENS` predicts a launch on any snow. So the autopilot braked for a step the board rides down.
- **The braking plan:** it assumes a braking rider slows at g·((mu_brake + mu_glide)·cos − sin). But the rider's
  brake also lets go of the edges (`rider.gd`: `holding := not brake`, and no carve while braking), and T3 recorded the board unable to slow to the planned
  speed before a lip (unmeasured).

Write one headless test that rides each model's claim on made-up ground, per profile (ski, snowboard, snowskate,
and the splitboard where it differs), and reports each claim's margin:

1. **A lip:** the autopilot's predicted flight (`_lip` and its EFH) against the rider's real flight off the same
   lip, at three speeds.
2. **Braking:** down 30° and 40°, the rider braking from the autopilot's entry speed reaches `allowed()`'s speed
   within the distance the plan gives it.
3. **A turn:** at `a_lat` (6 m/s², `autopilot.gd`) the rider holds the planned line on snow, with no skid past
   the plan.
4. **Stuck:** the autopilot's hop (`_stuck`, 0.6 m/s for 1 s, then 0.5 s) clears the step it is meant to clear.
5. **Climbing:** the pipeline's climb rules, `SKATE_DEG` 10° and the `STEEP_CLIMB_*` costs in `r40_runs.py` and
   `51_runs.py`, against how far and how fast each profile actually climbs at those grades. Read the pipeline's
   numbers from its files, don't copy them.
6. **The rivals' plan:** `Bot.plan`'s speeds on the same ground give the same answers as `Autopilot.allowed()`.

The test moves no ride: it reads the scripts and rides its own ground. A claim that fails today is a finding to
record, not a threshold to loosen. Say in the task what fails, by how much, and on which profile; the fix is a
task of its own unless it is a one-line model correction with a trace diff showing no ride moved.

## Touches

New `game/tools/test_contracts.gd`; `tools/validate.sh` (a step in `quick` if it runs in under 15 s, else in
`make rides` and the nightly gate); the README ("Verification", one row). `autopilot.gd` and `rivals.gd` only if
a model needs exposing to be read, with `tools/ride_trace.sh diff` showing every traced ride unchanged.

## Done when

- [x] `test_contracts.gd` checks the six claims above on each profile and prints each one's margin, in under a minute.
- [x] It runs in the gate (`quick` or `make rides`, as its time allows), and fails on a claim that doesn't hold.
- [x] Each claim that fails on `main` today is written up in this task's comments with its numbers, and either fixed (with `tools/ride_trace.sh diff` and the ride review) or filed as a task.
- [x] `tools/validate.sh quick` and `make rides` pass.

## Comments

### 2026-11-11

Filed from the coupling investigation at the owner's request, second of four (G10, I9, I10, I11). In the Tools lane:
it adds a test and changes no rider file unless a model has to be exposed.

`game/tools/test_contracts.gd` checks 88 claims in 10.4 s: 84 ridden on skis, the snowboard and the snowskate, and
the four climb costs agreeing between the pipeline's two files. The splitboard
rides on the board's numbers (`test_rider_physics.gd` checks they don't part), so the test skips it and says so, and
would ride it if they parted. It runs in `quick` as the `contracts` step. No rider file changed: every model is read as
it stands (`_read_snow()`, `_flight_efh()`, `_lip`, `allowed()`, `Bot.read_steps()` and `plan()`, the pipeline's
numbers by a regex on its two files), so no ride moved.

48 hold: every braking case on every profile, the turns on skis and the board, the climb in the middle of the costed
grades, the free traverse on skis and the board, the slow lips (5.8 m/s off the kicker, 7.9 m/s off the drop), and
`Bot.plan` against `allowed()` on every course but those below. 40 fail on `main`. None is a one-line correction that
moves no ride, so each is filed and kept in the test's `KNOWN` with its task:

| Claim | Profiles | What the rider does against the model | Task |
|---|---|---|---|
| Lip, the rollover, 8/14/20 m/s | all | 5° to 30° on the terrain: the autopilot predicts 0.59, 1.85 and 3.59 m EFH and caps the speed at 15 m/s; the rider rides down it on the snow (the snap). Margins −0.09, −1.35, −3.09 m | I12 |
| Lip, the kicker, 14 m/s | all | 2 m at 25°, off at 12.8 m/s: predicted 4.74 m, rode 4.01 m in 2.28 s of air (no drag in the flight). −0.23 m | I12 |
| Lip, the kicker, 20 m/s | all | Off at 19.0 m/s: the flight passes `FLIGHT_M` and reads 0, which `_lip_speed()` takes for soft, so there is no cap; the rider lands at 9.29 m EFH, a crash. −8.79 m | I12 |
| Lip, the drop, 20 m/s | all | 2 m ledge onto 20°, off at 19.7 m/s: predicted 4.07 m, rode 3.27 m in 1.52 s (no drag). −0.30 m | I12 |
| Lip, the drop, 14 m/s | all | Off at 13.9 m/s the capsule reads the ledge's corner as a 54° floor and the speed turns down the face: 0.20 s of air and 4.58 m EFH against 2.89 predicted. −1.19 m | I13 |
| Rivals, 40° fall line | all | `Bot.plan` clamps every metre to `v_cap` and carries it back up a pitch the brake can't hold: 22.73 m/s at its top against `allowed()`'s 26.00. −3.26 m/s | I14 |
| Rivals, the rollover, 30° and 40° fall lines, 30° across 40° | snowskate | The same, where its brake holds neither 30° nor 40°: 0.91, 4.80, 10.70 and 4.80 m/s apart | I14 |
| Turn, R 60 m | snowskate | Planned at all its edge holds (3.43 m/s², at 14.4 m/s): 1.45 m outside the line, against the test's 1 m. −0.45 m (R 20 m: 0.28 m outside) | I17 |
| Stuck, 0.6 m step | skis, board | The hop lifts the soles 1.7 m over the step but straight up from a standstill, and lands back 0.32 m short of the edge: 4.2 s under 0.6 m/s against `STUCK_S`'s 3. −1.18 s | I15 |
| Stuck, 1.0 m step | all | The same, 1.3 m over the step. −1.18 s (snowskate −1.20 s). The snowskate stepped up the 0.6 m step unaided, at its slower push | I15 |
| Climb, skate 10° | all | From 0.5 m/s under `skate_max`, the push holds speed up 9.5° on skis, 9.4° on the board, 9.6° on the snowskate (drag, which `SKATE_DEG`'s reason leaves out). −0.49, −0.62, −0.39° | I16 |
| Climb, steep 37.5° | all | Straight up it steps at `CLIMB_V`, 0.40 m/s of height, as fast as at 25°: 500 m a metre stands for open snow at 198 m/s, past `v_cap`'s 26. −172 m/s | I16 |
| Climb, traverse 5° on 37.5° | snowskate | Its edges hold 19.3°: it slides 21.7 m off a climb the costs call free, and slows from 3.4 to 0.7 m/s. −18.73 m | I16 |

One more thing the test showed, which is not a claim failing. Braking across 40°, the snowskate stops dead 20.3 m short
of its limit, with the brake held: its edge still takes the slide out with all of its hold while braking, and `mu_skid`
adds to that. So a snowskate that slides out unbraked at 22° stands still braking sideways at 40°. That is slower than
the plan, so the claim holds.

The tolerances: a landing within 0.5 m of EFH of the prediction (`LIP_TOL`, the autopilot's own margin, `EFH_CRASH`
less `LIP_EFH`), either way, since over-predicting brakes for nothing (T2) and under-predicting crashes; a turn within
1 m outside the line with no slide (`TURN_OUT_M`, a choice); up a step within `test_runs.gd`'s `STUCK_S`; and a climb
cost per metre standing for open snow between `skate_max` and the autopilot's `v_cap`, the speeds its plan rides open
snow at. I14 bears on I10: one plan function for the autopilot and `Bot` can't stay a pure refactor until I14 decides
which of the two is right.

Closed by `88d9cb6` (taking it), `ca2460e` (the test, its `quick` step, and I12–I17 filed and labelled in
`tools/board.py`) and the commit with this note (the README's Verification row and this write-up). Checks on
2026-11-11: `make rides` passed in 504 s. `tools/validate.sh quick` read `validate: ok (quick) in 79 s`, with
`contracts` in 12 s at a load of 6.6. The rides: the city 21/21 on skis and on the board, Baker 45/45, Stevens 75/75
and Crystal 139/139 on both, `start_check` and `ride_order` passing; `validate: partial: 11 steps passed in 425 s`.
`tools/validate.sh --only contracts` after the summary line gained its verdict: `contracts: 88 claims, 48 hold, 40
known (KNOWN), 0 fail, in 14.3 s  -> PASS`. Two runs of the test gave the same output line for line. With `KNOWN`
empty it exited 1 on the 40 findings; with a holding claim put in `KNOWN` it exited 1 too. No ride review: the diff
touches no file in the ride reviewer's list and no baseline.
