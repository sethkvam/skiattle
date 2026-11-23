# G8: Faster gates and rebuilds

State: closed
Status: wontfix
Lane: Tools
Needs: -
Branch: -

## Task

On 2026-11-03 fourteen workers shared one Mac, and the gate and the data became the bottleneck. A strict
`tools/validate.sh` took 1,258 s on `main` before #73 and 1,783 s after it, one step at a time, and it needs
the machine to itself. Each merge that moves an input means a rebuild in every checkout, and each worktree that
rebuilds its data costs disk: the Mac fell to 19 GB free that day.

Other tasks cover the rest of that day's trouble: G3's `--keep-going`, `--from` and `--only` finish a gate after a
failure, G5 takes load out of survival's tick budget, G6 says when the main checkout needs a rebuild, and S9
retries a failed read of the lidar tiles. This task is what's left, the raw time:

- Run the gate's steps side by side where they share no files and hold no wall-clock budget, without a lower bar.
- Fetch tiles in parallel in the three of S8's finder rules that read them one at a time. S8's review puts a clean
  rebuild at about 20 minutes.

## Touches

`tools/validate.sh`, `pipeline/56_street_spots.py`.

## Done when

- [ ] The gate's elapsed time, before and after on a quiet machine, is in the README, with every check it ran before still running.
- [ ] Two gates' worth of parallel steps can't fail each other: a step's files are its own, as P1's `Scratch.saves()` made them.
- [ ] A clean run of `56_street_spots.py`, before and after, is in the README, with identical output.

## Comments

### 2026-11-03

The owner marked this one to consider. `needs-triage` keeps it off the dispatcher's list until they choose.
Filed as G3 in #75, which collided with the G3 that merged the same evening, so it is renumbered here and cut
down to what G3, G5, G6 and S9 don't cover.

### 2026-11-11

The ride steps' part of the first bullet is G10 now: `make rides`, which every change that can move a ride runs
since #118, spends 829 of its 985 s on eight `test_runs.gd` steps that could run at once. This task keeps the rest
of the gate and the tile fetches. G10 has since put the eight side by side: the whole gate went from 1,987 s to
1,482 s, and `make rides` from 1,017 s to 390 s.

### 2026-11-23

Closed by the owner as wontfix. Since 2026-11-11 the whole gate runs once a night on `main` with nobody waiting on it,
and a PR runs `tools/validate.sh quick` and its own steps, so the gate's raw time no longer holds anyone up. G10 took
the large share (above). Running more steps side by side would put the steps with wall-clock budgets at risk to save
minutes at night, and the tile fetches matter only on a clean rebuild of `56_street_spots.py`. File a new task if a
rebuild's time starts to hurt.
