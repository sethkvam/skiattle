# I17: The snowskate's turns planned at all of its edge

State: closed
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

- [x] `test_contracts.gd`'s `turn R 60 m` holds on the snowskate, and its `KNOWN` entry is gone.
- [x] `tools/ride_trace.sh diff` shows the skis' and the board's traced rides unchanged.

## Comments

### 2026-11-11

Filed by I9.

### 2026-12-08

Closed by `3b547b2` (`Autopilot.EDGE_SHARE`, 0.8: the autopilot plans a turn at the lesser of `a_lat` and 0.8 of what the
plank's edges hold; the `KNOWN` entry gone), `a71cb74`, `7bd7e2e` and `699d429` (the README, the comment's limits and
I23 filed). The share is from a sweep of `test_contracts.gd`'s 60 m turn on the snowskate: widest outside the line
1.45 m at all of the hold, 1.07 at 0.99, 0.44 at 0.95, 0.26 at 0.9, 0.22 at 0.8, 0.17 at 0.7; and on a plane falling 2°
to the turn's outside where it enters, 0.21 m with no slide at 0.8 against 0.46 m and a slide at 0.9. `rivals.gd` has
no copy of the rule since I10, so its table follows (`Bot.plan` against `allowed()`: 0.000 m/s apart).

Checks: `test_contracts.gd`, 111 claims, 105 hold, 6 known, 0 fail (the snowskate's `turn R 60 m` +0.22 m outside at
12.8 m/s, margin +0.78 m; `R 20 m` −0.03 m). `tools/ride_trace.sh diff` of the skis' and the board's traces before and
after: all 8 the same, byte for byte (city 21, Baker 45, Stevens 75, Crystal 139 runs each). `tools/validate.sh quick`
ok in 119 s; `make rides` ok in 537 s, every area at its baseline on both, every order the same. The ride review found
no gated ride moved; its main finding, that `drive()` brakes only from `BRAKE_SLACK` over the plan so that down a slope
the snowskate still comes into tight turns over its share (2.30 m outside a 20 m turn at the foot of an 8° ramp,
5.43 m before), is task I23. On the snowskate, outside the gate, the city's runs pass 10 of 21, against 8 before.
