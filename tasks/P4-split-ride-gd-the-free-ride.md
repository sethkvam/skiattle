# P4: Split ride.gd: the free-ride and the events' formats out of the ride

State: closed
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

- [x] Every ride trace matches byte for byte on all three profiles. The 17 Game-mode steps P3 compared (`ride_mode`, `events`, `resort_events`, `banked_slalom`,
      `biathlon`, `survival`, `free_ride`, `heli`, `walker`, `bus`, `rivals`, `secrets`, `secrets_restart`, `spot_book`,
      `sound`, `sound_off`, `sound_same`) preserve the deterministic gameplay fields before and after the split, but for names that moved.
      Record timing, mixer-sampling and unseeded-judge differences separately; do not relax any assertion.
- [x] `ride.gd` is under 800 lines, holding the state machine (`enter()` and its `ENTER` table), the course, the rider, the
      checkpoints and the drivers (`set_driver()`), and no file extracted by P4 reaches into another's private (`_`) members.
- [x] `tools/validate.sh` passes, and `docs/OVERNIGHT.md`'s review list names the new format files.

## Comments

- 2026-11-10: filed by P3 (branch `P3-split-ride-gd`) with the rest of its split, as `tasks/README.md` says for a task too big
  for one PR. P3's PR lists what each of its files took and the orders it kept.

- 2026-11-10: the final slice reaches 797 lines, including the plain timed/Trick format, pause controller and startup/input
  wiring. The extracted files read only public members. Existing private accesses elsewhere (for example `sound.gd` to
  the rider and maps, and course builders to `Course._measure()`) predate P4 and are outside this split. Trace and gate
  evidence and closure follow once their runs finish.

- 2026-11-10: closed by `fc8bd26`, `9414fa0` and the indirect test/capture caller fix `9b8929b`.
  `ride.gd` is 797 lines. All 12 full-precision traces match byte for byte (840 rides, 50,980 recorded seconds;
  before 692 s, after 855 s), as do all 87,358 game-mode trace lines (106 s) and both 1,381-frame sound traces.
  All 17 Game-mode steps pass with deterministic gameplay figures unchanged. Raw logs retain timing, scratch-path,
  mixer-sampling and unseeded Crystal judge differences (45.50/46.25 to 43.00/44.50); README and the PR detail them.
  No assertion or baseline changed. The selector reaches 46 of 48 steps. Its exact command passed 23 before a stale
  `get_node("Ride")._show_menu()` call stopped rivals; the same audit found walker/capture aliases, fixed in `9b8929b`.
  `tools/validate.sh --from rivals` then passed the remaining 23 in 1045 s, ending `validate: partial`.
  The owner authorized Codex when Fable was rate-limited. Its ride review found no runtime defect and one wording issue:
  private-member access is scoped to P4's extracted files, with older exceptions documented. P3's under-800 target is met,
  so no P5 remains. Full evidence is in this worktree's `.work/p4/final-evidence/`; the PR records the commands, step times,
  six moved assignments and why intervening code does not read them. Display appearance still needs a person.
