<img src="assets/icon.svg" width="64" height="64" alt="">

# Skiattle

Seattle built from survey data as the map for an SSX Tricky–style
ski/snowboard/splitboard game, running in Godot 4.7 with the Terrain3D C++
extension. See [docs/ENGINE_CHOICE.md](docs/ENGINE_CHOICE.md) for why Godot.

## What's in the map

| Layer | Source | How |
|---|---|---|
| Ground (1 m master, 2 m in engine) | King County 2021 lidar, streamed from the USGS 3DEP Entwine point tiles (31 billion points; about 2.1 billion used) | PDAL: IDW of class-2 ground returns per 1 km tile |
| Water depth | NOAA NCEI CUDEM 1/9″ topobathy (NAVD88) | GDAL warp; used only where lidar has no ground and the cell is water |
| Buildings (276k) | OpenStreetMap footprints | Heights from lidar (DSM p90 − DEM p2); stepped towers split into lidar tiers (LOD1.5) |
| Space Needle | Its own lidar returns | Lathe from the outer envelope of returns per metre of height |
| Bridges (969) | OSM `bridge=yes` ways | Deck height from lidar DSM along the centreline |
| Water levels | NOAA tide station 9447130 (Puget Sound MSL 1.31 m NAVD88); lidar water returns for lakes | Lakes above the Locks pooled at 5.63 m |
| Courses | Fall lines on the real terrain | Steepest descent from every summit, with buildings as walls |

Everything uses UTM 10N with NAVD88 metres.

**Vertical exaggeration is 3×, applied to terrain, water and bridges only.**
Buildings keep their true heights. At true scale the best runs average 4–8 %
grades. At 3× they average 7–14° with steepest 400 m pitches of 24–27°.

