# I11: Report each run's margin to its limits, not only pass or fail

State: open
Status: ready-for-agent
Lane: Rider
Needs: -
Branch: night/I11-report-each-run-s-margins

## Task

`test_runs.gd` passes a run when it finishes within the time limit, strays at most `MAX_OFFSET` (12 m) from the
line, is never stuck for `STUCK_S` (3 s), and hits nothing harder than `CRASH_MS` (8 m/s). A city run also needs
no fall and no landing over `EFH_CLEAN` (1.5 m) in its first 50 m. The gate counts passes against baselines that
are every run. So a run that drifts towards a limit shows nothing until it flips. The coupling investigation of
2026-11-11 (the owner's thread) found several runs sitting close to one:

- **R5's Interlaken terrace:** a landing at 2.90 m EFH against the 3.0 m crash. One variant failed on a hit of
  8.04 m/s against 8.
- **T5's skim over Colman Pool:** it had 0.61 m/s to spare before T5 (3.13 after).
- **Snorting Elk Bowl on the board:** 11.0 m off the line against 12.
- **The city's start check:** 1.25 m against 1.5, most of it the test's own drop.

Have every run's result carry its margin to each limit:
- time against the limit;
- distance off the line against 12 m;
- the longest stuck spell against 3 s;
- the worst hit against 8 m/s;
- the worst landing against the 3 m crash;
- for a city run, the first 50 m's EFH against 1.5 m.

Write them in the results JSON and after the run's line, as `_report_start` does, so the per-tick trace stays
byte for byte the same. Then have `tools/ride_compare.py` flag runs:
- within 10 % of a limit;
- whose margin shrank by more than half between two results files.

That way a PR's `make rides` shows what got closer, not only what failed.

Change no limit and no baseline: this task makes them visible, it doesn't move them.

## Touches

`game/tools/test_runs.gd` (results only; the trace and every pass and fail unchanged), `tools/ride_compare.py`
and its cases in `tools/test_tools.sh`, the README ("Verification", "Falls the autopilot still takes" if it quotes
margins).

## Done when

- [ ] Every run's result in `ride_test_out*.json` carries its margins to the six limits above, and its printed line names the closest.
- [ ] `tools/ride_trace.sh diff` reads every traced ride the same before and after.
- [ ] `tools/ride_compare.py` lists the runs within 10 % of a limit, and those whose margin halved between two files; on `main` it names the Interlaken terrace landing, and Snorting Elk Bowl on the board if they are still that close.
- [ ] `tools/validate.sh quick`, `make rides` and the ride review pass.

## Comments

### 2026-11-11

Filed from the coupling investigation at the owner's request, fourth of four (G10, I9, I10, I11).
