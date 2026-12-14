# I4: The rider's mode, its driver's inputs, the get-up and the web key

State: closed
Lane: Rider
Needs: -
Branch: I4-rider-mode-and-driver

## Task

The state-machine audit of 2026-11-06 found the rider's mode (snow, air, wall, grind, down, sunk, changing over, skins,
on a rope) spread over about 10 flags, with at least 8 readers each working it out from their own list. It also found
faults at the rider's hand-overs. The owner decided the two design questions on 2026-11-06. Some items here move traced
rides; each says which.

1. **A read-only `mode()`.** One getter in `rider.gd` computed from the existing flags, in the precedence
   `_physics_process` already applies (`rider.gd:495-583`). Point the readers that only classify at it where their result
   stays the same: `can_step_out`, `can_boost`, `change_over`, `web.gd`'s `stopped`, `rivals.gd`'s `touch` and bot,
   the HUD's priority list (`ride.gd:1214`) and `rider_figure.gd`'s chain where it reads the same flags. Where a reader's
   list differs from the getter's, keep its behaviour and say so in a comment, or show the difference is a bug. Moves no
   trace: the traces record the flags, not the getter.
2. **Guards where a mode is entered from outside.** `knock_down()` (`:1561`) crashes a rider that is grinding or wall
   riding; only `rivals.gd:73` stops it today. `_crash()` leaves `_was_jump` set, so a knock during a charged jump on a
   rail pops the downed rider. `_try_grind()` copies `_land`'s crash tests (`:799-806` against `:1497-1508`); share them.
3. **The autopilot writes the trick inputs.** It writes only `steer`, `brake`, `tuck`, `jump` and `wall_ride`; hold a spin,
   flip or grab and press P, and that input stays set, so every later air flips the body into a "tilted" crash, a snowskate
   holds a manual, and a held deck flip kickflips every air. Write 0 to `spin`, `flip`, `grab`, `deck_flip` and `deck_shove`
   each frame. Moves no trace: in `test_runs` they are 0 already.
4. **The get-up's cap counts time on the snow** (owner: "Cap counts snow time only"). `fall_s` grows in the air too
   (`:516-517`), so a rider that crashes and falls more than 2 s gets up the moment it lands (`:1588`). Start the cap at
   touchdown. **Moves traces** of runs that crash high.
5. **The autopilot's stuck timer doesn't count while down.** `_stuck` grows while the rider is fallen
   (`autopilot.gd:84`), so it may hop just after getting up. Reset it while `r.fallen` and on a respawn. **Moves traces** of
   runs with falls; record which.
6. **The slide record breaks at an air or a crash.** `_track_slide()` runs only in the riding branch (`:1137`), so its gap
   timer freezes through an air, a grind, a crash or a change-over, and a slide before a jump continues as the same record
   after it. **Moves snowskate traces** (`_slip_s` is in `TRACE_FIELDS`).
7. **The web key needs a fresh press after an automatic release** (owner: "Needs a fresh press"). After the rope lets go
   over its anchor, within `MIN_ROPE`, on the floor below it, or at a wall ride's start, a held key re-shoots in the same
   tick (`web.gd:62-77`). Gate it as `_held_tricks` gates the trick keys. Releasing the key also resets `web_wait`, which
   today carries a miss's retry wait (up to `RETRY_S`) into the next press. No bot holds the web (`test_runs.gd:35`).

## Touches

`scripts/rider.gd`, `scripts/autopilot.gd`, `scripts/web.gd`, `scripts/rivals.gd`, `scripts/rider_figure.gd` (reads only),
`scripts/ride.gd` (the HUD's priority list only); `tools/test_rider_physics.gd`, `tools/test_web.gd`, `tools/test_rivals.gd`,
`tools/test_runs.gd` only if a recorded field changes; the README's "Tricks, landings and crashes", "Web slinging" and
"Falls the autopilot still takes". Rider lane: a ride review and traces before and after (`AGENTS.md`).

## Done when

- [x] Headless, `mode()` returns each state in `test_rider_physics.gd`'s set-ups, and two flags set at once resolve in
      `_physics_process`'s order.
- [x] Headless, `knock_down()` on a grinding or wall-riding rider ends the grind or ride first, and a knock during a
      charged jump on a rail doesn't pop the downed rider.
- [x] Headless, P pressed while spin, flip, grab and a deck flip are held leaves each at 0 on the next frame.
- [x] Headless, a rider that crashes and falls 3 s lands down and gets up by the get-up's rules counted from touchdown:
      no sooner than `GETUP_S` after it, and within the cap of `SLIDE_MAX_S` on the snow. (Reworded 2026-11-06: on the snow
      the edges stop a downed rider from 30 m/s within 0.34 s, or 0.85 s on the snowskate's 4/s grip, so it gets up
      `GETUP_S` after it stops, before the cap.)
- [x] Headless, the autopilot's `_stuck` is 0 while the rider is down and after a respawn.
- [x] Headless, a snowskate slide before a jump and one after it are two records.
- [x] Headless, after each automatic release the held web key doesn't shoot until it is let go and pressed again, and a
      press after a released miss shoots on its first frame.
- [x] `tools/ride_trace.sh` recorded before and after: the PR lists every run whose trace moved, why, and its result
      against the baselines (45/45, 75/75, 139/139 and the city's), which no change lowers.
- [x] The steps `tools/gate_steps.py` names pass.
- [x] The `ride-reviewer` read it and the PR answers each finding.

## Comments

2026-11-06, closed by the PR that takes it (branch `I4-rider-mode-and-driver`). Items 1, 2, 3 and 7 in 0a34a6b, their
checks in e2146e6; item 4 in a2a0f39, item 5 in 5f1782a, item 6 in 008ec63, each with its check; the README in b2654d8 and,
after the ride review, cb5682f. Full-precision traces on all four maps and three profiles at 7f2a76d, 0a34a6b, a2a0f39,
5f1782a and 008ec63: 0a34a6b left all 12 traces byte for byte the same. Item 4 moved Northway Bowl on skis and the board
and two snowskate runs, item 5 the Interlaken ravine on skis and the board and two snowskate runs, item 6 only the
snowskate's slide records (no other field of any row); every run keeps its pass, with 45/45, 75/75, 139/139 and the
city's 15/15 on skis and the board. `test_rider_physics.gd` 360 PASS, 0 FAIL; each new check fails on the code before its
item. The gate steps `tools/gate_steps.py` named, 46 of 48: `validate: partial, not the gate: 46 steps passed in 2268 s`.
Box 4 is reworded to what the check can show: a downed rider on the snow stops and gets up `GETUP_S` later, before the cap.
The tumble's `TUMBLE_S` still counts from the crash, so a rider that falls longer than 0.5 s lands with its edges in: left
for the owner, since the call was about the cap.

2026-11-06, after #96 merged: the owner's call on it, "Tumble from touchdown". `TUMBLE_S` now counts the time on the snow, as
`SLIDE_MAX_S` does: task I5, branch `I4-tumble-from-touchdown`. The note above that it still counts from the crash is out of
date once that merges.
