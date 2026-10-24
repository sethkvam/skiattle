# K7: All 44 of Baker's tiles, from Planetary Computer

State: open
Status: ready-for-agent
Lane: Baker
Needs: K1
Branch: build-k7

## Task

*From K1.* Baker is built from the Western North 2016 QL1 flight's LAZ tiles, downloaded
from USGS rockyweb at about 96 KiB/s per connection: the 35 tiles within 600 m of a run or
lift took 5 h (6.1 GB). Past them the ground is USGS's 1 m DEM of the flight and the
trees come from the Meta/WRI canopy map. Microsoft Planetary Computer's `3dep-lidar-copc`
collection has all 44 tiles over Baker as COPC, behind a SAS token from its anonymous
token service (the owner approved its use on 2026-10-23). Check that its points are
rockyweb's, read all 44 tiles from it through the same per-tile gridding, and rebuild
Baker, so a rebuild from nothing takes minutes. Keep rockyweb as a fallback or say why
not. Never write a token into the repo or a log.

## Touches

`r20_lidar.py` (the LAZ path), `resorts.py` (Baker's lidar spec), the README's Baker
sections.

## Done when

- [ ] Baker's ground from returns covers every part of the AOI the flight covers, and matches USGS's 1 m DEM of the flight to a median ≤ 0.1 m.
- [ ] The 35 tiles K1 built from rockyweb grid the same from Planetary Computer, cell by cell, or each difference is explained.
- [ ] Trees come from the lidar canopy over all 44 tiles, with K1's count and height check against the canopy map.
- [ ] `r60_verify` passes Baker's four elevations and its vertical, and Baker rides 38/38.
- [ ] The time for `r20_lidar.py baker` from an empty `raw/` is reported.

## Comments

### 2026-10-23

Taken by a delegated agent of the owner's Main thread, with K6 after it on `build-k6`.
The owner asked for K4–K7 on one night, so the Baker lane runs two agents, two tasks
each in order (K7 then K6, K5 then K4).
