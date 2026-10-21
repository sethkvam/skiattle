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
| Facades | OSM `building`, `building:colour`, `building:material` | `building.gdshader`: windows by floor (curtain wall, punched or blank), snow on roofs |
| Space Needle | Its own lidar returns | Top house: lathe of the outer envelope per metre. Below it: three leg pairs on the bearings fitted to the leg returns, around a core |
| Seattle Great Wheel | Its own lidar returns (OSM has only a point) | Plane, centre, radius (27.8 m) and top fitted to the DSM |
| Bridges (969), piers (78 named) | OSM `bridge=yes` ways, `man_made=pier` polygons | Deck heights from the lidar surface; gaps in the returns are bridged, not dropped to the ground |
| Trees (895k) | Lidar canopy height model + NAIP near-infrared (NDVI) | Watershed crowns on the CHM; NDVI ≥ 0.15 rejects cranes, masts and unmapped roofs; true height, crown radius from crown area |
| Mountains | USGS 3DEP 1″ DEM, 320 × 320 km | TIN of 1.5M triangles that keeps every ridge sample; Earth curvature and refraction in the shader |
| Water levels | NOAA tide station 9447130 (Puget Sound MSL 1.31 m NAVD88); lidar water returns for lakes | Lakes above the Locks pooled at 5.63 m |
| Courses | Fall lines on the real terrain | Steepest descent from every summit, with buildings as walls |

Everything uses UTM 10N with NAVD88 metres.

### Vertical exaggeration

**The ground is exaggerated 3×** (terrain, water levels, bridge decks, tree bases).
At true scale the best runs average 4–8 % grades. At 3× they average 7–14°,
with steepest 400 m pitches of 24–27°.

**Towers are stretched 2×; low-rise and trees keep their true height.** The
stretch ramps from 1 at 15 m to 2 at 60 m and above (`config.structure_scale`).
With true-height towers on 3× hills, the hills outgrow the skyline. From Kerry
Park the Space Needle's tip drops below eye level and ranks 19th of 108
landmarks by elevation angle instead of 1st. The stretch restores the order of
the landmarks seen from the famous viewpoints:

| Viewpoint | Rank correlation of 108 landmark elevation angles with reality: towers 1× / 1.5× / 2× / 3× | Space Needle rank (true: 1st from Kerry Park) |
|---|---|---|
| Kerry Park | 0.51 / 0.75 / 0.91 / 1.00 | 19th / 1st / 1st / 1st |
| Hamilton Viewpoint | 0.86 / 0.93 / 0.97 / 1.00 | 12th / 8th / 8th / 8th (true 8th) |
| Dr. Jose Rizal Park | 0.74 / 0.92 / 0.97 / 1.00 | — |
| Elliott Bay ferry | 0.85 / 0.94 / 0.98 / 1.00 | — |

With the final roof rule the table reads 0.50 / 0.73 / 0.91 / 1.00 from Kerry
Park, Needle rank 26th / 2nd / 1st / 1st (`82_verify_composition.py`).

Every roof keeps its true height above the *uphill* edge of its footprint, so
3× slopes never bury a house's uphill wall. The downhill wall gets taller
instead, like a daylight basement (`config.structure_top`).

**Mountains are stretched 2× like the towers.** The backdrop meets the city at
3× and tapers to 2× by 15 km out. At true height, Rainier is only about 2° above
the horizon from the city, and the 3× ridges in between hide it. A 3× Capitol
Hill blocks it from the UW's Rainier Vista. Stretched like the towers, mountains
and skyline keep their real order.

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
| Skyline order from Kerry Park, Hamilton Viewpoint, Jose Rizal Park and the Elliott Bay ferry under the engine transform | rank correlation 0.91–0.98 with reality; Space Needle 1st from Kerry Park | ✅ ≥ 0.9, Needle 1st |
| Capture cameras: outside every mesh, target in sight, no foreground clutter (engine geometry, ray cast) | 10/10 views | ✅ |
| Blind recognition, round 1 (10 testers, 21 Oct 2026) | 0/10 named | ❌ see below |
| Blind recognition, round 2 | not run | ⏳ needs the new captures |

### Blind test, round 1, and what changed

Ten people who know Seattle named none of the ten screenshots. Two guessed
the right area (Lake Union, Gas Works) without certainty. The Kerry Park view was
unrecognizable; only the top-down capture of Seattle Center looked right.

