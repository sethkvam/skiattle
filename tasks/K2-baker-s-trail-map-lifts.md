# K2: Baker's trail map, lifts and lodges

State: closed
Lane: Baker
Needs: K1
Branch: build-k2

## Task

Twelve of Baker's 37 trail-map runs aren't found by name in OSM. Several are naming
splits (Upper and Lower Easy Money vs OSM's Easy Money, Honkers, Mitzi's Mother);
match those with an alias table. The rest (Bobcat, Roly Poly, 8 to 5, the cat tracks)
need lines: trace them from the trail map against the lidar's groomed surface, and mark
them as traced. Give Baker's lifts chairs on the haul rope at the published spacing.
Model the Heather Meadows and White Salmon lodges from the lidar and photos, not as
plain blocks.

## Done when

- [x] At least 33/37 trail-map runs are found, and each remaining miss is explained.
- [x] Baker rides 38/38 (or more with the traced runs).
- [x] The lodges pass `64_verify_models`-style ray checks against the lidar.

## Comments

### 2026-11-01

Closed on `build-k2`: ca79e3a and 937f14e, merged with `main` at 33d6acc (T2). `r60_verify`: 37/37 trail-map
runs on the map, none missing (25 by name, 6 by alias, 3 from OSM ways, 3 traced). Baker rides 44/44 on skis and on
the board, with 5 falls on 4 runs and 5 on 3, none on the new runs, and its other 38 lines don't move; its baseline
goes to 44. `r62_verify_lodges.py`: both lodges pass on the full-density returns (median |dz| 0.043 and 0.064 m) and
fail on the 1 m grid, the fallback `64_verify_models.py` uses. `tools/validate.sh`: ok (all) in 1109 s.

No source publishes Baker's chair spacing, so it is worked out from capacity and speed (README, Baker's lifts). The
first gate run failed `test_events.gd` on the career file; it passed alone and in two full gates with a private
`TMPDIR` (see the PR). Nobody has looked at the lodges or chairs in the engine: `capture_resorts.gd` needs a display.
