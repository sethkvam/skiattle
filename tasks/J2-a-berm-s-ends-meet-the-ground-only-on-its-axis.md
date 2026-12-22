# J2: A berm's ends meet the ground only on its axis

State: open
Status: ready-for-agent
Lane: City map
Needs: J1
Branch: night/J2-a-berm-s-ends-meet-the-ground-only-on-its-axis

## Task

Filed by I18 on 2026-12-15, from `test_events.gd`'s Admiral Way cross. `pipeline/features.py`'s `berm()` eases its bank
in and out to 0° over `ramp` m at each end, so each end is a level top at the height of the ground on the berm's axis.
The street under it is cambered, so off the axis the end stands over the snow on one side. At `admiral_berm_2`'s start
(s 638.0 m on Admiral to Alki Beach), measured by rays straight down every 0.1 m against the event ground strip and the
berm, the top rises from the snow at the berm's edge by:

| Left of the line | 1.4 m | 1.8 m | 2.0 m | 2.4 m | 3.0 m | 3.6 m |
|---|---|---|---|---|---|---|
| Rise | 0.02 m | 0.08 m | 0.12 m | 0.19 m | 0.30 m | 0.39 m |

`test_features.gd` checks each end against the ground only on the axis (`ENDS_M`, 0.15 m), where it is 0.01 m.

Riders meet that edge in the cross's qualification. Theo and Otis share a line 1 m left of the course's
(`events.json`: line 1.0, side −1) and reach it 2.4 m left of the course's line at 19.8 m/s. On `main` they ride up it,
kicked 15 m/s upward in one frame by a contact whose normal is 51° from up, under the floor's 55°. Since I18 they
steer by the way the plank goes and meet it 0.15 m further left, where it is steeper than a floor: they hit it as a
wall at 16.4 m/s, fall, and finish in 121.2 and 121.6 s instead of 108.6 and 109.0. `test_events.gd` still passes:
a fall records no impact, so it isn't a wall hit. The README's "A fall can still meet a wall" names another: Wren lost
14 m/s on the end of the same berm in an earlier sweep.

Lay each berm's ends on the ground across their whole width, for example by blending the top into the ground's own
height across the ramp rather than into a level line at the axis's, and check the ends across the width.

## Touches

`pipeline/features.py` (`berm()`), `game/tools/test_features.gd` (the ends' check), and a rebuild of the city's
features (`make city FROM=` the features step) for the change to reach the scene.

## Done when

- [ ] Every berm's two ends are within `ENDS_M` of the ground every 0.5 m across their width (`test_features.gd`).
- [ ] `test_events.gd`'s cross qualification has no rival fall at a berm's end, and `tools/validate.sh` passes.

## Comments
