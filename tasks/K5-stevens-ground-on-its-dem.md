# K5: Stevens' ground on its DEM's frame

State: open
Status: ready-for-agent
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

- [ ] The best shift between Stevens' ground and USGS's 1 m DEM of the flight is within 0.25 m of (0, 0) on the three check tiles and over the whole overlap, with median ≤ 0.1 m and MAD reported before and after.
- [ ] The difference along the line where the ground switches from returns to the DEM is reported before and after.
- [ ] The trees move with the ground.
- [ ] Stevens rides 75/75, and `r60_verify` is as on `main`.
- [ ] Seattle's offset, if any, is reported as a finding for a City map task.

## Comments

### 2026-10-23

Taken by a delegated agent of the owner's Main thread, with K4 after it on `build-k4`.
