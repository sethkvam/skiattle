# K6: Rock faces among Baker's trees

State: closed
Lane: Baker
Needs: K7
Branch: build-k6

## Task

*From K1.* On ground steeper than 55° (5 m slope), which is 4.0 % of Baker's map, stand
9.4 % of its lidar trees (Stevens: 1.4 % of trees on 1.1 % of its map). At 41–54 % of
them the canopy map has nothing over 2 m within 3 m (8–11 % on gentler ground), so some
are probably rock faces: unclassified returns standing over a ground interpolated under
the cliff. Return counts don't separate them, and the flight has no vegetation class.
Weigh NAIP's near-infrared (NDVI at each tree top, from Planetary Computer's `naip`),
lidar intensity, the surface's shape, a ground that follows the cliff where class-2
points are sparse, and agreement with the canopy map. Build a labelled sample from NAIP
crops first (at least 150 tree tops on ground over 50°, and 50 on gentle ground), then
choose the rule, and apply it to Stevens too if it's general.

## Touches

`r30_trees.py`, `r20_lidar.py` (a writer, if the rule needs one), a sampling script, the
README's known limits.

## Done when

- [x] On the labelled sample, at least 90 % of what the rule removes is rock, and it removes at least half of the rock.
- [x] Trees on ground under 40° change by under 1 %.
- [x] Baker's share of trees on ground over 55° moves toward its share of the map, with both reported before and after.
- [x] Baker rides 38/38, and `r60_verify` is as on `main`.

## Comments

### 2026-10-23

Taken by a delegated agent of the owner's Main thread, on `build-k6` stacked on K7's
`build-k7`.

### 2026-10-25

Closed on `build-k6` by the Main thread, merged with `build-k7` (K5, K4, K7 and `main` with D1, and
K4's reroute that counts climbs). All three resorts rebuilt in one worktree: Baker's 44 tiles give
210,802 tops before the rule and 202,406 after (8,396 removed); trees on ground under 40° change by
0.61 % (155,871 to 154,920); Baker's share of trees on ground over 55° goes from 8.7 % to 6.2 %,
against 4.1 % of its map. The labelled-sample figures (92 % of what the rule removes is rock, 78 % of
the rock removed) are the agent's study (`r31_rock_faces.py`, README). `tools/validate.sh`: ok (all)
in 967 s; Baker 38/38 on skis and on the board, with the same falls as K7's build (the rule moves no
ride). `r60_verify`: all 211 verdicts as on `main`.
