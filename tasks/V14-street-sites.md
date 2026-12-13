# V14: Export safe street detail sites for Seattle

State: open
Status: blocked
Lane: City map
Needs: V3
Branch: -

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
`game/assets/street_sites/`: one file per cell that has sites, and a sidecar index with the schema version, units, origin,
`cell_m` (64, from V12), source hashes and reject counts. It never changes `seattle.tscn`, `heights.exr` or collision, so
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
- bus stops (`game/resorts/buses.json`) and every course's corridor

## Touches

pipeline/57_street_sites.py, its place in tools/pipeline.sh after the exports it reads, game/assets/street_sites/ (generated),
fixtures, the gate and a small overlay in pipeline/90_preview.py.

## Done when

- [ ] Test a shared roof across cells, a stepped roof, an unsupported corner and a narrow sidewalk. Reject only the affected detail and report why.
- [ ] Synthetic corner, steep grade, missing data, doorway and tile-boundary cases reject unsafe sites and yield no duplicates. Repeated and reordered input gives identical output. The fixtures run in `tools/validate.sh` or `tools/test_tools.sh`.
- [ ] One fixture for each exclusion above rejects its site and counts it. On the real map, no site lies on an excluded row, door, spot, feature, stop or course.
- [ ] `building_id`, `building_class` and `facade_rgba` match the exported mesh on a sample of buildings, including one with setbacks and one that spans tiles.
- [ ] Show James Street, a residential street, a dense junction and a park with accepted and rejected sites. Report coverage, bytes, build time and data provenance.
- [ ] Document schema, coordinate units, ownership and fallback for V7. `seattle.tscn`, `heights.exr` and the collision files are byte-identical before and after.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-12 — Contract locked

The standalone step, its output folder, the three shared fields and the exclusion list are approved. `57_verify_street_spots.py`
has the same number but isn't a step of `make city`, so `FROM=57` still names one step.
