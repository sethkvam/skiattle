# I6: The rider's holds, the time scale, the pause panel and the count's beep

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: I6-holds-and-time-scale

## Task

The state-machine audit of 2026-11-06 (machines 5, 12 and 16 in the owner's doc, "Skiattle: implicit state machines")
found the rider's physics switched on and off by several owners with no names for why, and `Engine.time_scale` written
from six places. I1 to I5 fixed the faults at the modes' hand-overs; this task names what is left. The owner asked on
2026-11-08 for every remaining audit item to be built.

1. **The library's elevator** (`secrets.gd`, `_carry`, `_step_in`, the ride up, `paused`). Owner, 2026-11-08:
   - **F is refused while the car moves** ("Refused while it moves"). Today `_toggle_foot` passes because
     `rider.can_step_out()` reads an `on_snow` left from before the ride, and the walker starts in the empty shaft.
   - **The car goes back down once the rider is off** ("Back down once off"): once the rider steps off at the top, the
     car glides back to the lobby at its riding speed, so the next rider doesn't step into an empty shaft and see the
     car jump down on its first frame.
   - **One owner of the rider's physics.** `secrets.gd` switches `rider.set_physics_process` in four places and treats
     "physics on" as "riding", while `ride.gd`'s `_pause_rider` switches it too and mirrors `secrets.paused`. Give
     `ride.gd` named holds (the pause, the count, the mat, a put-back's wait, the shuttle, the heli, the bus, the lift,
     on foot): the elevator asks for and releases a `lift` hold, and the rider's physics is on only with none held.
     I3's `_enter()` table already says which states hold; build on it rather than beside it.
2. **One owner of the time scale.** `Engine.time_scale` is written by `ride.gd` (the free camera, `_end_event`, survival
   each tick and at death, `_exit_tree`, the skins' time squeeze) and by `pause_menu.gd`, whose snapshot `_scale` hangs
   on its `held` flag. One `_apply_time_scale()` in `ride.gd` works it out from the state, the pause and what the mode
   asks for (survival's `speed`, D4's time on skins), and every change of those calls it.
3. **One survival choice per frame.** `_follow_survival` (`ride.gd`) can call `survival.choose()` twice in one frame, so
   a second key takes a choice from an offer the player never saw. Take the first key pressed and ignore the rest that
   frame.
4. **The pause panel's views as an enum.** `pause_menu.gd` encodes hidden, main, the question, the question only, the
   controls page and the free camera in four bools plus the tree's pause and `ride.gd`'s state. Make them
   `enum View {HIDDEN, MAIN, ASK, ASK_ONLY, CONTROLS, FREE_CAM}` with one `_go(view)`. Where FREE returns to stays
   `ride.gd`'s; the panel stops needing `held` to decide the time scale (item 2).
5. **The count's beep repeats after the free camera.** `sound.gd:307-313` resets `_count_shown` when the state leaves
   COUNT, and back in COUNT the same number beeps again. Skip the comparison while the state is FREE.
6. **The free camera flies behind the menu's Settings and Controls pages.** In MENU it processes and polls WASD/QE while
   those pages swallow only key events. Park it while either is open.

## Touches

`scripts/ride.gd`, `scripts/secrets.gd`, `scripts/pause_menu.gd`, `scripts/sound.gd`, `scripts/survival.gd` if `speed`
moves; `tools/test_secrets.gd`, `tools/test_survival.gd`, `tools/test_ride_mode.gd`, `tools/test_sound.gd`,
`tools/test_free_ride.gd`; the README's library, survival, pause and sound sections where a behaviour they state changes.
`ride.gd` means a ride review (`AGENTS.md`).

## Done when

- [ ] Headless, F during the elevator's ride up is refused and the ride goes on to the top; fails on `main`.
- [ ] Headless, after a ride up and the rider off at the top, the car is back at the lobby within its ride's time; a
      second ride starts from a car standing at the lobby; fails on `main`.
- [ ] Headless, `rider.set_physics_process` is written in one place, and the rider's physics is on exactly when no hold
      is held, through a pause, the count, the mat, a put-back, the shuttle, the heli, the bus, the lift and on foot.
- [ ] Headless, `Engine.time_scale` is written only in `_apply_time_scale()`, and survival's slow time survives pause,
      the free camera and the controls page with the same figures `test_survival.gd` checks today.
- [ ] Headless, two choice keys pressed in one frame take one choice; fails on `main`.
- [ ] Headless, the pause panel's view reads each of the six through `test_ride_mode.gd`'s pause walk.
- [ ] Headless, the count's number beeps once after a trip to the free camera; fails on `main`.
- [ ] `tools/ride_trace.sh diff` shows the traced rides unchanged, and the steps `tools/gate_steps.py` names pass.
- [ ] The `ride-reviewer` read it and the PR answers each finding.

## Comments
