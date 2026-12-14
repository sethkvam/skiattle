# I3: The ride's states named, before P3 splits it

State: closed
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

- [x] `grep -n "state = State" scripts/ride.gd` finds only `_enter()`, and `make_current` appears only in `_use_camera()`
      (and `heli.gd`'s own camera).
- [x] `_waiting`, `_ready_next` and `_over` are gone, and every reader uses `Result`.
- [x] `rider.driver` is written only in `_set_driver()` in `ride.gd`.
- [x] No `race` field remains in `ride.gd`; `grep -rn "\.race\b"` over `scripts` and `tools` finds only the new name.
- [x] P3's task file lists the wider per-format interface, with a dated comment.
- [x] `tools/ride_trace.sh diff` shows the traced rides byte for byte the same, and the steps `tools/gate_steps.py` names pass.
- [x] The `ride-reviewer` read it and the PR answers each finding.

## Comments

### 2026-11-06: closed

Closed by the PR from `I3-ride-states-before-p3` (commit b994e8a and this note). `grep -n "state = "` finds only
`_enter()`'s `state = new_state`; `make_current` is only in `_use_camera()` and `heli.gd:404`; `rider.driver =` only in
`_set_driver()`, beside the rivals' own `o.rider.driver`; no reader of `_waiting`, `_ready_next`, `_over` or `.race` is
left in `scripts` or `tools`. Two changes are the ones item 3 asks for: every HUD reads `_autopilot` (only the survival's
read `_autopilot_on`, and the two differ only in a count with P on, which the game never reaches before GO), and
`_set_line()` makes its pilot as a stage's start does, which moves a ride only under `autopilot_limits`, and no test rides
a biathlon or a survival with them. `tools/ride_trace.sh` recorded before the first script edit and on b994e8a:
`diff` finds all 12 traces (four areas, three riders, 822 runs) byte for byte the same. The 14 Game-mode steps ran
before the first edit and on b994e8a, and their logs differ only in wall-clock figures, the judges' scores of
`test_resort_events.gd`'s freeride (its panel takes `randi()`: 43.50/44.00 before, 42.25/44.25 and 45.00/45.75 on
b994e8a) and the sound test's live mixer peaks (Effects with the wind muted −14.9 dB before, −9.6 and −6.3 dB on
b994e8a). The 46 steps `tools/gate_steps.py` names passed on b994e8a with this file closed in 2077 s
(`validate: partial`): city 15/15 on both riders, Baker 45/45, Stevens 75/75, Crystal 139/139 on both. The ride review
found nothing that moves a ride; its four findings are answered in the PR. The Touches line named `sound.gd` as a reader
of `_waiting`; it reads only `state` and the biathlon.
