# G20: Purge the slow, flaky and redundant tests

State: closed
Lane: Tools
Needs: -
Branch: chore/purge-slow-flaky-tests

## Task

The owner: "The tests in this repo are slow, flaky and full of junk. I want a purge." Measure the gate first, with the full
suite run 10 times to find the flakes. Name the tests that caught real mistakes in the last 30 days. Then mark every other
check keep, trim or delete, and remove what can't fail, what repeats another check, and what tests the engine. The gate's
wall time has to drop.

## Touches

`tools/gate.sh`, `tools/validate.sh`, `tools/tracker.sh`, `tools/test_tools.sh`, `tools/test_v3_compare.py`, `tools/ride_order.sh`, `tools/ride_compare.py`,
`tools/check_copies.py`, `pipeline/test_*.py`, `game/tools/test_*.gd`, `docs/GOOD_TESTS.md`, `docs/OVERNIGHT.md`, `README.md`, `AGENTS.md`

## Done when

- [x] The full suite has run 10 times on `main`, with each step's time and failures recorded
- [x] `docs/GOOD_TESTS.md` names each test that caught a real mistake, and none of them was cut
- [x] Each cut check either can't fail or is covered by another check in the gate
- [x] The steps that failed whatever the change pass on the desktop: `tools` and `bus`
- [x] The full suite's wall time is lower than on `main`, on the same machine
- [x] `tools/validate.sh quick` passes

## Comments

- 2026-12-25: closed by `160f2db`, `3243ff6`, `82f2a40` and `d0b4e80`. All runs on the Windows desktop, without `net` (10.8 GB).
  Ten full runs of `main` at 54cbd2c: 2,809 to 3,025 s, median 2,904 (the first, 3,921 s beside other work, isn't counted). Each failed.
  `tools` failed 10 of 10 (a clock in its ride test, a symlink Windows refuses, a path with backslashes) and `bus` 7 of 10 (it gave a
  failed load 10 frames), both whatever the change. `progression` and the restart that reads its files failed once, out of memory.
  `resort_events` and `resort_winter` failed 10 of 10 on this machine's partial Crystal data (N1), and `sound` 10 of 10 on a
  real fault on `main`: the settings screen is 1,041 px tall in a 960 px window since V19.
  This branch: 2,419, 2,267 and 2,176 s at `d0b4e80`, only those last three steps failing; `bus` and `tools` passed in all six
  runs of `tools/gate.sh`. `main` at 4f05be0, which this branch merges, took 2,958 s and failed seven steps, `sound` with a
  segmentation fault nobody has explained. All 560 rides are the same on both. `tools/validate.sh quick`: `validate: ok (quick)
  in 207 s`, against 632 s and two failed steps on `main`.
  The triage read 2,164 checks, nominated 92 and cut or trimmed about 65; the rest can fail and nothing else covers them.
