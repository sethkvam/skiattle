# G3: Faster gates and rebuilds, and a tick budget that survives load

State: open
Status: needs-triage
Lane: City map
Needs: -
Branch: -

## Task

On 2026-11-03 fourteen workers shared one Mac, and the gate and the data became the bottleneck:

- **Gate time.** A strict `tools/validate.sh` took 1,258 s on `main` before #73 and 1,783 s after it, one step at a
  time, and it needs the machine to itself. At a load of 30–80 a gate took 30 minutes and could not pass.
- **A wall-clock check in the gate.** `test_survival.gd`'s `_budget` holds a tick to 2 ms at the 99th percentile
  in real time. S8's review measured 6.6 ms at load 77, 1.72 ms at load 26 and 1.68 ms at load 6–10, so it fails on
  a busy machine with no bug. Survival also hit its 600 s limit under load. Workers ran later steps by hand and
  every PR owed a second, strict gate. Compare the tick with a reference workload timed in the same run, so load
  cancels out and a real slowdown still fails; don't raise the 2 ms.
- **Exit at the first failure.** `validate.sh` stops there, so a load failure at survival hides every later step.
  Consider running on and reporting all failures at the end, still exiting non-zero.
- **Rebuilds.** Three of S8's finder rules fetch tiles one at a time, which S8's review puts at about 20 minutes for
  a clean rebuild and fragile to a network error. Each merge that moves an input means a rebuild in every checkout.
  Each worktree that rebuilds its data also costs disk: the Mac fell to 19 GB free that day.

Split the gate's steps where they don't share files, without a lower bar. Don't parallelize checks that a
wall-clock budget depends on.

## Touches

`tools/validate.sh`, `game/tools/test_survival.gd`, `pipeline/56_street_spots.py`.

## Done when

- [ ] Survival's budget passes at a load of 30 on 12 cores and still fails on a deliberately slowed tick.
- [ ] The gate reports every failing step in one run and exits non-zero.
- [ ] The gate's elapsed time, before and after, is in the README, with every check it ran before still running.

## Comments

### 2026-11-03

The owner marked this one to consider. `needs-triage` keeps it off the dispatcher's list until they choose.
