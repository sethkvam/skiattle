# I3: The ride's states named, before P3 splits it

State: open
Status: blocked
Lane: Game mode
Needs: I2
Branch: I3-ride-states-before-p3

## Task

The state-machine audit of 2026-11-06 found that `ride.gd`'s modes are held in place by convention. The owner chose to
prepare P3 inside `ride.gd` now and leave the split in queue order ("Prep only"). This task names the states P3 will move,
so the split moves named code rather than flag checks.

1. **One way into each `State`.** `state` is written in 11 places across 10 functions, each repeating its own side effects:
   19 calls to `_pause_rider`, 7 `make_current` calls each paired by hand with `_terrain.set_camera`, the `Riding` layer and
   the free camera's processing. One `_enter(new_state)` applies them from a table, and one `_use_camera(cam)` pairs the
   camera with the terrain.
2. **An event stage's result as an enum.** `_waiting`, `_ready_next` and `_over` encode four steps in three bools; make them
   `enum Result {RIDING, WAITING, READY_NEXT, OVER}`, set in one place each.
3. **Who drives the rider in one function.** `rider.driver` is written in 12 places beside `_autopilot`, `_autopilot_on`,
   `_stopping` and `_shooter`. One `_set_driver(kind)` writes them together. The survival HUD reads `_autopilot_on` while
   the plain HUD reads `_autopilot`; make both read one. `_set_line()` builds `Autopilot.new(c)` without the event's
   `autopilot_limits`; build it as `_new_autopilot()` does.
4. **`race` renamed `biathlon`.** `race` is the Biathlon race while the format `"race"` is a rivals race; `_restart()`'s
   `elif race or survival` reads as "a race event" and means "a biathlon".
5. **P3's interface widened in its task file.** P3 names `start`, `follow(delta, at)` and `result` per format. Add what
   `ride.gd` still re-derives per format: `restart`, the R key, the HUD, the markers, the ghost key and the score mode.

Every change here must leave the rides the same: `_follow`'s order (`s = at.s`, then the others, the waiting, the clock,
the format) stays, and so does the order of the side effects inside each transition.

## Touches

`scripts/ride.gd`, `scripts/sound.gd` (it reads `race` and `_waiting`), the tests that read `race`, `_waiting`,
`_ready_next` or `_over` (`test_biathlon.gd`, `test_events.gd`, `test_banked_slalom.gd`, `test_ride_mode.gd`,
`test_free_ride.gd`, `test_sound.gd`), `tools/capture_ride.gd`, `tasks/P3-split-ride-gd-the-modes.md`. `ride.gd` means a
ride review (`AGENTS.md`).

## Done when

- [ ] `grep -n "state = State" scripts/ride.gd` finds only `_enter()`, and `make_current` appears only in `_use_camera()`
      (and `heli.gd`'s own camera).
- [ ] `_waiting`, `_ready_next` and `_over` are gone, and every reader uses `Result`.
- [ ] `rider.driver` is written only in `_set_driver()` in `ride.gd`.
- [ ] No `race` field remains in `ride.gd`; `grep -rn "\.race\b"` over `scripts` and `tools` finds only the new name.
- [ ] P3's task file lists the wider per-format interface, with a dated comment.
- [ ] `tools/ride_trace.sh diff` shows the traced rides byte for byte the same, and the steps `tools/gate_steps.py` names pass.
- [ ] The `ride-reviewer` read it and the PR answers each finding.

## Comments
