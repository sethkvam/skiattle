# T5: The board's Colman Pool margin

State: closed
Lane: Rider
Needs: T4
Branch: night/T5-the-board-s-colman-pool-margin

## Task

The board skims Colman Pool on High Point to the Fauntleroy ferry with tenths of a metre per second to spare. #65's review asked for a
margin, so that a change to what rides before High Point can't flip the skim and fail the gate.

The figures: below 6 m/s the skier sinks (README, Playing; `profile.v_plane` per rider). One contact at the pool's rim, at 3,343 m,
costs 0.5–1 m/s in a tick in some rides and under 0.1 in others (README, known limits). The board comes off the pool at about 6 m/s and
the skis at 7. In the orders that failed it sank at 3,367 m and 3,380 m (#65's review) and at 3,379 m on Windows, leaving at 5.6 m/s
against 6.3 (#72).

T4 comes first so that the margin is measured on rides that no longer depend on their order. If T4 leaves High Point the same in every
order, this may need less than the review expected, and the PR says so.

Choose how: more speed into the pool in the autopilot's plan on the board, or easing the rim contact at 3,343 m in the data. Say which
and why. `v_plane` is a cited figure and stays. The rim is the lidar's, so anything that eases it stays true to the ground, as R5 asks of
Interlaken.

## Touches

`scripts/autopilot.gd` (the speed into the pool) or `pipeline/51_runs.py` and what it grooms, `tools/test_runs.gd` (printing the margin),
the README's known limit. Either means a ride review (`AGENTS.md`).

## Done when

- [x] High Point on the board finishes alone and after each of the other 14 city courses, 15 rides, each printing its speed leaving the pool and `v_plane`.
- [x] In all 15 it leaves the pool at least 1 m/s over `v_plane`. 1 m/s is this task's figure, the most the rim contact was seen to cost; a different one needs its reason in the PR.
- [x] `v_plane` is unchanged, skis still skim the pool, and `tools/ride_trace.sh diff` shows every other ride unchanged or explained.
- [x] The README's known limit is replaced with the measured margin, and `tools/validate.sh` passes.
- [x] The `ride-reviewer` read it and the PR answers each finding.

## Comments

### 2026-11-03

Filed from #65's review. The Windows figures are from #72, which isn't merged yet.

### 2026-11-07: closed

Closed by `c481b29` (the skim print in `test_runs.gd`, and a first rule), `d75da57` (the rule that stayed, `ride_compare.py`) and
`9353b9d` (the run-in's crash limit kept to the crash). After T4 the ride missed the rim, so the margin came from the plan, not the
data: 80 m before the water the autopilot braked from 17.8 to 16.6 m/s for a 2 m step at 3,266 m its flights land off at 2.84 m
EFH from 17 m/s, though the board rides down it on the snow. On the run-in it now takes a lip as fast as lands short of a crash
(3 m), with its brake 1 m/s over that, not 1.5. High Point on the board, alone and after each of the other 14 city courses, meets
Colman Pool at 12.46 m/s and leaves at 8.43, 3.13 m/s over its 5.3 m/s `v_plane`, in all 15 (0.61 before); the skis 14.01 to 9.96,
3.96 over their 6. `v_plane` is unchanged. `tools/ride_trace.sh record` on `a584c22` and on `9353b9d`, then `diff`: 820 of 822 rides
on four maps and three profiles the same byte for byte; High Point on skis and on the board part from the run-in. The gate
`tools/gate_steps.py` names, 46 steps on `9353b9d`, ended `validate: partial, not the gate: 46 steps passed in 1920 s`. The
`ride-reviewer` read the branch three times. Its first rule's high finding (a snap rule the bluff's knee at 3,237 m disproves)
replaced that rule, and the PR answers each finding.
