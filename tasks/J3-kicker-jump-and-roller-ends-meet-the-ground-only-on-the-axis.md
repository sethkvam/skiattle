# J3: Kicker, jump and roller ends meet the ground only on the axis

State: open
Status: needs-triage
Lane: City map
Needs: J2
Branch: -

## Task

Filed by J2 on 2026-12-21. J2 laid the four berms' ends on the ground across their whole width. The other features have
the same fault: each ends in a level top at the height of the ground on its axis, on ground that isn't level across.
Measured in `pipeline/features.py`'s own ground every 0.5 m across each end, the furthest the top stands over the ground
and under it:

| Feature | Start, over / under | End, over / under |
|---|---|---|
| Kinnear kicker 1 (8 m wide) | 0.41 / 0.14 m | 0.36 / 0.29 m |
| Kinnear kicker 2 | 0.43 / 0.17 m | 0.33 / 0.09 m |
| Kinnear kicker 3 | 0.39 / 0.20 m | 0.34 / 0.06 m |
| Admiral jump 1 (10 m wide) | 0.41 / 0.02 m | 0.40 / 0.01 m |
| Admiral jump 2 | 0.26 / 0.04 m | 0.18 / 0.04 m |
| Admiral rollers | 0.65 / 0.02 m | 0.44 / 0.16 m |

The worst is at a side edge, 3.5–5 m off the line. No fall there is known: the cross's 15 rivals and the autopilot hit no
wall in `test_events.gd`. A player who comes in wide meets the edge as a step.

`features.json`'s `camber` (J2) already holds a cross-section and `scripts/features.gd` sweeps one on any feature, so this
is the pipeline's part: ease the street's section in over the toe and the foot, 0 on the axis and by the lip, so the
takeoff and the landing's EFH stay as designed. The box's level start (1 m wide, within 0.09 m) and its drop at the end are
as designed.

## Touches

`pipeline/features.py` (`tabletop()`, `rollers()`), `game/tools/test_features.gd` (the ends' check, on the berms alone
since J2), and a rebuild of the city's features (`make city FROM=features`).

## Done when

- [ ] Every kicker's, jump's and the rollers' two ends are within `ENDS_M` of the ground every 0.5 m across their width
      (`test_features.gd`).
- [ ] The three event courses still pass in `tools/validate.sh --only city_runs_ski,city_runs_snowboard`, and `test_events.gd`
      passes.

## Comments
