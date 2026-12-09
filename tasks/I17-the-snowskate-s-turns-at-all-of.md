# I17: The snowskate's turns planned at all of its edge

State: open
Status: blocked
Lane: Rider
Needs: I9
Branch: night/I17-the-snowskate-s-turns-at-all-of

## Task

Filed from I9's contract test (`game/tools/test_contracts.gd`, claim 3, on 2026-11-11). `allowed()` plans a turn at
the lesser of `a_lat` (6 m/s²) and what the edges hold, `edge_hold`·g·cos θ. Skis and the board hold far more, so they
turn at 6 m/s² and keep within 0.25 m of the line in a 20 m and a 60 m turn. The snowskate's edges hold 3.43 m/s², so it
is planned at all of that, with nothing to spare for the steering's lag. In a 60 m turn at 14.4 m/s it runs 1.45 m
outside the line, with no slide recorded; in a 20 m turn at 8.3 m/s, 0.28 m. The test allows 1 m outside.

Plan the snowskate's turns inside its edges, by a share of `edge_hold` that leaves the steering room. The gate rides
no runs on the snowskate, so this moves no traced ride.

## Touches

`game/scripts/autopilot.gd` (and `rivals.gd`'s copy of the turn rule, unless I10 has made them one),
`game/tools/test_contracts.gd` (its `KNOWN` entry for I17).

## Done when

- [ ] `test_contracts.gd`'s `turn R 60 m` holds on the snowskate, and its `KNOWN` entry is gone.
- [ ] `tools/ride_trace.sh diff` shows the skis' and the board's traced rides unchanged.

## Comments

### 2026-11-11

Filed by I9.
