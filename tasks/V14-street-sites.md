# V14: Export safe street detail sites for Seattle

State: open
Status: blocked
Lane: City map
Needs: V3
Branch: fix/v14-street-sites-review

## Task

Generate data only. Start from the footprints and terrain used by pipeline/30_buildings.py
and 50_export_engine.py. Audit available road and entrance data before assuming coverage.
Export stable cell-keyed facade anchors, orientation, slope and clearance for V7. Exclude
intersections, gates, door approaches, paths, water and unsupported slopes. Skip ambiguous
sites and count reasons. Preserve authored landmarks and the Central Library entrance.
No run changes, terrain edits, props or new collision.

Give each site a stable building, wall and roof reference where available. Export usable
wall spans, projection clearance, roof elevation and supported setback area. Mark unavailable
fields explicitly. A building spanning tiles must retain one owner for each roof feature.

**A standalone step.** `pipeline/57_street_sites.py` runs after the export, reads its outputs and writes only
`game/assets/street_sites/`: one file per 1,024 m tile of 16 by 16 cells that have sites or roofs, a `.gdignore`, and a sidecar
index with V12's grid contract (`schema_version`, `cell_m` 64.0, `origin_xz`, `units`, under `grid`), the file layout's own
`format_version`, the UTM origin, source hashes and reject counts. It never changes `seattle.tscn`, `heights.exr` or collision, so
no scene rebuild follows it.

**The same building as the mesh.** Each site carries `building_id`, `building_class` and `facade_rgba`, equal to what V5's
export writes into the building's mesh. V7 feeds them to `facade_layout.gd` for V5's opening centres and casts no rays at
building meshes. Until V5's export lands, take the class and colour from the same `facade()` call and the ID from the same
rule, in one shared function.

**Left out**, each with its own reject count:

- rows in the manifest's `replaced_building_rows`, and walls of `_facade` landmark nodes
- the doors and terrain holes in `game/secrets.json`, with their approaches
- `HANGING` slabs (`50_export_engine.py`: roofs on posts, carports and skybridges), which have no wall at the street
- upper LOD1.5 tiers (`is_part` rows from `30_buildings.py` inside a wider footprint), whose walls show only above
  the lower roof although their `base` is the ground's
- spots in `data/out/street_spots.json` and built features in `game/features.json`
- bus stops (`game/resorts/buses.json`), within the game's 15 m boarding radius (`maps.gd` `STOP_RADIUS`), and every course's corridor

## Touches

pipeline/57_street_sites.py, its place in tools/pipeline.sh after the exports it reads, game/assets/street_sites/ (generated),
fixtures, the gate and a small overlay in pipeline/90_preview.py.

## Done when

- [x] Test a shared roof across cells, a stepped roof, an unsupported corner and a narrow sidewalk. Reject only the affected detail and report why.
- [x] Synthetic corner, steep grade, missing data, doorway and tile-boundary cases reject unsafe sites and yield no duplicates. Repeated and reordered input gives identical output. The fixtures run in `tools/validate.sh` or `tools/test_tools.sh`.
- [x] One fixture for each exclusion above rejects its site and counts it. On the real map, no site lies on an excluded row, door, spot, feature, stop or course.
- [ ] `building_id`, `building_class` and `facade_rgba` match the exported mesh on a sample of buildings, including one with setbacks and one that spans tiles.
- [x] Show James Street, a residential street, a dense junction and a park with accepted and rejected sites. Report coverage, bytes, build time and data provenance.
- [x] Document schema, coordinate units, ownership and fallback for V7. `seattle.tscn`, `heights.exr` and the collision files are byte-identical before and after.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-12 — Contract locked

The standalone step, its output folder, the three shared fields and the exclusion list are approved. `57_verify_street_spots.py`
has the same number but isn't a step of `make city`, so `FROM=57` still names one step.

### 2026-12-12 — Built, waiting on V3 and V5

`pipeline/57_street_sites.py`, its fixtures (`pipeline/test_street_sites.py`, in `tools/test_tools.sh`), the plan overlay
(`90_preview.py --sites`) and README "Street sites", which has the schema, every rule with its number, and the four places.

- **Counts.** 460,379 candidates: 222,393 sites (48 %, 12,234 marked uncertain) on 140,901 buildings, and 141,135 roofs, 60,474 of
  them across cells. 51,275 cells, 132.8 MB of JSON, 233 MB on disk, 95 to 146 s over four runs. The largest
  rejections are short walls (153,984), steep ground (47,639) and narrow sidewalks (21,115).
- **Generated, so untracked.** `game/assets/street_sites/` is in `.gitignore` beside `buildings/` and `trees/`, and
  `tools/link_main_data.sh` clones it once the main checkout has it. After the merge the main checkout runs `make city FROM=57`.
