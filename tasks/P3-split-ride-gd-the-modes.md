# P3: Split ride.gd: the modes out of the ride

State: open
Status: ready-for-agent
Lane: Game mode
Needs: I6, I7
Branch: P3-split-ride-gd

## Task

`scripts/ride.gd` is 1,963 lines and holds the run picker, the HUD, the markers, the timed run, the
cross bracket's riders, the judged runs, the banked slalom, the biathlon's ride side (the mat, the
bout, the scope, the penalty laps) and the survival's (the shuttle, the level-up, its HUD). Every Game
mode task edits it (B1, L1, K3 and Z1 did; X1, S4, R2, M1, C1 and R3 will), every edit needs a ride
review ("`ride.gd` means a ride review", `tasks/Z1-zombie-survival-ride-and-shoot.md`;
`docs/OVERNIGHT.md`, Review), and Z1's merge with `main` conflicted in it (the same file, 2026-11-02:
"format comments and `_gates`' signature"). A HUD or menu change that can't move a ride still goes
through the review, and two tasks in the lane can't run on one night because both would edit one file.

Split it along the seams the code already has, with no change in behaviour:

- `scripts/hud.gd`: `_build_hud`, `_build_trick_hud`, `_build_event_hud`, `_build_survival_hud` and
  the `_update_*` and `_on_*` functions that write labels, reading a state the ride exposes.
- `scripts/run_picker.gd`: `_show_menu`'s panel, `_fill_runs`, `_fill_events`, the rider picker and the
  settings entry.
- `scripts/markers.gd`: `_build_markers`, `_gates`, `_slalom_gates`, `_banner`.
- `scripts/biathlon_ride.gd` and `scripts/survival_ride.gd`: each format's `_follow_*`, its start and
  its result, behind one interface the ride calls, so the next format (M1's heat, R2's free ride) is a
  file of its own and the review reads only the ride. What the ride asks a format, and where `ride.gd`
  works it out per format today:
  - `start(e)`: `start_event()`'s `match e.format` and `_start_stage()`'s `match stage`.
  - `follow(delta, at)`: `_follow()`'s freeride, survival and biathlon branches, and `_follow_free_ride()`;
    it returns whether `_follow()` is done with the frame, as `_follow_biathlon()` does.
  - `result()`: `_stage_result()`'s `match stage`. It returns whether the event is over, which
    `_stage_result()` turns into `Result.OVER` or `Result.READY_NEXT`.
  - `restart()`: `_restart()`. A biathlon and a survival start again from the top, another event rides
    its stage again, and a free-ride starts where it began.
  - `reset()`, the R key: `_unhandled_input()`. A free-ride's put-back, a freeride's gate, a survival's
    last place on the ground, and otherwise the checkpoint (`_respawn()`).
  - `hud()`: `_update_hud()`'s branches (the free-ride, the survival, a freeride's way down, the mat's
    shots, a slalom's gates), `_update_positions()` and the ghost's gap (neither in a biathlon), and
    `_stage_name()`.
  - `markers()`: `_build_markers()`'s branches (every survival course, the biathlon's range and both
    lines, a freeride's gate and arch, a slalom's gates).
  - `ghost_key()`: `_ghost_key()`. None in a survival; the event's own for a freeride, a biathlon and a
    stretch of a course.
  - `score_mode()`: `_score_mode()` (a cross races), and `_physics_process()`'s `scoring.watch.at_s`,
    which a freeride skips.
- `ride.gd` keeps the state machine (each `State` entered through `_enter()` and its `ENTER` table), the
  course, the rider, the checkpoints and the drivers (`_set_driver()`).

Do it after S4, X1 and R2 have merged, on a quiet night, with `main` merged in first: a refactor under
three open branches is a conflict for all of them.

## Touches

`scripts/ride.gd` and the new files above; every `tools/test_*.gd` that reaches into
`ride._menu_list`, `ride._top` and the like (`test_ride_mode.gd`, `test_events.gd`,
`test_biathlon.gd`, `test_survival.gd`, `test_banked_slalom.gd`, `test_bus.gd`) gets the new path;
`docs/OVERNIGHT.md`'s review list. `ride.gd` means a ride review (`AGENTS.md`).

## Done when

- [ ] Every ride trace and the events', the biathlon's and the survival's test outputs are identical to `main`'s before the split, field for field, on all three profiles.
- [ ] `ride.gd` is under 800 lines, and no new file reaches into another's private (`_`) members.
- [ ] `tools/validate.sh` passes, and `docs/OVERNIGHT.md`'s review list says which of the new files need a ride review (the ride, not the HUD or the picker).

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`).
- 2026-11-06: I3 (branch `I3-ride-states-before-p3`) named the states this split moves: `_enter()` with its
  `ENTER` table, `_use_camera()`, `Result` for a stage's result and `_set_driver()` for who drives, and the
  Biathlon.Race is `biathlon`, no longer `race`. It widened the per-format interface above from `start`,
  `follow` and `result` to the six more things `ride.gd` still works out per format.

### 2026-11-08: after the audit's last wave

The owner placed P3 after the state-machine audit's last wave (I6, I7 and R6, all in `ride.gd`) rather than after U4, U5
and W2: "After this wave merges". Its Needs line says so. The split then moves code those tasks have already named.

### 2026-11-10: taken after the wave

I6 (#107), I7 (#109) and R6 (#106) have merged. R6 stays open only for its display check (`ready-for-human`), so it leaves the Needs line: its code is on `main`, which is what P3 waited for.
