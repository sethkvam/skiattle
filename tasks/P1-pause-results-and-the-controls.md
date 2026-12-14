# P1: Pause, a results line and the controls on screen

State: closed
Lane: Game mode
Needs: -
Branch: night/P1-pause-results-and-the-controls

## Task

The game has no pause. `ride.gd`'s states are MENU, COUNT, RIDE, DONE, FREE and SHOOT
(`scripts/ride.gd:75`); Esc goes straight to `_show_menu()` (line 208), which ends the run, and in an
event ends the event, with no question asked; nothing sets `get_tree().paused`, and `Engine.time_scale`
is touched only by a survival's level-up. Tab's free camera stops the rider, so it is the only way to
stop and look, and it hides the HUD. The keys are two 16-point lines at the bottom of the HUD (lines 726
and 859), with no pad names, and nowhere in the game can a player read them while stopped.

Add:

- **Pause.** Esc (Start) during COUNT, RIDE, SHOOT and a survival pauses: the rider, the others, the
  zombies and the clock stop, with `get_tree().paused` holding the tree and the HUD's layer on
  `PROCESS_MODE_ALWAYS`. The panel offers Resume, Restart (the run again; in an event the stage again),
  Controls, and Back to the runs, which asks once more in an event, since it forfeits the bracket. Esc
  again resumes. A survival's slow time comes back as it was. Tab still opens the free camera from the
  pause.
- **Controls.** A page listing every action in `ride.gd`'s three action tables with its keys and its
  pad control, built from the InputMap so it can't drift from what the keys do, plus the profile's own
  trick keys (`_trick_keys_text()`). It opens from the pause and from the run picker.
- **A results line.** After a timed run, the time, the best and the difference ("+2.31" or "best by
  1.04"); `_finish()` shows only "best!" or "best %s" today (line 352).

Keep the player's own files out of the gate. `pick_rider()` writes `user://rider.json` every time it
is called (line 436), and `test_ride_mode.gd` calls it twice (lines 27 and 30), so every gate run on
the owner's machine leaves the rider set to the snowboard. Give `ride.gd` a static `save_dir` like
`Events.career_path`, and have every test that loads the Ride node point it at a scratch folder, as
`test_events.gd` does for the career file (`test_events.gd:24`).

## Touches

`scripts/ride.gd` (states, the pause panel, the controls page, the results line, `save_dir`),
`tools/test_ride_mode.gd`, the README's Playing section. `ride.gd` means a ride review (`AGENTS.md`).

## Done when

- [x] `test_ride_mode.gd` pauses mid-run with Esc: the clock, the rider's position and `s` are the same 120 frames later; Esc again resumes and the clock runs on; Back to the runs from a cross asks a second time and then reaches the menu with `active_event` empty.
- [x] The same test rides the keys path, not only the autopilot: it presses tuck (`Input.action_press`) for 5 s on a run and the speed rises; then it finishes a course (or sets `s` to the finish) and the best time is written to the scratch `save_dir` and read back after the Ride node is rebuilt.
- [x] The controls page names every action in the InputMap that starts with `ride_`, with at least one key each and the pad's control where one is mapped.
- [x] No test writes under `user://`: `grep -n 'user://' game/tools` finds nothing, and `ride.gd` reaches its three files only through `save_dir`.
- [x] `tools/validate.sh` passes with the city's ride traces unchanged on both profiles.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`).
- 2026-11-03: checked the audit's evidence against `acb3f9c`. The line numbers and the behaviour it describes hold, with these corrections. There are four action tables, not three: `maps.gd` adds `ride_bus`, so the page has 23 rows, ride.gd's 22 and that one. `Engine.time_scale` is also written by `_toggle_free()`, `_end_event()` and `_exit_tree()`, each only to end a survival's slow time. The grep needs `-r`; with it, it found six comment lines and no code, and those comments are reworded. Seven tests keep the Ride node: `test_ride_mode`, `test_events`, `test_biathlon`, `test_survival`, `test_banked_slalom`, `test_bus` and `test_settings`. Two of them kept a career file at a fixed path that two gates would share; `tools/scratch.gd` gives each process its own folder.
- 2026-11-03: choices the task left open. A biathlon or a survival is one stage whose state is in its race or its run, so Restart starts it from the top. Esc over a stage's result asks the same question as Back to the runs, because it forfeits the event too. Esc with a heat's others still riding pauses them. Esc in the free camera goes to the pause, because it used to end the run with no question.
- 2026-11-03: the first four boxes are ticked: `test_ride_mode.gd` passed on `66f76c5` and `grep -rn` finds nothing. The last box stays unticked and the task stays open. The city's traces are unchanged, 442 values on two profiles with 0 different. `tools/validate.sh` hasn't passed as one run: `test_survival.gd`'s `_budget` failed at load 31 on 12 cores, p99 8.318 and 5.398 ms against the 2 ms budget, means 1.083 and 0.643 ms. `survival.gd` has no diff here, and `_budget` calls `Run.tick` directly, so nothing in P1 can change that cost. On the parent's note of 2026-11-03, the steps after survival ran by hand once each, and all passed. To close: run a strict `tools/validate.sh` on a quiet machine, tick the box, set `State: closed`, drop `Status:` and add the closing note. The ride review ran; the PR answers its findings.

### 2026-11-03: closed

Closed on `integration-2026-11-03`. `tools/validate.sh` on `integration-2026-11-03` at `475df7a`, merged with `main` at `e538640` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine. The city's traces: this branch's code on main's data is byte for byte main's on all 12 traces, so no code moved a ride; on the rebuilt data only F1's, R4's and S8's data moved them (the PR says which). `git grep 'user://' game/tools` finds nothing but the tripwire's own split string. The free-ride's Esc, Restart and way out are `e618b45`, tested in `test_free_ride.gd`. Nobody has seen the panel or the page rendered: the PR's display list names them.
