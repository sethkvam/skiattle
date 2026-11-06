# G4: A hard start check in test_runs.gd

State: open
Status: ready-for-agent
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

- [ ] `test_runs.gd` fails a city course with a fall in its first 50 m or a landing there over 1.5 m EFH, on skis and on the board, and prints which.
- [ ] A course started 20 m over the snow on the real map, as Red Square was before F1, makes the check fail; the same for a start on a terrain bank, which `51_runs.py`'s assert passes.
- [ ] `tools/ride_trace.sh diff` shows every trace byte for byte the same, as the check only reads.
- [ ] `tools/validate.sh` passes.
- [ ] The `ride-reviewer` read it and the PR answers each finding.

## Comments

### 2026-11-03

Filed from #65's review. Lane Rider because `AGENTS.md` treats `test_runs.gd` as one system with the rider, and T4 touches it too.
