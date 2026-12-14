# T4: Reset the rider fully in place()

State: closed
Lane: Rider
Needs: -
Branch: night/T4-reset-the-rider-fully-in-place

## Task

`Rider.place()` (`rider.gd:353`) starts every run, restart and put-back, on one rider node that lives as long as the map.
It doesn't clear everything, so what rode before reaches the next ride. #65's review asked for a full reset. In the game this
is a player's second run; in the gate it is every run after the first.

**This moves rides.** The traces change for certain, because `test_runs.gd`'s `TRACE_FIELDS` folds `_touch_v` and `_touch_vn` each
tick. If the fix works, every run in a sequence rides as it does alone, so the falls table, the rivals' race table and any run near a
limit re-roll. Record a full-precision trace with `tools/ride_trace.sh` on `main` before the first change and diff it after. Have
the `ride-reviewer` read it. A run count in `tools/validate.sh` may need a new baseline, which can only rise. A run that stops passing
is fixed or put to the owner, and no limit is loosened to pass. `test_rivals.gd` keeps zero tolerance over 30 rides, by the owner's
choice, and #69's review (finding 6) expects any such change to re-roll it.

**What is shown: the same run ends differently by what rode before it.**

- Colman Pool on the board: of five orders tried, one sinks (README, known limits). On Windows it sinks at 3,379 m in all 6 full
  sets and finishes alone in 653.0 s, the Mac's figure. After just one other run it sinks, the two rides differ from their first
  second, and it leaves the pool at 5.6 m/s against 6.3 (#72).
- Interlaken ravine: falls at 475 m and 543 m in sequence, and at 409 m and 529 m alone (README's falls table, R5).
- Kai on Kinnear Park: 140.5 s alone with no fall, and 151–154 s with 2–3 falls in sequence (README, X1's known limits; #69's
  finding 6).

**What is only suspected: that these share one cause, and that `place()` is it.** Nobody has traced any of the three to a field.

**What `place()` leaves on `main` at `83b8a53`,** counted by a script over `rider.gd`'s `var` lines and by reading its helpers, with no
ride run. Of 90 fields, 51 are set in `place()` and 15 in what it calls (`_unlock_grind()`, `_start_air()`, `_settle_deck()`). These
24 are left: `driver`, `figure`, `_figure_pose`, `_ride_profile`, `ground_normal`, `grind_m`, `grind_v`, `_touch_v`, `_touch_vn`,
`_launched`, `_ride`, `_top_y`, `_ride_y`, `_grind_line`, `_grind_i`, `_grind_v_in`, `_grind_s`, `_grind_phase`, `_skip_until`,
`_manual_t`, `_manual_nose`, `_manual_n`, `_manual_out`, `_change_to`. The first four should survive a ride. #65's review counted
38 of 80 on F1's branch; that list included fields the helpers reset, such as `_air_yaw` and `grinding`.

**Where to look first, inferred from reading:**

1. `_touch_v` and `_touch_vn` are written at each touchdown before `_land()` reads them, so they probably reach the trace and not the
   ride. #65's review saw the same: the per-second rows and results matched. Resetting them may only settle the hash.
2. The engine's floor state is the likelier cause, and no field count shows it. `is_on_floor()` and `get_floor_normal()` keep the last
   `move_and_slide()`'s answer. `click_in()` already works round that (`rider.gd:344`: "is_on_floor() and its normal are still where
   the rider last was"), and `place()` doesn't. `_physics_process` reads them at `rider.gd:449`, so a ride's first tick can slide on
   the floor where the last ride ended. That would fit #72's "differ from their first second".
3. Outside the rider, not checked: the tree tiles `fill_now()` leaves loaded, the Terrain3D collision built round the camera, and the
   order the physics server visits bodies (#68's review, finding 3, also inferred).

Find the first tick where a run alone and the same run after another part, for High Point on the board first, and fix what that shows.
If state outside the rider remains, ship the rider's part, name the rest and file it (`tasks/README.md`, step 2).

## Touches

`scripts/rider.gd` (`place()`, perhaps `click_in()`), `tools/test_rider_physics.gd`, `tools/test_runs.gd` (a way to name the order),
`tools/validate.sh` (the order check, and any baseline that rises), the README's falls table, race table and the known limits that
say a result depends on what rode before. The rider means a ride review (`AGENTS.md`).

## Done when

- [x] `tools/ride_trace.sh record` ran on `main` before the first change and `diff` after, and the PR lists every ride that parts by more than 1 mm, with why.
- [x] A headless test rides the rider through a landing, a grind, a manual and a deck flick, then calls `place()`: every script variable equals a new rider's but for a short named list, each with its reason, and the first tick after it reads no floor from the ride before.
- [x] **Order independence of a run's result.** A gate step, on skis and on the board, rides High Point, Interlaken and Kinnear Park each alone in a new scene and after each of Lumen Field's big air and Red Square, the two orders that sank the board. The result, `time_s` to the tick, the falls and the end position match in every order. Keep it under about 3 minutes at a quiet load.
- [x] Kai's Kinnear Park reads the same time and falls alone and in `test_rivals.gd`'s sequence, or the README states what still differs and why.
- [x] `tools/validate.sh` passes with no baseline lowered and no limit loosened, and the PR names any baseline that rose.
- [x] The `ride-reviewer` read it and the PR answers each finding.

## Comments

### 2026-11-03

Filed from #65's review and today's symptoms (`integration-2026-11-03`, #73). T5 and G7 wait on this. R5's falls may read differently after it,
so measure them after it where the order allows.

### 2026-11-04

Closed by `ba5dec8` (the reset, the reset test, the order step), `7aee57d` (the two tests that leaned on the stale floor, the README's figures, T6) and
`b50aa9f`, with `main` merged at `7c3613c` in `1f31228`. The strict, whole `tools/validate.sh` ended `validate: ok (all)` in 1775 s at `b1e0cef`, on a machine that
was quiet for three checks before it began; no baseline moved and no limit changed. `ride_order` read 12 of 12 orders in 108 s, against 0 of 12 on `main`. Traced to the
first tick: `place()` left the engine's floor, and that was what moved the rides. On reversed maps 819 of 822 rides keep their tick hash, every one on skis and on the
board. The other three are on the snowskate at Stevens, filed as T6. The `ride-reviewer` found no defect that fails a run or buys a pass, and the PR answers each finding.
