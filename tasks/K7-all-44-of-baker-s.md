# K7: All 44 of Baker's tiles, from Planetary Computer

State: closed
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

- [x] Baker's ground from returns covers every part of the AOI the flight covers, and matches USGS's 1 m DEM of the flight to a median ≤ 0.1 m.
- [x] The 35 tiles K1 built from rockyweb grid the same from Planetary Computer, cell by cell, or each difference is explained.
- [x] Trees come from the lidar canopy over all 44 tiles, with K1's count and height check against the canopy map.
- [x] `r60_verify` passes Baker's four elevations and its vertical, and Baker rides 38/38.
- [x] The time for `r20_lidar.py baker` from an empty `raw/` is reported.

## Comments

### 2026-10-23

Taken by a delegated agent of the owner's Main thread, with K6 after it on `build-k6`.
The owner asked for K4–K7 on one night, so the Baker lane runs two agents, two tasks
each in order (K7 then K6, K5 then K4).

### 2026-10-24

Closed on `build-k7`: e54fede and bb54c1f, merged with `build-k4` (K5, K4, L1) at 3807140, by
the Main thread. Baker rebuilt in a fresh worktree from the 44 tiles' cached grids: 84.6 % of
its map is ground from returns; against the flight's 1 m DEM, median −0.002 m, MAD 0.067 m
over 35.5 M cells; 210,802 trees. The COPC-vs-rockyweb comparison and the 24.9 min build from
an empty `raw/` are the agent's (README, Baker's point cloud). `r60_verify`: Baker's four
elevations and vertical pass. `tools/validate.sh`: ok (all) in 422 s; Baker 38/38 with 8
falls on 4 runs.

### 2026-10-25

Merged with `main` at c1eb0d4 (D1, which rides every area on the snowboard too), a fix in
`r20_lidar.py` for runs of several resorts (`5b71d5a`), and K4's reroute that counts climbs
(c01b777). `tools/validate.sh`: ok (all) in 969 s; on all 44 tiles Baker rides 38/38 with 5
falls on 4 runs on skis and 5 on 3 on the board.
