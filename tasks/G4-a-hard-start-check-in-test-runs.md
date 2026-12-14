# G4: A hard start check in test_runs.gd

State: closed
Lane: Rider
Needs: F1, G2
Branch: night/G4-a-hard-start-check-in-test-runs

## Task

F1 moved three starts onto the snow, and nothing stops the next one going wrong. `test_runs.gd`'s `_report_start` prints the hardest landing
and the falls in the first `START_M` (50 m) of a run and fails nothing on them: `pass` is computed in `_ride` without them. `51_runs.py:427`
asserts only `surf.on_terrain[0]`, which catches a start on a model. A start on a terrain bank or a cliff edge that lands hard passes the
pipeline and shows only in a column nobody is asked to read. #65's review asked for a hard check, with `Needs: G2` so that it only ever rides
a scene built from current data. G2 and F1 have closed and `main`'s rebuild has landed, so it can be hard now.

Fail a city course whose first 50 m has a fall or a landing over 1.5 m EFH. That is `rider.gd`'s `EFH_CLEAN` (McNeil et al. 2012; US TPC) and
F1's own box. City courses only: their starts are chosen by hand and `start_m` can move them. A ski area's starts come from OSM, so keep
reporting them, read what they say, and leave that for another task if it's worth one.

It should pass as it stands, by the logs: in today's two city steps at 16:40 and 16:41, on skis and on the board, every course reads 1.14 m at worst
with 0 falls (Lumen Field's big air, and High Point at 1.13–1.14 m).

## Touches

`tools/test_runs.gd` (a run's `pass`, and the report after the trace's result line, so a trace stays as it was), the README's Verification row.
`test_runs.gd` means a ride review (`AGENTS.md`), though nothing here should move a ride.

## Done when

- [x] `test_runs.gd` fails a city course with a fall in its first 50 m or a landing there over 1.5 m EFH, on skis and on the board, and prints which.
- [x] A course started 20 m over the snow on the real map, as Red Square was before F1, makes the check fail; the same for a start on a terrain bank, which `51_runs.py`'s assert passes.
- [x] `tools/ride_trace.sh diff` shows every trace byte for byte the same, as the check only reads.
- [x] `tools/validate.sh` passes.
- [x] The `ride-reviewer` read it and the PR answers each finding.

## Comments

### 2026-11-03

Filed from #65's review. Lane Rider because `AGENTS.md` treats `test_runs.gd` as one system with the rider, and T4 touches it too.

### 2026-11-06: closed

Closed by `6ebb6c3`, `49f1ffc`, `cae3df2` and the commit with this note, on `main` at `e321134`.

- **The check.** `_report_start` fails a city course (`_checks_start`: not a `res://resorts/` scene) on a fall in its first 50 m
  or a landing there over `Rider.EFH_CLEAN`, and puts `start_fault` in the results and a `start fails:` line in the log. It
  counts a landing only until the ride first passes 50 m, by the rider's clock. It runs after the trace's result line. The
  task's own figures were close: today every city course's one landing in its first 50 m is the test's drop at the start,
  1.10–1.22 m on skis and the board, First Hill to Smith Tower at 1.22 m, not 1.14 m. That leaves 0.28 m, which the README states.
- **Box 1.** `.work/g4/wire_check.gd` adds a 2.0 m landing at 10 m to one city run's log and a fall at 10 m to another's, then
  runs `test_runs.gd`'s own `_run`. On skis and the board both FAIL with `start fails:` naming which; the third passes; exit 1.
  The same timed at the run's end passes. On Baker all pass, with the figures reported.
- **Box 2.** `test_start_check.gd`, a gate step: Red Square from 13 m behind its first point, on Raitt Hall's eave 19.4 m over the
  line, falls at 4.6 m at 8.45 m EFH (the board 8.44 m). Kinnear Park from the bank above its line at 147 m, open terrain 12.3 m
  over the line, falls at 5.6 m at 3.56 m. Each passes every other rule. `51_runs.py`'s `Surface` puts the first on a model and the
  second on the terrain, so its assert passes the bank (`.work/g4/assert_51.py`). Volunteer Park's bank landed at 1.48–1.56 m,
  too close to 1.5 m to use.
- **Box 3.** `tools/ride_trace.sh record` on `main`'s code (696 s), on `6ebb6c3` (626 s) and on `49f1ffc` (596 s): `diff` shows all
  12 traces byte for byte, and `compare` moves no run.
- **Box 4.** Strict, whole `tools/validate.sh` at `cae3df2`: `validate: ok (all) in 2145 s`, at loads of 4.4 to 24.1. The city 15/15
  on both riders, `start_check` PASS in 13.2 s. Two gates before it stopped at `sound` on `effects muted` (-13 and -11 dB), the
  stale mixer read G9 (#84) fixes; `sound` passed 3 of 3 alone between them.
- **Box 5.** The `ride-reviewer` read `6ebb6c3` and `49f1ffc`: nothing moves a ride. It made six findings. Five are fixed in
  `49f1ffc`. The sixth, the headroom, stays as the task's rule, with the reviewer's agreement; the PR answers each.
- **The ski areas.** No run falls in its first 50 m on any profile. Big Chief Bowl (Stevens) lands at 2.90 m at 35 m and Brain
  Damage (Crystal) at 2.89 m at 49 m, on skis and the board, and Paradise Trees (Crystal) at 2.69 m on the snowskate alone. All
  are on the runs' own steep ground, so no task follows (README, Checks against what the resorts publish).
