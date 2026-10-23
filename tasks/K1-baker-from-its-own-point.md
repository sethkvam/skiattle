# K1: Baker from its own point cloud

State: open
Status: ready-for-agent
Lane: Baker
Needs: -
Branch: -

## Task

*Owner: Baker first.* Baker's ground is USGS's gridded 1 m DEM, and its trees come from
the Meta/WRI canopy map, because the point-cloud download failed (USGS rockyweb HTTP
429, WA DNR HTTP 403). Find a source for the Western North 2016 QL1 points that works:
the USGS Entwine bucket, OpenTopography, or rockyweb with backoff. Then rebuild Baker
the way Stevens was built: class-2 ground and first returns, and trees from the lidar
canopy instead of imagery. If no source works, document each attempt and its response,
and stop there.

## Touches

`r20_lidar.py`, `r30_trees.py` (Baker path), `resort_spec.json` sources.

## Done when

- [ ] Baker's streamed ground matches USGS's 1 m DEM to a median ≤ 0.1 m.
- [ ] Its trees come from the CHM, with a count and height check against the canopy map they replace.
- [ ] `r60_verify` still passes Baker's elevation and vertical checks, and its ride test stays at least 37/38.

## Comments