- **It runs last,** after `scene`, so `FROM=57` is this step alone.
- **`feature` and `bus_stop` reject nothing on the real map.** Their fixtures do. The nearest candidate to a stop is 9.2 m away.
- **Identity.** `docs/V3-ROLLOUT.md` says how the ID is packed and that rows without a way need one, but gives no code for either
  `CLASS_CODES` or the assigned IDs. The copy here follows V5's `pipeline/building_id.py` as it stood, uncommitted, in V5's
  worktree that evening: equal on all 276,295 rows. Where `building_id.py` exists the script imports it, and
  `test_street_sites.py` then compares the two. Delete the copy once both branches are merged.
- **The open box waits for V5.** On V5's uncommitted export, ID, class and colour matched at all 222,351 sites with a wall vertex to
  compare (3,080 on buildings with setbacks, 5,168 with roofs across mesh tiles); 42 had none. This branch's own
  meshes carry only the colour, which matched on a sample of 4,200. Run it again on V5's merged export, then tick it.
- **Found on the way:** `30_buildings.py` cuts the same tier twice on 7 of these buildings (the Westin, Tilt49), so their
  meshes have two roofs in one plane. The sites keep one. The pipeline step is left as it is.
- **Checks.** `tools/test_tools.sh`: "test_tools: all pass". `tools/tracker.sh check`: "tracker: ok (128 tasks)".
  `tools/validate.sh quick`: "validate: ok (quick) in 195 s, load 23.34". Nothing a ride reads has changed, so no ride runs.

### 2026-12-12 — Review fixes

Branch `fix/v14-street-sites-review`, from `feat/v14-street-sites` at 9dc605a.

- **V12's grid header.** The index and every tile file carry `grid`: `schema_version` 1, `cell_m` 64.0, `origin_xz` [0.0, 0.0],
  `units` "m", the four keys `VisualCells.mismatch()` checks. The UTM origin stays under `origin`, and this layout has its own
  `format_version` (1), so the two versions no longer share a name. `test_street_sites.py` reads the header back as the contract's
  four keys.
- **396 tiles, not 51,275 cell files.** The cells are packed 16 by 16 into 1,024 m tiles (`tile_<tx>_<tz>.json`, `floor(cell / 16)`,
  as `VisualCells.tile_of()`), each holding its cells as `"cx,cz"` with their sites and roofs, `roof_cell` and the grid header.
  `index.json` records `shard_m` 1,024, `tile_cells` 16 and each tile's counts. `game/assets/street_sites/.gdignore` stops Godot
  importing the JSON. A rerun leaves alone every file whose bytes are already there (396 of 396 on the second run, the same hash),
  removes an older `cell_*.json` and a tile no longer wanted, and writes bytes, so Windows adds no carriage returns. A folder that
  is a link into the main checkout is replaced by the checkout's own before anything is written.
- **A `data/` that is a link or junction.** Source paths are named from the checkout's root as written, and by where they lead only
  where that fails, so a worktree's linked `data/` no longer raises `ValueError` at the hashing step. A test builds one.
- **Bus stops: 15 m, not 8.** `STOP_M` is `maps.gd:22`'s `STOP_RADIUS`; `tools/check_copies.py` now keeps the two equal (17 copies).
  4 candidates now fail as `bus_stop`, and no site's middle is within 15.6 m of one of the 3 stops.
- **`wall_top_y`.** It is the highest roof on the wall at the stretch's middle, so a taller tier standing flush on it counts; a tier
  set back doesn't. `low_wall` reads the same height (2,122 to 2,037). `shapely.ops` is imported where `substring` uses it.
- **Still here.** The inline `building_id` copy stays, in its own block. Remove it with the V5 merge, with this task's fourth box.
- **Counts.** 460,379 candidates: 222,475 sites (12,245 uncertain) on 140,920 buildings, and 141,178 roofs, 60,495 across cells.
  51,290 cells in 396 tiles, 130.2 MB of JSON, 125 MB on disk, 100.8 s and 99.6 s (3.6 s of it writing). Rejected: `bus_stop` 4,
  `narrow_sidewalk` 21,114, `low_wall` 2,037, the rest as before. The four places read the same as in the README: James Street
  98 sites, houses 23, the junction 138, Cal Anderson Park 101.
- **Checks.** `tools/test_tools.sh`: "test_tools: all pass". `tools/tracker.sh check`: "tracker: ok (128 tasks)".
  `tools/validate.sh quick`: "validate: ok (quick) in 149 s, load 8.93". Nothing a ride reads has changed, so no ride runs.
