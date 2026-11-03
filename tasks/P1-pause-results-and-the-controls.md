# P1: Pause, a results line and the controls on screen

State: open
Status: ready-for-agent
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

- [ ] `test_ride_mode.gd` pauses mid-run with Esc: the clock, the rider's position and `s` are the same 120 frames later; Esc again resumes and the clock runs on; Back to the runs from a cross asks a second time and then reaches the menu with `active_event` empty.
- [ ] The same test rides the keys path, not only the autopilot: it presses tuck (`Input.action_press`) for 5 s on a run and the speed rises; then it finishes a course (or sets `s` to the finish) and the best time is written to the scratch `save_dir` and read back after the Ride node is rebuilt.
- [ ] The controls page names every action in the InputMap that starts with `ride_`, with at least one key each and the pad's control where one is mapped.
- [ ] No test writes under `user://`: `grep -n 'user://' game/tools` finds nothing, and `ride.gd` reaches its three files only through `save_dir`.
- [ ] `tools/validate.sh` passes with the city's ride traces unchanged on both profiles.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`).