| Cause | Fix |
|---|---|
| 5 of 11 cameras were inside or against a building, or under the water or terrain. Placement was never checked, and the first shot read Terrain3D before its regions had loaded. | `85_capture_points.py` places every camera on checked open ground (see the Verification table), and `capture.gd` waits for terrain data and cross-checks the height under each eye |
| Views were street corners no one could name from a real photo either | Ten public vantage points a local names from a photo. Lenses match how people shoot each spot: zoomed for skylines, wide for landmarks close by |
| Nothing recognizable: uniform grey prisms, no trees, no mountains | Facades and snow roofs, 895k lidar trees, Rainier, Baker and the Olympics |
| The Space Needle was hollow (faces wound inward) and hidden inside a 161 m lidar tier cut from a neighbouring footprint | Every structure over 20 m within 30 m of its axis is dropped; the lathe faces outward; open legs |
| 3× hills sank the Needle below the skyline seen from Kerry Park | Towers and mountains stretched 2× (above) |
| The sun shone from the northwest | Real sun position, 20 Feb 2027 14:00 PST: 27.8° up, from 207° |
| Water was a bright sky mirror; the waterfront piers were missing, so buildings stood in the water | Dark water with wave normals; lidar pier decks and the Great Wheel |
| Bridge decks dropped to the ground across lidar gaps, leaving thin "posts" | Decks interpolate across gaps |

`90_preview.py` renders every capture view on the CPU from the engine's own
geometry: Terrain3D heights × k, the exported meshes and the tree instances. It
matched the round-1 Godot capture of `blind_07` edge for edge. Shading is
approximate, so the Godot captures remain the result that counts.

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
- Every tree is a snow-laden conifer, including Seattle's many deciduous street
  trees. Trees have no collision yet.
- Facade colours are tagged for 1,081 buildings and picked by building class for
  the rest; window grids are regular, not each building's real pattern.
- The Space Needle's elevator core is an estimate (60 % of the 5.7 m waist
  radius); the lidar cannot separate it from the legs.
- Lakes outside the lidar area (Sammamish and others) render as flat land.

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
../.tools/env/bin/python 35_trees.py             # NAIP red/NIR (~6 min) + lidar crowns -> trees.npz
../.tools/env/bin/python 40_courses.py
../.tools/env/bin/python 45_space_needle.py
../.tools/env/bin/python 47_backdrop.py 3 2      # USGS 1" DEM -> mountain backdrop (k, tower scale)
../.tools/env/bin/python 50_export_engine.py 3 2 # terrain, glb tiles, trees, manifest (k, tower scale)
../.tools/env/bin/python 55_snow_textures.py
cd .. && godot --headless --path game --import
godot --headless --path game --script res://tools/build_scene.gd   # -> game/seattle.tscn
# verification
(cd pipeline && ../.tools/env/bin/python 65_checkpoints.py)
godot --headless --path game --script res://tools/verify_engine.gd
(cd pipeline && for s in 60_verify_alignment 62_verify_towers 75_photo_match 82_verify_composition 85_capture_points 80_verify_report 70_overview_map; do ../.tools/env/bin/python $s.py; done)
(cd pipeline && ../.tools/env/bin/python 90_preview.py)   # CPU previews of the capture views -> data/out/preview/
```

Screenshots need a display. They can't be rendered headless:

```sh
/Applications/Godot_mono.app/Contents/MacOS/Godot --path game --script res://tools/capture.gd
```

That writes `game/captures/` with the Kerry Park view, a top-down capture of
Seattle Center, `blind_01…10.png` for the recognition test, and
`capture_report.json`. The report confirms that Terrain3D's height under each eye
matches the pipeline's to 0.5 m. The answers are in `data/out/blind_test_key.json`
and the CPU previews in `data/out/preview/`; keep both from testers. An answer
counts if it names the vantage point or the landmark the key lists (e.g.
"Kerry Park" or "the Needle and downtown from Queen Anne"). To fly around, open
`game/` in Godot and run: right mouse looks, WASD/QE moves, Shift speeds up.

## Sources and licences

USGS 3DEP / King County 2021 lidar (public domain) · USGS 3DEP 1 arc-second DEM
(public domain) · NOAA NCEI CUDEM (public domain) · NOAA CO-OPS datums · NGS
datasheets · USGS NAIP imagery, natural colour and near-infrared (public domain) ·
© OpenStreetMap contributors (ODbL) · Kerry Park photo by Guywelch2000, CC BY 4.0,
via Wikimedia Commons · Terrain3D (MIT) · Godot (MIT).
