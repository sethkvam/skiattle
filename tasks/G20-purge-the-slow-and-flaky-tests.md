# G20: Purge the slow, flaky and redundant tests

State: open
Status: ready-for-agent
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

- [ ] The full suite has run 10 times on `main`, with each step's time and failures recorded
- [ ] `docs/GOOD_TESTS.md` names each test that caught a real mistake, and none of them was cut
- [ ] Each cut check either can't fail or is covered by another check in the gate
- [ ] The steps that failed whatever the change pass on the desktop: `tools` and `bus`
- [ ] The full suite's wall time is lower than on `main`, on the same machine
- [ ] `tools/validate.sh quick` passes

## Comments
