# K4: Crystal from its own point cloud

State: closed
Lane: Baker
Needs: K1
Branch: build-k4

## Task

*From K1.* Crystal's ground is USGS's gridded lidar DEMs (Pierce County's 2011 flight,
published only as a 1/9″ DEM, over the ski area), and its trees come from the Meta/WRI
canopy map. The Entwine copy of Eastern Cascades 2019 covers only the valley at the
map's east and south edges, and Planetary Computer has no COPC over Crystal. Try the WA
DNR lidar portal first (HTTP 200 on 2026-10-23, 403 before), then USGS's LPC listings
(the TNM Access API and the projects' `.vpc` indexes, read through K1's `laz` source
kind), then OpenTopography and NOAA Digital Coast. Take the newest snow-free flight over
the ski area, check its CRS against the map's frame as K1 did for Baker, and rebuild
Crystal from returns. If no source works, document each attempt and its answer, and
stop there.

## Touches

`r20_lidar.py`, `resorts.py` (Crystal's lidar spec), `r30_trees.py` (Crystal's path),
the README's ski-area sections.

## Done when

- [x] Crystal's ground comes from returns over its runs, and matches USGS's DEM of the same flight to a median ≤ 0.1 m, or the difference from another flight's DEM is explained.
- [x] Its trees come from the lidar canopy, with a count and height check against the canopy map they replace.
- [x] `r60_verify` passes Crystal's elevations as on `main` and its vertical, and Crystal rides 139/139.
- [x] The README lists each source tried with its URL, answer and time.

## Comments

### 2026-10-23

Taken by a delegated agent of the owner's Main thread, after K5 on `build-k5`.

### 2026-10-24

Closed on `build-k4`: 90b5fd9..92218a4, merged with `main` at e9b4417 (K5 and L1), by the
Main thread. All three resorts rebuilt from cached tiles in a fresh worktree. Crystal: 82.3 %
of its map is lidar ground (61.7 % returns); against USGS's DEMs of the flight, read back,
median 0.030 m, MAD 0.139 m over 35.4 M cells; 565,201 trees, checked against the canopy
map in the README. `r60_verify`: no pass or fail changes from `main`; Crystal's heights move
under 3 m. `tools/validate.sh`: ok (all) in 433 s; Crystal 139/139 with 3 falls on 2 runs,
Baker 38/38 with 8 on 4, Stevens 75/75 with 1. The shared edge fill brings Baker's and
Stevens' filled cells to a median 8.7 m and 2.4 m off USGS's 1″ DEM, from 34.0 m and 17.6 m.

### 2026-10-24, after D1

Merged with `main` at a948a46 (D1), the gate rides every ski area on the snowboard as well, and the
board failed Crystal's I-405 and Northway Bowl. On I-405 the reroute, which ignored height, had gone
down a hollow and 46 m up pitches of up to 32° to get round a few cells of road bank; the skis stepped
up them and the board stalled. Two ride reviews shaped the fix (`14cedad`, `5c62825`, then this one):
a 25° wall left Silver Basin no way round and let zigzags climb near 50°, a cost on every metre
climbed favoured long traverses, and a general end trim fired on trivia and rescued one run. In
`r40_runs.py` a step that climbs steeper than 10° (which the rider skates) now costs its whole rise at
50 m of open snow, ten times that on ground steeper than 25°, and a course the path search built ends
at the bottom of a final climb with a pitch over 25°: only Cowboy Cliffs. On that build every run rides
on both profiles at all three areas. The README's falls figures follow this build's gate in the next
commit.
