# F1: Starts on the snow: Red Square, High Point and James Street

State: closed
Lane: City map
Needs: -
Branch: night/F1-starts-on-the-snow-red

## Task

Two of the ten hand-picked runs crash the rider in their first ten metres, and a third twice on
James Street, and the README's falls table hands all three to this lane (README, "Falls the autopilot
still takes", the rows whose "Fixed by" says City map):

- **Red Square to Husky Stadium** starts about 20 m over the snow and lands at 9.2 m EFH at 4 m.
- **High Point to the Fauntleroy ferry** starts on the High Point library's roof, 5.5 m over the
  ground, and lands at 5.7 m EFH at 9 m.
- **First Hill to Smith Tower** has two drops of 6 m in 4 m on James Street, at 593 m and 630 m, that
  land at 5.8 and 6.5 m EFH "at any speed".

A crash is anything over 3 m EFH and a clean landing 1.5 m or less (`rider.gd` EFH_CRASH and EFH_CLEAN;
McNeil, Hubbard and Swedberg 2012, cited in `docs/GAME_LOOP.md`). A first-time player who presses the
Red Square run's key is on the ground before the count's "GO" has faded. Move the two starts onto the
snow in `51_runs.py` (the start waypoint, or the first point's height), or keep High Point's as a drop
only if it lands under 1.5 m EFH; ease James Street's two drops by moving the line or by levelling the
ground across them the way `groom` in `50_export_engine.py` levels a line, and say which. The fall at
192 m on Volunteer Park is the rider's (the body's tilt), not this lane's.

## Touches

`pipeline/51_runs.py` (the three runs' waypoints), `pipeline/50_export_engine.py` only if the grooming
changes, `game/seattle.tscn` (rebuilt), the README's falls table and its Playing section.

## Done when

- [x] `test_runs.gd` on skis and on the snowboard reports no fall in the first 50 m of Red Square and of High Point, and the hardest landing in each run's first 50 m is at or under 1.5 m EFH.
- [x] First Hill to Smith Tower rides with no fall between 580 and 640 m on either profile, and no new fall anywhere on the run.
- [x] The city still rides 13/13 on both profiles, the other ten courses' ride traces are unchanged (`docs/OVERNIGHT.md`, "Review"), and the `ride-reviewer` has read the diff.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`) from the README's falls table, which names this lane as the fix for all three.
- 2026-11-03: the audit's evidence, checked on main's data before any change. The falls are as it says: on skis Red Square 9.2 m EFH at 4 m, High Point 5.7 m at 9 m, First Hill 5.8 m at 593 m and 6.5 m at 630 m; on the board 9.4, 5.7 and 6.1 m at 593 m. Three corrections. Red Square's first point is 16 m over the ground under it (Raitt Hall's eave) and 19 m over the snow it lands on. James Street has a third step the table misses, 9.6 m in 8 m at 610 m, and a smaller one at 573 m. And the drops aren't in the street at all: they lie in gaps in the lidar's ground returns under I-5's decks, and the returns on either side sit on one straight grade. So James Street's fix is levelling, the way `groom` does, not moving the line.
- 2026-11-03: the work, in `54e08c7`, `35f8813`, `020ff71`, `d505d98` and the commit with this note. Red Square starts 13 m along its line and High Point 11 m (`start_m` in `51_runs.py`), both on the ground. James Street is levelled, not moved: `grade` in `51_runs.py`, and the grade pass in `groom`. It is one straight 16.4 % over 571-633 m, with the 77 ground returns within 2 m of the line a median 0.01 m and at most 0.26 m off it. The first boxes' rides are in this worktree's data, on skis and the board: Red Square and High Point have no fall in their first 50 m, the hardest landing there 1.14 m EFH (`test_runs.gd` prints it); First Hill has no fall anywhere, 2 and 1 before.
- 2026-11-03: the third box. 13/13 on both profiles. Against main's build, in `tools/ride_trace.sh`'s format: 8 of the other 10 courses are byte for byte. Pike Street and Volunteer Park, each ridden straight after a changed run, are unchanged in every per-second value and result, with sequence noise of 2-4e-9 m/s in `_touch_v` (Volunteer Park) and in the tick hash; ridden without a changed run before them, both are byte for byte. The `ride-reviewer` read the diff twice. Its findings are answered in the PR.
- 2026-11-03: the gate is not yet passed. `tools/validate.sh` stopped at survival's tick budget under load (load average 48 to 55): 3.373 and 3.969 ms at the 99th percentile against 2 ms, the only failing lines; every step after it passed by hand, once each. It needs a strict `tools/validate.sh` on a quiet machine, run in this worktree or after rebuilding the city as below, since main's data has the old starts and would pass without riding this change. Then set `State: closed` and drop `Status:`.
- 2026-11-03: main's data needs the city rebuilt when this merges: `50_export_engine.py 3 2`, `51_runs.py`, `50_export_engine.py 3 2`, `51_runs.py`, then import and `build_scene.gd`, in that order (README, Known limits, on the Overlook Walk's flag). About 35 min under load and about 2 GB. Until then main still rides the old starts and passes.

### 2026-11-03: closed

Closed on `integration-2026-11-03`. `tools/validate.sh` on `integration-2026-11-03` at `89b0d68`, merged with `main` at `ac05e57` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine. The city rebuilt with `50, 51, 50, 51`, and all three runs ride with no fall in their first 50 m on both profiles. `test_wall_rides.gd` keeps F1's horizontal scan beside S8's fixes, and reads 3 and 5 set aside.
