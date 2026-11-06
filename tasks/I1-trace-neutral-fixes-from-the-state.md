# I1: Trace-neutral fixes from the state-machine audit

State: closed
Lane: Game mode
Needs: -
Branch: I1-state-machine-fixes

## Task

A read of the game's implicit state machines on 2026-11-06 (the owner's doc "Skiattle: implicit state machines") found
faults where one mode hands over to another and an entry or exit forgets a side effect. These are the ones that move no
traced ride: none touches `rider.gd`, `autopilot.gd` or a profile, and `test_runs.gd` rides none of these paths. The owner
asked for them as the first step of the audit's suggested order.

1. **A restart while waiting keeps the abandoned stage's assists.** `_finish()` stores `_event_assists` (`ride.gd:470`)
   as the rider crosses the line; Esc while the others still ride opens the full pause (`_menu_key`, `:588`), and Restart
   runs `_start_stage()`, which never resets them. A clean re-ride then files its place and medal as assisted, against
   the comment at `:488`. Record the stage's assists when its result is taken, not at the line.
2. **A free-ride's put-back doesn't settle the gates.** `_free_ride_back()` (`:2284`) never calls `free_ride.settle()`,
   while the start (`:2236`), the heli drop (`:2355`) and clicking in (`:2402`) do. Most gated events have their gate at the
   run's start, where a put-back lands, so R there starts the event. Turning P off inside a gate fires it the same way.
3. **A failed heli call on foot.** `fly_heli()` (`:2318`) ends the walker before the flight has a drop; when the search
   finds none, `_heli_failed()` leaves the rider live on skis where the walker stood (on a facade, mid-mantle). End the
   walker only once a drop is found. (A pick always finds somewhere, falling back to the nearest street and then the
   map's first run, so the failure is a guard more than a path a player meets.) Also: H during a put-back's wait freezes the wait and hangs the rider at the door for
   up to 0.5 s after the drop (`phone_heli`, `:2305`, doesn't check `_free_pause` as F does), and a second `fly_heli()`
   orphans the first flight. R6 named both from the same audit; this task takes them.
4. **Ghosts left frozen in a free-ride.** `ghosts.stop()` runs only in `_show_menu()` (`:656`). Forfeiting an event
   entered from a free-ride gate goes `_leave` → `_back_to_hub` → `start_free_ride`, which leaves the event's "Your best"
   figure standing still, and the first web then brings out its assisted ghost too.
5. **Biathlon's breath carries from bout to bout.** `Sway` is made once per race and `Race.start_bout()`
   (`biathlon.gd:221`) resets only the shots and the bank, so `hold_s`, `gasp_s` and `size` carry into the next bout.
6. **A survival put-back below zero health can be survived.** `Run.put_back()` (`survival.gd:1050`) lowers health with
   no death check; death is checked only at the end of the next tick, after any heal in it. One `_lose_health()` that
   both `_contact` and `put_back` use, setting `dead` at 0.
7. **The free camera's first drag snaps the view.** `free_camera.gd` reads `_yaw` and `_pitch` only in `_ready()`;
   `_toggle_free()` copies the chase camera's transform (`ride.gd:572`), so the first right-drag snaps back to the old
   angles. A parked camera also turns on right-drags while riding.
8. **`_end_event()` has no reset test.** It resets about 35 fields and is all that keeps the ride's modes exclusive.
   `test_rider_physics.gd`'s `_place_resets` checks `rider.place()` field by field; give `_end_event()` the same check.

## Touches

`scripts/ride.gd`, `scripts/biathlon.gd`, `scripts/survival.gd`, `scripts/free_camera.gd`; `tools/test_ride_mode.gd`,
`tools/test_events.gd`, `tools/test_free_ride.gd`, `tools/test_heli.gd`, `tools/test_walker.gd`, `tools/test_biathlon.gd`,
`tools/test_survival.gd`; the README where a behaviour it states changes. `ride.gd` means a ride review (`AGENTS.md`).

## Done when

- [x] Headless, in a heat with the others still riding, a stage finished with boost, restarted from the pause and ridden
      clean files its place and medal under the clean category; the check fails on `main`.
- [x] Headless, a free-ride put-back onto a gated event's gate doesn't start the event, and P switched off inside a gate
      doesn't either; both fail on `main`.
- [x] Headless, a heli called on foot whose search finds no drop leaves the walker on foot where it stood; H during a
      put-back's wait is refused; a second `fly_heli()` stops the first flight.
- [x] Headless, after forfeiting an event entered from a free-ride gate, no ghost figure is in the tree.
- [x] Headless, a second bout starts with the sway's held breath and gasp at zero.
- [x] Headless, a put-back that takes a survival run's health to 0 or below ends the run even with a heal in the next tick.
- [x] Headless, the free camera's first drag after `_toggle_free()` turns from the chase camera's angles.
- [x] Headless, `_end_event()` leaves every listed field at its fresh value after a biathlon, a survival, a cross and a
      free-ride, with a list of fields it is allowed to keep, as `_place_resets` does.
- [x] `tools/ride_trace.sh diff` shows the traced rides unchanged, and the steps `tools/gate_steps.py` names pass.
- [x] The `ride-reviewer` read it and the PR answers each finding.

## Comments

### 2026-11-06: closed

Closed by the PR from `I1-state-machine-fixes` (commits 062a47e and the review's follow-up). Each new check fails with
`main`'s five scripts in place (`ride_mode`, `free_ride`, `heli`, `walker`, `biathlon` and `survival` all fail on them) and
passes with this branch's. The cross's qualification stands in for "a heat" in the first box: it is the stage that waits
for the others. `tools/ride_trace.sh diff` reads all 12 traces the same (1,056 runs), and the 46 steps `gate_steps.py` names
passed in 2,907 s. Two test rides moved, neither a traced one: the unscripted biathlon (4/5 and 5/5 in 6:44.15, by design,
in the README) and `test_walker.gd`'s seeded stairway wander, whose lowest point is 1 cm lower because the heli now flies
from foot just before it. The ride review's six findings are answered in the PR. A pick never fails a heli search (the
search falls back to the nearest street and then the map's first run), so the on-foot failure is a guard, and its check
fails the search directly.
