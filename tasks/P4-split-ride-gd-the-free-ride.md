# P4: Split ride.gd: the free-ride and the events' formats out of the ride

State: open
Status: ready-for-agent
Lane: Game mode
Needs: P3
Branch: P4-split-ride-gd-free-ride

## Task

P3 (`tasks/P3-split-ride-gd-the-modes.md`) took the HUD (`scripts/hud.gd`), the run picker (`scripts/run_picker.gd`), the
markers (`scripts/markers.gd`) and the biathlon's and the survival's ride sides (`scripts/biathlon_ride.gd`,
`scripts/survival_ride.gd`, behind `scripts/ride_mode.gd`) out of `scripts/ride.gd`, which went from 3,268 lines to 2,008.
P3's box of under 800 lines was set on 2026-11-03, when the file was 1,963 lines and those five files would have reached it;
by the time P3 was taken R2's free-ride, C1's walker, R3's heli, D4's lapse on skins and the state-machine audit's states and
holds (I3, I6, I7, R6) had grown it by 1,305 lines, so the box moved here with the rest of the split. The interface is in
place: `ride.gd` asks its `mode` each thing it used to work out per format (`ride_mode.gd` lists them), and every other
format still leaves `mode` null and keeps its branch in `ride.gd`. This task gives those formats files of their own, along the
seams the code already has, with no change in behaviour:

- **The free-ride**, as a format behind `ride_mode.gd` (a file such as `scripts/free_ride_mode.gd`; `scripts/free_ride.gd`
  already holds the session, the places and the random pilot): `start_free_ride()`, `_follow_free_ride()`, `_free_ride_back()`
  and the put-back's wait, the lapse on skins (`lapse`, `_follow_lapse()`, `_set_lapse()`), the walker (`_toggle_foot()`,
  `_step_out()`, `_click_in()`, `_end_foot()`, `_follow_body()`, `free_body()`), the heli (`phone_heli()`, `fly_heli()`,
  `_board_heli()`, `_heli_back()`, `heli_failed()`, `heli_dropped()`), the map and the places (`map_overlay()`,
  `free_places()`), the free-ride's part of `can_take_bus()` and `hold_for_bus()`, and the `if free_ride` branches in
  `_unhandled_input()`, `_restart()`, `_follow()`, `_update_hud()`, `_new_pilot()`, `_toggle_autopilot()` and `_end_event()`.
  `heli.gd` then reads the free-ride's file rather than `ride.gd`'s public steps P3 gave it.
- **A cross and a race**, with the others on the course: `_add_other()`, `_add_lanes()`, `_place()`, `_follow_others()`,
  `_touch()`, `_take_off()`, `_clear_others()`, `_all_others_in()`, `_heat_order()`, `_other()`, `_update_positions()`, the
  racing lines (`_rival_lines()`, `_lines_key()`, `_lines`), the ground strip (`_lay_ground()`, `_through_ground()`), and the
  results (`_qualified()`, `_keep_qualification()`, `_heat_ridden()`, `_race_ridden()`). M1's heat builds on this file.
- **The judged and timed runs and the freeride's face**: `_judged_run()`, `_timed_run()` and `_timed_bests`, the judges
  (`panel`, `_judge_spots`, `score_hook`), and the freeride's gate and arch (`_follow_freeride()`, `arch`, `arch_dir`,
  `gate_y`, its markers and its HUD line, and `_physics_process()`'s `scoring.watch.at_s`, which a freeride skips).
- Then `start_event()`'s and `_start_stage()`'s matches, `_stage_result()`'s and `stage_name()`'s go, and an event always has a
  `mode`. If the line count still asks for it, the timed run and its Trick variant as the default format, and the input
  actions (`_add_actions()`, `_add_trick_actions()`, `Keys`) in a file of their own.

Do it on a quiet night with `main` merged in first, as P3 was: every Game mode task edits these functions.

## Touches

`scripts/ride.gd`, `scripts/ride_mode.gd`, the new format files, `scripts/heli.gd`, `scripts/hud.gd` and
`scripts/run_picker.gd` where they read what moves; the tests and tools that read the moved names (`test_free_ride.gd`,
`test_heli.gd`, `test_walker.gd`, `test_bus.gd`, `test_secrets.gd`, `test_events.gd`, `test_resort_events.gd`,
`test_rivals.gd`, `test_banked_slalom.gd`, `test_ride_mode.gd`, `capture_ride.gd`, `probe_player_start.gd`);
`docs/OVERNIGHT.md`'s review list. `ride.gd` means a ride review (`AGENTS.md`).

## Done when

- [ ] Every ride trace and the 17 Game-mode steps P3 compared (`ride_mode`, `events`, `resort_events`, `banked_slalom`,
      `biathlon`, `survival`, `free_ride`, `heli`, `walker`, `bus`, `rivals`, `secrets`, `secrets_restart`, `spot_book`,
      `sound`, `sound_off`, `sound_same`) read as they did before the split, field for field, on all three profiles, but for
      names that moved.
- [x] `ride.gd` is under 800 lines, holding the state machine (`enter()` and its `ENTER` table), the course, the rider, the
      checkpoints and the drivers (`set_driver()`), and no file in `scripts` reaches into another's private (`_`) members.
- [ ] `tools/validate.sh` passes, and `docs/OVERNIGHT.md`'s review list names the new format files.

## Comments

- 2026-11-10: filed by P3 (branch `P3-split-ride-gd`) with the rest of its split, as `tasks/README.md` says for a task too big
  for one PR. P3's PR lists what each of its files took and the orders it kept.

- 2026-11-10: the final slice reaches 797 lines, including the plain timed/Trick format, pause controller and startup/input
  wiring. The extracted files read only public members. Existing private accesses elsewhere (for example `sound.gd` to
  the rider and maps, and course builders to `Course._measure()`) predate P4 and are outside this split. Trace and gate
  evidence and closure follow once their runs finish.