| Course (top 6 by drop) | Drop | Length | Steepest 400 m at 3× |
|---|---|---|---|
| High Point (Seattle's highest ground, 159 m) | 157 m | 4.1 km | 18° |
| Uptown / south Queen Anne | 143 m | 1.8 km | 26° |
| Capitol Hill | 142 m | 2.2 km | 27° |
| Queen Anne | 138 m | 2.3 km | 25° |
| Highland Park | 136 m | 2.5 km | 25° |
| West Seattle | 131 m | 3.0 km | 27° |

The exaggeration factor is a single argument (`50_export_engine.py 3`). The
`*_x1`–`*_x4` columns in `data/out/courses.json` show how the slopes change with it.

## Verification

Each check below compares against something other than this pipeline. The full
numbers are in `data/out/verify_report.json`.

| Check | Result | Pass? |
|---|---|---|
| In-engine height (Terrain3D `get_height`) vs 63 NGS benchmarks with surveyed or differential-GPS positions, true scale | RMSE 0.32 m, mean +0.02 m (20 survey-adjusted marks alone: RMSE 0.11 m) | ✅ RMSE ≤ 1 m, no bias |
| In-engine terrain registration from 3,000 slope points | shift 0.006 m E, 0.029 m N | ✅ ≤ 0.5 m |
| Buildings: 300 physics rays onto the imported collision meshes | 300/300 hit the expected roof (±0.5 m) | ✅ |
| Space Needle apex in engine vs NGS station SY4314 | 0.72 m horizontal; 226.24 m vs 226.9 m | ✅ ≤ 1 m |
| Lidar apexes vs 16 NGS tower/spire/tank intersection stations | median 0.54 m, 14/16 within 1.25 m; 2 outliers (8 m, 11 m) are a taller neighbour and trees inside the search radius | ⚠️ fails "every station ≤ 2 m" |
| OSM buildings vs lidar (10 neighbourhoods, phase correlation) | median 0.68 m, worst 1.04 m | ✅ ≤ 2 m |
| OSM roads vs lidar intensity | median 1.52 m, worst 2.55 m | ✅ |
| Lidar vs NAIP imagery | median 2.15 m, worst 4.57 m, mostly a constant ~2 m vector | ❌ at 2 m, but NAIP's own spec is ±4–6 m (95 %), so NAIP cannot settle a 2 m test |
| Lake levels above the Ballard Locks (5 water bodies) | all within 0.05 m of 5.63 m NAVD88, inside the USACE band of 5.12–5.73 m | ✅ |
| Kerry Park photo-match (2026 photo, CC BY 4.0), held-out tower tops, leave-one-out | 1.63 % and 1.65 % of frame width with fitted focal length; 2.5–2.6 % at the EXIF focal length | ✅ at ≤ 2 % (marginal, two check points) |
| Blind recognition: 10 unlabelled screenshots to people who know Seattle | not run | ⏳ needs renders on a display (see below) |

Things the checks caught and fixed along the way:

- **Terrain3D snaps its import position to the 2 km region grid.** At first the
  terrain sat 1.4 km away from everything else (NGS RMSE 41 m). The origin is now
  region-aligned and the export asserts it.
- **Stray "high noise" returns on the Space Needle.** They had made phantom discs
  in its lathe; per-metre point support and occlusion-aware filling fixed it.
- **Tide and boats in the lake levels.** Boats, docks and houseboats skewed the
  levels until returns within 50 m of structures were dropped.
- **NGS benchmarks with map-scaled positions.** These are digitised from topographic
  maps, accurate only to tens of metres, and produced ±20 m height "errors" on
  hillsides. The engine check uses only marks with adjusted or differential-GPS
  positions. This filter was chosen after seeing the residuals; every position
  class is reported in the JSON.

Known limits:

- Stacked bridge decks (e.g. I-5 express lanes) all take the top deck's height.
- Buildings built after the 2021 lidar flight are flat 3 m placeholders.
- OSM `height` tags sit a median 4 m below the lidar heights. Lidar includes
  rooftop plant and measures from the lowest adjacent ground.

## Running it

Data and tools live outside git (`.tools/`, `data/`). Rebuilding from scratch
takes about 35 minutes, most of it the lidar stream.

```sh
# one-time: conda-forge environment (PDAL, GDAL, WhiteboxTools, Open3D …) in .tools/env
cd pipeline
../.tools/env/bin/python 10_lidar_tiles.py 8     # stream lidar -> 1 km DTM/DSM tiles (~25 min, resumable)
../.tools/env/bin/python 20_merge_dem.py         # + CUDEM -> data/out/dem_1m.tif, dsm_1m.tif
../.tools/env/bin/python 30_buildings.py         # OSM footprints + lidar heights + tiers
../.tools/env/bin/python 25_water_levels.py
../.tools/env/bin/python 40_courses.py
../.tools/env/bin/python 45_space_needle.py
../.tools/env/bin/python 50_export_engine.py 3   # heights.exr, color.png, glb tiles, manifest
../.tools/env/bin/python 55_snow_textures.py
cd .. && godot --headless --path game --import
godot --headless --path game --script res://tools/build_scene.gd   # -> game/seattle.tscn
# verification
(cd pipeline && ../.tools/env/bin/python 65_checkpoints.py)
godot --headless --path game --script res://tools/verify_engine.gd
(cd pipeline && for s in 60_verify_alignment 62_verify_towers 75_photo_match 80_verify_report 70_overview_map 85_capture_points; do ../.tools/env/bin/python $s.py; done)
```

Screenshots need a display. They can't be rendered headless:

```sh
/Applications/Godot_mono.app/Contents/MacOS/Godot --path game --script res://tools/capture.gd
```

That writes `game/captures/` with the Kerry Park view, a top-down capture of
Seattle Center, and `blind_01…10.png` for the recognition test. The answers are in
`data/out/blind_test_key.json`; keep them from testers. To fly around, open `game/`
in Godot and run: right mouse looks, WASD/QE moves, Shift speeds up.

## Sources and licences

USGS 3DEP / King County 2021 lidar (public domain) · NOAA NCEI CUDEM (public
domain) · NOAA CO-OPS datums · NGS datasheets · USGS NAIP imagery (public domain) ·
© OpenStreetMap contributors (ODbL) · Kerry Park photo by Guywelch2000, CC BY 4.0,
via Wikimedia Commons · Terrain3D (MIT) · Godot (MIT).
