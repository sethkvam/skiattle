# J2: A berm's ends meet the ground only on its axis

State: closed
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

- [x] Every berm's two ends are within `ENDS_M` of the ground every 0.5 m across their width (`test_features.gd`).
- [x] `test_events.gd`'s cross qualification has no rival fall at a berm's end, and `tools/validate.sh` passes.

## Comments

### 2026-12-21

Done in 65ad57d (`berm()`'s `camber`, its sweep in `scripts/features.gd`, the ends' check and J3) and 7141100 (the README).

- **Box 1.** Every end is within 0.13 m of the ground, probed every 0.1 m across. The new check fails all four berms on the
  old scene, at up to 1.22 m (berm 3's end), and passes the other eight features there.
- **Box 2.** No rival falls anywhere in the qualification: 15 of 15 finish with no fall and no wall hit, each sooner than
  before (Theo 108.0 s, Otis 108.5 s). They had stopped falling at berm 2 with T8, so this takes the cause away.
- **The gate**, as `AGENTS.md` has it for a change that moves a ride, not the nightly's full run: `make rides` (`RIDE_JOBS=3`),
  `validate: ok (quick) in 140 s` and `validate: partial: 11 steps passed in 981 s`, with 45/45, 75/75 and 139/139 on skis and
  the board. Then the steps that read the features: `validate: partial: 6 steps passed in 124 s` and `validate: partial: 5
  steps passed in 869 s`.
- **What moved.** 19 of the city's 21 rides are the same on skis and on the board. Admiral Way's two courses part from their
  old rides at berm 1. The other features and Baker's banked slalom are built the same to the bit.
- **Beyond Touches.** `scripts/features.gd`: a flat bank can't meet the limit, because the street's section bends. It is hashed
  into the ski areas' scenes too, so the main checkout needs `make city FROM=features` and `make resort-scenes` after the merge.

Left for others: J3, the kickers', jumps' and rollers' ends.
