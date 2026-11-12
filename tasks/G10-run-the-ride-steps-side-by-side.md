# G10: Run the ride steps side by side

State: closed
Lane: Tools
Needs: -
Branch: night/G10-run-the-ride-steps-side-by-side

## Task

Since #118 a change that can move a ride runs `make rides`: `quick`, then eleven steps one after another. Eight of
them are `test_runs.gd` rides, one process per map and profile (the city's on skis and the board, and each ski
area's). On 2026-11-11 they took 829 s together: the city's 146 s and 147 s, Baker's 62 s and 64 s, Stevens' 84 s
and 86 s, and Crystal's 128 s and 128 s (the wall-ride PR #120's `make rides`, at loads of 6 to 9). Each process is
already its own Godot with its own output file, so they could run at once. The longest, about 150 s, would set the
time, against 829 s. This is recommendation 1 of the coupling investigation of 2026-11-11 (the owner's thread),
and the biggest saving it found for the least work.

Run the eight `test_runs.gd` steps side by side in `make rides` and in the nightly gate, with their results and
logs exactly as they are now. Results don't depend on load: the gate runs at a fixed 60 fps, and `tools/ride_trace.sh`
has read byte-identical traces at loads of 3 and 27 (README, "What rode before a ride"). This task should show
that holds when the eight run together. Keep `survival`'s tick budget (task G5) out of that window: it measures
wall-clock time.

Two riders on one map share no file:
- each step writes `ride_test_out.json`, `ride_test_out_snowboard.json` or its own `--out` path;
- saves go through `Scratch.saves()`, one folder per process.

Check both, and give each step its own output if two would write the same file.

G8 asks for the whole gate side by side, plus faster rebuilds. This task is the ride steps' part of it, filed on
its own because `make rides` is now the slow part of a rider PR.

## Touches

`tools/validate.sh` (a way to start the ride steps together and wait for them, keeping each step's log, timeout,
script-error scan and baseline as they are), the Makefile's `rides` target, `docs/OVERNIGHT.md` if the nightly
gate's time changes, the README ("Running it"), `tasks/G8-faster-gates-and-rebuilds.md` (note the part done here).

## Done when

- [x] `make rides` runs the eight `test_runs.gd` steps at once; each still reports its own `PASS`/`FAIL` lines, its count against its baseline, and its own failure, and `--keep-going` and `--only` still work for each.
- [x] Before and after on the same commit: `make rides`'s elapsed time, in the README, with the load.
- [x] Each step's results file (`ride_test_out*.json`) is the same, run alone and run with the other seven, compared with `tools/ride_compare.py`, and `tools/ride_trace.sh diff` reads one map's traces the same both ways.
- [x] `tools/validate.sh` passes, and `tools/test_tools.sh` covers the new way of starting steps.

## Comments

### 2026-11-11

Filed from the coupling investigation at the owner's request, first of four, with I9, I10 and I11.

Closed by its PR. The first ride step a run reaches starts every ride step the run takes, `RIDE_JOBS` at once
(default 8), and waits for them all; each step reports in its place from its own log, and `--list`, `--only`,
`--from` and `--keep-going` are as they were (`--list` prints the same steps in every mode). Checks, all on this branch:
- `make rides`' eleven steps on the same commit: 1,017 s one after another (the rides 873 s, loads 9 to 21), 390 s
  side by side (the rides about 250 s, loads 13 to 18).
- `tools/ride_compare.py` on the eight results files, alone against together: every run the same, 0 moved; the
  only field that differs is `wall_s`.
- `tools/ride_trace.sh diff` on the city's traces, ridden alone and with all eight together: same, 21 runs on each plank.
- `tools/test_tools.sh` gains cases for the side-by-side start (two 2 s rides finish in under 4 s; with
  `RIDE_JOBS=1` the case fails), serial `RIDE_JOBS=1`, a failing ride step, and `--from`. All pass.
- `tools/validate.sh`: `validate: ok (all)` in 1,482 s.
