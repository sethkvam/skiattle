# K4: Crystal from its own point cloud

State: open
Status: ready-for-agent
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

- [ ] Crystal's ground comes from returns over its runs, and matches USGS's DEM of the same flight to a median ≤ 0.1 m, or the difference from another flight's DEM is explained.
- [ ] Its trees come from the lidar canopy, with a count and height check against the canopy map they replace.
- [ ] `r60_verify` passes Crystal's elevations as on `main` and its vertical, and Crystal rides 139/139.
- [ ] The README lists each source tried with its URL, answer and time.

## Comments

### 2026-10-23

Taken by a delegated agent of the owner's Main thread, after K5 on `build-k5`.
