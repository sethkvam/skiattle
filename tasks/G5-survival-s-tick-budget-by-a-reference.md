# G5: Survival's tick budget by a reference workload

State: closed
Lane: Tools
Needs: -
Branch: night/G5-survival-s-tick-budget-by-a-reference

## Task

`test_survival.gd`'s `_budget` (line 890) times `Survival.Run.tick` by the wall clock and fails when the mean or the 99th percentile passes
`BUDGET_MS`, 2.0 of the 16.7 ms a tick has at 60 fps (Z1). So it fails from load alone: today it failed gates at no fault of the PR under test.
#62's and #55's reviews found survival the only failure, #63's gate stopped there, and #62's notes that the tick it times holds none of that PR's code.

The figures. Quiet: 1.045 and 0.754 ms at the 99th percentile in #73's strict gate; 1.680 and 1.218 in #68's. Windows on a quiet machine, 1.47.
Under load: 3.195 at load 30 (W1), 6.578 and 6.878 at load 77 (#68), and the highest p99 in today's `survival.log` files still on disk is
58.5 ms. The "31 ms" in the brief for this task is 30.75 ms, a single worst tick in one of those logs at a p99 of 8.2; the same logs hold a worst tick of
212 ms. The logs don't record the load.

Time a fixed reference workload in the same run and scale by it, so load cancels and a real slowdown still fails.

**What the logs say about the design.** Load moves the mean far less than the tail: from about 0.2 ms to 0.6–4 ms against 1 ms to 8–58 ms at the
99th percentile. So load shows up as rare long ticks, inferred to be the process being preempted. A reference timed as one block won't see those,
and a scale from it won't cancel them. A sketch, for the worker to improve:

- A reference of about one tick's length that doesn't change when survival does: array and vector work and `terrain.data.get_height`, as a tick does.
- Run it alternating with the tick, tick by tick, and compare the same statistic of each.
- `scaled = tick × min(1, reference_quiet / reference_now)`, with `reference_quiet` a recorded constant from a quiet run, cited in a comment. Check `scaled` against 2 ms.
- **Keep the 2 ms honest:** when the reference reads within about 25 % of `reference_quiet`, the machine is quiet, so the unscaled figure must pass too.
- Print the raw figure, the reference, the scale and the result.

If the percentiles won't cancel, try a median or a trimmed mean and say what the test gave up. The budget has never been a measure of a display's frame
(`_budget` runs headless in a loop the test drives), and it stays what it is.

**The 600 s limit.** `validate.sh:128` gives survival 600 s. It ran past that at load 83 and load 77 (#63, #68), against 205–246 s on a quiet machine, so it is the same
kind of wall-clock failure. The limit's job is catching a tool script that throws and never exits (`AGENTS.md`), so a longer limit keeps that job: `rivals` has 1,500 s. Raise it,
or say why not. Name it in the PR so the owner sees it.

## Touches

`game/tools/test_survival.gd`, `tools/validate.sh` (the one limit), the README's Verification row for survival. No rider code, so no ride moves.

## Done when

- [x] On a quiet machine the unscaled 99th percentile is printed and checked against 2.0 ms, and reads as today's quiet gates do (about 0.7–1.7 ms).
- [x] With busy processes running at twice the core count, the budget passes three runs in three, printing a scale well under 1. The PR gives the load and the times.
- [x] **A deliberate slowdown still fails.** A test-only flag adds a busy wait inside the timed tick, not the reference, enough to pass 2 ms on a quiet machine. The budget fails on a quiet machine and under the same load as above. Under load is the case that matters: it shows the scale can't hide a real slowdown.
- [x] Survival finishes inside its limit under that load, or the PR says what the limit became and why.
- [x] `tools/validate.sh` passes, on a machine with no other work running.

## Comments

### 2026-11-03

Filed from today's gates (#73's Risk section; #55's, #62's, #63's and #68's reviews). This task's checks need the machine to itself for their quiet half: don't run them beside a strict gate.

### 2026-11-06

Closed by the PR from `night/G5-survival-s-tick-budget-by-a-reference` (66fe08c, 7d5a4f9, 4e64adf, 2de0cfc).
The sketch above was tested on per-tick CSVs quiet and beside 24 busy processes, and refined. Scaling by the
reference's 99th percentile hid a 1.5 ms slowdown (scale 0.01), and medians let it through at 1.70 ms. What
shipped: three passes of the same run, one after another, each tick keeping its least time, scaled tick by
tick by the reference timed after it, never up. On a quiet machine the unscaled figures must pass too, and a
run with 3 ms more work in each timed tick must fail. Each box, on the final code:

1. Quiet, in the gate and alone (load 3.7 to 6.8): one pass reads 1.02 to 1.07 ms at the 99th percentile at
   rest, and the least of three 1.01 to 1.06, checked against 2 ms because the reference read quiet.
2. Beside 24 busy processes on 12 cores (load 34 to 55), three runs in three passed: one pass 15 to 26 ms,
   the least of three 1.09 to 1.13, scaled 1.02 to 1.03. The scale prints as the reference against quiet,
   its 99th percentile at 2.4 of quiet in three of the six readings and 1.1 in the others. Most of the load
   comes out in the least of three passes, not in a scale well under 1.
3. The slowdown is built in and runs every time: 90 more hash builds in each timed tick (the ride review's
   first finding took it from 45). It fails quiet, at 4.03 to 4.12 ms, and beside the load, at 15 to 21 ms.
   Quiet, about 1 ms more on every tick reaches the budget.
4. Survival took 621 s beside that load, past the old 600 s limit, and the limit is now 1,500 s, as rivals.
5. `tools/validate.sh`: `validate: ok (all) in 1786 s`, alone, at 4e64adf (load 4.3 to 10.1). The commits
   after it change only comments and docs.
