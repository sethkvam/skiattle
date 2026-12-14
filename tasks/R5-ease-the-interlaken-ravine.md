# R5: Ease the Interlaken ravine's falls

State: closed
Lane: City map
Needs: R4
Branch: night/R5-ease-the-interlaken-ravine

## Task

R4's Interlaken ravine run ships with falls: on skis at 475 m and 543 m in sequence and at 409 m and 529 m ridden alone,
on the board three more, where the footway drops 30–50° at the map's 3× relief onto benches of 2–16°, with one terrain
hit of 4.8–5.0 m/s against the ride test's limit of 8 and up to 6.3 m off the line against its 12. Every order passes today, but
the run's falls move with what rode before it, the same kind of risk as Northway Bowl on the board. R4's review asked for
this as a task rather than a footnote in the falls table.

Ease the two pitches by the way F1 graded James Street, or move the line, and say which and why. Whatever changes must stay
true to the ground the lidar shows there, and it re-rolls the rides after it in the sequence, so diff the traces.

## Touches

`pipeline/51_runs.py` (`RUNS`, a `grade`), and whatever it grooms in `50_export_engine.py`; the README's falls table.
The city's data needs its usual rebuild, so have the ride reviewer read it.

## Done when

- [x] The Interlaken ravine rides on skis and on the board with no fall, alone and in the gate's order, or the falls left are stated with the reason they stay.
- [x] Every other course's trace is unchanged, or each change is explained.

## Comments

### 2026-11-03

Filed from R4's review while integrating today's PRs (`integration-2026-11-03`).

### 2026-11-07: closed

Graded, not moved (`9b5df92`, `57e6341`, `80b58be`; README, Vertical exaggeration). The falls weren't the lidar's: the
3,587 ground returns within 2 m of the line sit a median 0.09 m from the DEM, and under each fall `groom`'s levelling
across the line had left a shelf or a step, 0.27-1.55 m (true). Four `"grade"` stretches in `51_runs.py` replace them:
three on the spur's footway, within 0.11-0.20 m of the returns (median), and one over the steps to East Interlaken
Boulevard at 48 deg at 3x, which stands up to 0.9 m over the returns at the foot so that no triangle passes the
rider's 55 deg floor. Moving the line was tried and doesn't help: every way down from the spur to the boulevard
crosses the footway's terrace and the 45-60 deg bank below it, or rides 90 m of level boulevard.

The checks, on this worktree's data rebuilt with `50, 51, 50, 51`, import and the scene (491-678 s a rebuild):
- Box 1: no fall on either profile, alone and in the gate's order. `test_runs.gd` in the city's sequence: skis 59.02 s
  (67.23 s, 2 falls), the board 59.80 s (70.72 s, 2 falls), no hit, at most 2.5 and 3.2 m off the line;
  `tools/ride_order.sh`: 12 of 12 orders the same as alone, the ravine with 0 falls in each.
- Box 2: `tools/ride_trace.sh diff` against main's data: 14 of 15 city courses alike on every tick on skis and on the
  board, 15 of 15 on the snowskate (its ravine ride leaves the course at 251 m, above the grades). 218 vertices moved,
  all within 6 m of this line.
- The ride review ran (`ride-reviewer`): nothing blocks; its findings are answered in the PR.
- The gate: `tools/validate.sh --only` the 46 steps `tools/gate_steps.py` names, `validate: partial` with 46 steps
  passed in 1,863 s at a load of 5-11.

The ride is clean on a narrow margin: both riders land hard on the terrace at 516 m, the board at 2.90 m EFH against
the 3.0 m that is a crash, and that landing is what slows them to 5.7 m/s for the steps. A change that brings them to
the terrace faster (the rider, the autopilot, a profile, or F3's fix to `groom`) can send them off its edge onto the
boulevard again: with the steps graded and the pitch above not, the skier landed there at 9.3 m EFH with an 8.04 m/s
hit and failed the ride test. Task F3 takes `groom`'s other 23 shelves on 6 runs.
