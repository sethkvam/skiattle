# I9: Contract tests between the autopilot and the rider

State: open
Status: ready-for-agent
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

- [ ] `test_contracts.gd` checks the six claims above on each profile and prints each one's margin, in under a minute.
- [ ] It runs in the gate (`quick` or `make rides`, as its time allows), and fails on a claim that doesn't hold.
- [ ] Each claim that fails on `main` today is written up in this task's comments with its numbers, and either fixed (with `tools/ride_trace.sh diff` and the ride review) or filed as a task.
- [ ] `tools/validate.sh quick` and `make rides` pass.

## Comments

### 2026-11-11

Filed from the coupling investigation at the owner's request, second of four (G10, I9, I10, I11). In the Tools lane:
it adds a test and changes no rider file unless a model has to be exposed.
