# K5: Stevens' ground on its DEM's frame

State: closed
Lane: Baker
Needs: -
Branch: build-k5

## Task

*From K1.* Stevens' streamed ground sits 1.0–1.25 m east and 0.5–0.75 m south of USGS's
1 m DEM of the same flight (three 1 km tiles: MAD 0.12–0.42 m as it is, 0.03–0.09 m
shifted), and half its map's ground comes from that DEM, so the two grids meet about
1.2 m apart. Stevens streams `WA_CentralWildfire_1_D22` from the USGS Entwine bucket in
EPSG:3857, while the map takes NAD83 as WGS 84 as USGS's DEMs do. Find the cause, and
put the returns on the DEM's frame with a stated PROJ transformation rather than a
fitted constant. Measure whether Seattle's King County Entwine ground sits off the same
way, without rebuilding the city.

## Touches

`r20_lidar.py` (the Entwine path), `resorts.py` (Stevens' lidar spec), the README's known
limits.

## Done when

- [x] The best shift between Stevens' ground and USGS's 1 m DEM of the flight is within 0.25 m of (0, 0) on the three check tiles and over the whole overlap, with median ≤ 0.1 m and MAD reported before and after.
- [x] The difference along the line where the ground switches from returns to the DEM is reported before and after.
- [x] The trees move with the ground.
- [x] Stevens rides 75/75, and `r60_verify` is as on `main`.
- [x] Seattle's offset, if any, is reported as a finding for a City map task.

## Comments

### 2026-10-23

Taken by a delegated agent of the owner's Main thread, with K4 after it on `build-k4`.

### 2026-10-24

Closed on `build-k5`: 14b36c0, merged with `main` at b60eb07, by the Main thread. Stevens
and Baker rebuilt from cached tiles in a fresh worktree: Stevens' ground against the
flight's 1 m DEM has a best shift of (−0.05, −0.05) m, median −0.004 m and MAD 0.074 m
over 20.6 M cells (the three check tiles' shifts are the agent's, in the README); the step
where it switches to a DEM falls from a MAD of 0.99 m to 0.10 m. 212,096 trees. The
feather also takes Baker's step from 1.92 m to 0.19 m (MAD); Baker has 186,094 trees.
`tools/validate.sh`: ok (all) in 412 s, Stevens 75/75 with 3 falls on 2 runs, Baker 38/38
with 6. `r60_verify`: Stevens as on `main`; Baker's White Salmon base and vertical move
0.1 m and still pass.
