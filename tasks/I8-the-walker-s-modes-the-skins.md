# I8: The walker's modes and locks, the skins' change-over and the spot book's walls

State: closed
Lane: Rider
Needs: -
Branch: I8-walker-skins-and-wall-spots

## Task

The state-machine audit of 2026-11-06 (machines 14, 15 and 20) found three Rider-lane machines whose entries and exits
are written at each call site, with small faults where they drift apart. The owner asked on 2026-11-08 for every
remaining audit item to be built.

1. **The walker's modes.** `enum Mode {WALK, STAIRS, CLIMB, MANTLE}` is written in five places (`walker.gd`), each doing
   its own exit work. One `_enter(mode)` does each mode's entry and exit. What it fixes:
   - `_let_go()` skips `_find_floor()`, so the first walking frame after letting go of a wall reads a stale floor.
   - A stairway's side swap sets `velocity` from the 0.9 m sideways jump, about 54 m/s for a frame, which the chase
     camera, the HUD's km/h, the free-ride's km ridden and the figure's stride read.
   - `_stair_wait_s` is documented in seconds but counts only every sixth frame of walking, and survives `place()`.
   - A refused click-in has already taken the walker off its stairway.
2. **The walker's locks.** Stepping out, clicking in, ready to ride and down are a timer, a bool and a polled latch.
   Make them one `lock` enum with one timer. What it fixes:
   - Space held through the 2 s in the bindings, or the 2 s down, counts as a fresh press on the first free frame and
     starts a climb or a mantle (`_was_act` is stored after the lock zeroes `act`).
   - `status()` has no line for being down, so the HUD says "F clicks in", which then refuses.
   - `ready_to_ride` is a latch `ride.gd` polls, safe only because of the order in the tree. Emit a `clicked_in`
     signal instead (the one `ride.gd` change).
   - `click_in()` doesn't check `sunk`, though `rider.can_step_out()` does.
3. **The skins' change-over.** Riding, to skins, on skins, to riding and the tuck wait are a countdown and which
   profile Resource is assigned (`rider.gd`). Any assignment to `profile` (six places) cancels a change-over silently and
   leaves its fields. An enum with begin and finish functions, and a `profile` setter that ends a change-over on purpose.
4. **The spot book's wall latch.** `spot_book.gd` re-derives which spot a wall ride is on with its own ray and a latch
   (`_wall_spot`), because the rider's wall-ride record has no spot id, unlike a grind's. A ride that turns a corner onto
   another spot's wall credits only the first, and a kick into a second wall within one tick can credit the wrong one.
   Put the id of every spot a wall ride touches in `rider.gd`'s `_ride` record, as grinds carry `spot_id`, and delete
   the latch.

## Touches

`scripts/walker.gd`, `scripts/rider.gd`, `scripts/spot_book.gd`, `scripts/ride.gd` (the `clicked_in` signal only);
`tools/test_walker.gd`, `tools/test_rider_physics.gd`, `tools/test_spot_book.gd`; the README's Off the skis, Skins and the
splitboard, and The spot book sections. Rider lane: a ride review and traces before and after (`AGENTS.md`).

## Done when

- [x] Headless, `mode =` is written only in `walker.gd`'s `_enter()`; letting go of a wall reads the floor on its first
      walking frame; a stairway's side swap reads no velocity over the walk's own; `_stair_wait_s` counts seconds and
      `place()` clears it. Each fails on `main`.
- [x] Headless, Space held through the bindings and through a fall's 2 s starts nothing; `status()` names being down;
      `ride.gd` clicks in on the walker's signal. The first two fail on `main`.
- [x] Headless, an assignment to `profile` during a change-over ends it with its fields cleared, and the HUD says so.
- [x] Headless, a wall ride that turns a corner onto a second spot's wall finds both, and `_wall_spot` is gone.
- [x] `tools/ride_trace.sh` recorded before and after: the PR lists every run whose trace moved and why (none expected),
      against the baselines, which no change lowers; the steps `tools/gate_steps.py` names pass.
- [x] The `ride-reviewer` read it and the PR answers each finding.

## Comments

2026-11-09, closed by the PR that takes it (branch `I8-walker-skins-and-wall-spots`). Items 1 and 2 in dba249e, item 3 in
f38c166, item 4 in 55d4bf0 and 939fdcd, each with its checks; the README and this note in the commit after. Main wrote the
walker's mode in eight places, not the five item 1 counts (`place`, `_start_mantle`, `_mantle`, `_start_climb`, `_climb`,
`_let_go`, `_catch_stairs`, `_leave_stairs`). Each new check fails on 6cd34a6's scripts, shown by running this branch's three
test files over them in a clone of `game/`: the walker's 8 mode writes, Space held through the bindings and the fall refused
"Nothing here to climb", the HUD down read "On foot   F clicks in", sunk F returned "", the stair wait read 3.00 s after 3.1 s
and after `place()`, no `clicked_in`, the side swap read 54.01 m/s, F on 60° steps left them, the let-go 5.5 m up read a floor,
a profile set mid change-over left `_change_to` and `_ride_profile` (in a free-ride and on the rider alone, both ways), and the
spot book found only the first of two cornered walls and still had `_wall_spot`. The HUD for item 3 needed no `ride.gd`
change: its trick line goes by `mode()`, which reads `tour`.

Full-precision traces of the city and the three ski areas on all three planks at 6cd34a6 and at 55d4bf0 (939fdcd changes only
`spot_book.gd`'s read of a record): `tools/ride_trace.sh diff` found all 12 the same byte for byte, 822 runs and 42,926 s
ridden, so no run moved: 15/15 in the city, 45/45, 75/75 and 139/139 on skis and the board. The seeded random walks print the
same figures; the walk off the Fauntleroy dock is put back 2.1 s after going under against 2.0 (its water look runs every sixth
engine frame, and the new section moves the frame count).

The gate, the 46 steps `tools/gate_steps.py` named at 939fdcd: 43 passed in one run at loads of 15 to 70 (stopped by the
agent harness's 2-hour limit inside `runs_stevens_snowboard`); survival failed there on its tick budget (2.657 ms at the 99th
percentile against 2.0) and hung past its 900 s at load 59, then passed alone from load 14 (1.121 ms, 323 s); the last two
board runs passed, 75/75 and 139/139. This note and the README reach only `tracker`, run again after them. The ride review
found no defect a ride shows; its two notes, a hard fall while clicking in now calling the click-in off and the count of
mode writes, are answered in the README's "Modes and locks" and above.
