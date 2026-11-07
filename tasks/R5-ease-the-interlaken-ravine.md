# R5: Ease the Interlaken ravine's falls

State: open
Status: ready-for-agent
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

- [ ] The Interlaken ravine rides on skis and on the board with no fall, alone and in the gate's order, or the falls left are stated with the reason they stay.
- [ ] Every other course's trace is unchanged, or each change is explained.

## Comments

### 2026-11-03

Filed from R4's review while integrating today's PRs (`integration-2026-11-03`).
