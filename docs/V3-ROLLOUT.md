# From two descents to all Seattle

**Keep snow and light continuous across the map. Spend geometry near the camera.**
A free ride should get the same treatment as a named run. A camera crossing a tile
boundary should see the same tree and doorway on the way back.

## Start here

Run [V9](../tasks/V9-repeat-the-two-descent-comparison.md) now. It makes the evidence
portable and leaves the game unchanged. [V3](../tasks/V3-find-the-looks-ceiling.md)
still needs the owner's motion review, the Windows measurement and a rollout decision.
Compare the straight, fast James Street run with Interlaken's turns, braking and wooded
sightlines. Use the [V4 decision](../tasks/V4-say-what-the-look-should-be.md) to judge
the result. If one layer distracts from skiing, revise that layer before promoting it.

## Where the work lands

- **One rollout branch.** V5–V16 stack on `chore/v3-rollout-review`. Start each task's branch from it, open
  the PR against it, and merge the combined look to `main` from there. Each task still gets its own branch
  and PR, and sets its own `Branch:` line when it is taken. Launch these tasks by hand: the overnight
  dispatcher starts workers from `main`.
- **V3 still gates the stack.** `Needs: V3` stays in the briefs. V3 closes after the owner's motion review and the
  Windows measurement. V9 and Wave 0's fixes can land on the rollout branch first.
- **Windows runs on `your-desktop`.** Use the checkout at `D:\dev\skiattle` for verification and benchmarks, and keep
  data, caches, captures and temporary files on `D:`. Write nothing to `C:`.
- **A test counts once the gate runs it.** Wire every new headless Godot test into `tools/validate.sh` and every
  tool or parser test into `tools/test_tools.sh`, in the PR that adds it.

## What the two James Street follow-ups established

Use `78b7730` as the James Street visual reference. The [V3 measurements](../tasks/V3-find-the-looks-ceiling.md)
come from separate uncaptured 60-second runs on M3 Pro, High at 1920×1080.

| Route and last addition | Median ms | p95 ms |
|---|---:|---:|
| James Street · snow · `47ce297` | 8.361 | 11.282 |
| James Street · shops and masonry · `d64f6b5` | 8.731 | 11.787 |
| James Street · entrances, upper floors and roofs · `78b7730` | 8.961 | 11.643 |
| Interlaken · forest · `501b09b` | 8.960 | 12.273 |

Both latest route measurements are below the 14 ms aim. Single runs cannot isolate
the cost of each addition or predict the combined city. Use the counts below and
Interlaken's 500 trees to reproduce the look. Size cell budgets from measurements in V8.

- **Street level.** At frame 270 of the 30 fps dusk capture, compare the café awning
  and pendant lights with the bookshop shelves opposite. Keep projecting signs,
  curtained hotel windows, illuminated entries and snow on the cornices. The 66 sites
  share 23 batches. The door sits 0.55 m behind the display line. The original wall
  stays intact and the decorative door offers no entry.
- **Upper floors.** At frame 525 compare the brick arches, rectangular industrial
  panes and stone surrounds. Open rails reveal the diagonal steel stairs. The demo
  placed 15 fire-escape stacks and 25 balcony stacks. A lone landing gets a balcony.
- **Roofline.** Inspect from above and on a downhill approach. The demo placed
  49 groups of parapets, paired chimneys, vents and aerials. Several groups can
  share a roof. Preserve variation without repeating equipment at every storefront.

## Recommended order after review

One task per PR, onto the rollout branch. Follow each file's Needs and the lane rules in [tasks](../tasks/README.md).
The list gives a preferred order within eligible work. It leaves the overnight queue intact.

1. Start [V10 snow](../tasks/V10-seattle-snow-surface.md) and then
   [V11 ski and board contact](../tasks/V11-snow-contact.md). Verify an unmarked slope
   and a restart early. These effects travel with the terrain and player.
   In the City map lane, [V14 sites](../tasks/V14-street-sites.md) can start alongside
   V10 after V3 closes. Establish building, wall and roof ownership before placing props.
2. Build [V12 cells](../tasks/V12-near-detail-cells.md), then prove them with
   [V13 trees](../tasks/V13-stream-winter-trees.md). Existing lidar transforms give
   a known count and location for every replacement. Test camera jumps before adding
   generated detail. Reject any design that scans the full map as the skier moves.
3. Apply [V5 materials](../tasks/V5-real-materials-on-the-city.md), then
   [V7 street kits](../tasks/V7-near-detail-with-levels-and-culling.md). Compare commercial
   and residential blocks against a park where no shops should appear. A missing site
   should leave a convincing plain wall. Follow with [V6 light](../tasks/V6-light-the-city.md).
4. [V8](../tasks/V8-one-look-across-the-game.md) checks the combined Seattle build.
   Then prioritise [V16 ski areas](../tasks/V16-resort-winter-pass.md) over
   [V15 optional effects](../tasks/V15-optional-lighting-trials.md). Coordinate shared
   files even across lanes. Spend GPU time only on a visible, measured gap.

## Architecture handoff

1. **The export supplies identity (V5).** `pipeline/50_export_engine.py` and `pipeline/meshkit.py` write each
   building's real class (`facade()`'s curtain, midrise, house or blank) and a stable building ID into the building
   meshes as `TEXCOORD_0`, then `make city-scene` rebuilds the scene. `COLOR` keeps its four channels exactly: `walker.gd`
   and `pipeline/90_preview.py` read the style from its alpha. See "Building attributes" below.
2. **V5 supplies the window layout.** Choose finishes from the class and ID instead of a hash of the wall colour. Put bay
   width, wall origin, floor pitch and opening positions in one GDScript helper, `game/scripts/facade_layout.gd`, that V5's
   fixtures, `walker.gd` and V7 all call. The demo uses 3.4 m masonry floors and 4 m curtain walls. Applying the masonry
   grid everywhere can land a balcony between windows.
3. **Landmarks keep their own walls.** `seattle.gd` gives `_facade` landmark nodes the same shader as ordinary buildings.
   Give them a separate material instance, or a shader uniform, that turns off the warehouse and townhouse tints and the
   segmental arches. Smith Tower and the Market keep the colours and openings they were modelled with.
4. **V14 supplies geometry.** Replace the 16 m route samples with stable building, wall and roof IDs, usable spans,
   orientation, slope and clearance. Each site carries `building_id`, `building_class` and `facade_rgba` with the same values
   as the mesh, so V7 computes V5's opening centres from the helper, with no rays against building meshes. Flag uncertain
   edges. Give a roof crossing a cell boundary one owner. Preserve real entrances.
5. **V7 builds in two passes.** First place the shop and entry kits. Check projected
   depth against the sidewalk, signs against tree crowns and neighbouring shop choices
   across cells. Then attach stairs and balconies to supported openings and group roof
   features by building. Skip uncertain placements independently so a missing roof
   leaves the shop intact. Keep all additions visual.
6. **V8 reviews the combined result.** Revisit both reference frames, an elevated
   roof view and an off-route block. Keep silhouettes visible farther than display
   props. Check transitions from both directions, with the new trees active.

### Building attributes

Checked on 2026-12-12 with trimesh 5.1.1 and Godot 4.7.2, headless, on a triangle and on a copy of the largest
building tile (349,720 vertices). Every colour and UV came back from Godot unchanged.

- Use `trimesh.visual.TextureVisuals(uv=...)` and set `visual.vertex_attributes["color"]` to the RGBA bytes. trimesh then
  writes both `COLOR_0` and `TEXCOORD_0`. Setting `uv` on a colour visual writes no `TEXCOORD_0` and gives no warning.
- trimesh writes `1 - v`, so pass `1 - v` to have Godot read `v`.
- Strip the material in `tree_postprocessor`. With one, trimesh reloads the glb as a texture visual without
  `vertex_colors`, which `90_preview.py` reads. `flat_shaded()` has to carry the UVs through its vertex split too.
- Each channel is a float32, exact for integers up to 2^24. OSM way IDs reach 1,568,982,153 in `buildings.gpkg` and
  neighbouring ones merged in the test. Split the ID over both channels, such as the low 16 bits in U and the class
  and high bits in V. 481 rows have no way ID and need one assigned the same way on every build.
- A UV turned Godot's vertex compression off for that tile: 16 bytes a vertex became 32. Over the city's 11.9 million
  building vertices that is about 191 MB. V5 measures the real cost and reports it.
- `check_scenes.py` doesn't hash the building glbs, and `50_export_engine.py` rewrites `game/manifest.json` without its
  courses until `51_runs.py` adds them. `make city FROM=50` runs the steps in order through to the scene.

## Contracts shared between tasks

- **Light is a setting (V6).** `settings.gd` gains `"light": ["day", "dusk", "morning", "overcast"]`, with a
  `SKIATTLE_LIGHT` override for one run. Low and Medium default to `day`, the look as built. High and Ultra default to `dusk`,
  V4's blue hour. Each map instance gets its own copy of `WorldEnvironment.environment`. Snowfall follows the
  active camera, including the free camera. Whatever has lamps of its own (V7) follows the map's `CityLight` node and its `lit`
  signal, not the setting: the node says day while a study holds the map's light.
- **Snow only where there is snow (V10).** An explicit `snow_mask` from Terrain3D's colour map keeps the shore, canopy,
  plazas, rock and roads as they are. The terrain's own material goes back on when the snow leaves.
- **Contact follows the rider's ground (V11).** Tracks sit on `rider.global_position` and `rider.ground_normal`, so they
  work on bridges, piers, roofs and built features. They wrap in a ring and never stop at a full buffer.
- **Cells are 64 m (V12).** `floor(x / 64)` on world X and Z lines up with the 1,024 m tree tiles and `TreeCollision`'s
  64 m cells. V3's 96 m stands don't divide one.
- **One grid header, under `grid` (V12, V14).** Every file keyed by cell carries
  `"grid": {"schema_version": 1, "cell_m": 64.0, "origin_xz": [0.0, 0.0], "units": "m"}`, and a reader refuses it unless
  `VisualCells.mismatch(file)` is empty. A file's own layout version (`format_version`) and CRS origin stay outside `grid`.
- **Sites are files beside the city (V14).** `pipeline/57_street_sites.py` runs after the export and writes only
  `game/assets/street_sites/`. The scene, heights and collision stay byte for byte as they were. The 64 m cells are packed
  16 by 16 into 1,024 m tiles, `tile_<tx>_<tz>.json` with `tx = floor(cx / 16)`, beside `index.json` and an empty `.gdignore`
  that keeps Godot from importing them.
- **Openings come from a site's `face` (V14, V7).** `normal` is the whole wall's and turns a kit. `face` is the normal of the mesh's
  own edge at the site, which the shader counts windows along, so give `facade_layout.gd` that one. Sites have it since
  `format_version` 2, and the game refuses older files.
- **The index answers `has_cell()` (V14, V7).** Its `tiles` are `[tx, tz, cells, sites, roofs, mask]`. `mask` is 256 bits as 64
  lowercase hex digits, most significant first, with bit `(cz - tz * 16) * 16 + (cx - tx * 16)` set for each cell that has a
  site or a roof. V7 keeps the masks in memory and opens a tile only to build one of its cells.

## Handoff between agents

- Keep the isolated V3 launcher as a reference. Production code must run from normal
  scene setup without a course, scripted pilot, scratch saves or local lookdev files.
  Compare the production path directly. A recording of the launcher alone proves only V3.
- V12 and V14 must agree on world X/Z in metres, the world origin, the 64 m cell, floor division for
  negative coordinates and a stable source ID. Put these in versioned metadata. Test
  both sides of zero and a seam. V7 checks compatibility before loading. A provider
  owns its nodes and releases them on eviction. Keep fallback trees and walls available.
- Protect the ride. Leave terrain heights, gameplay random streams, collision files,
  course geometry, rider and pilot alone. Preserve authored landmarks and entrances.
  Put presentation behind the existing preset controls and document the fallback.

## Evidence with each change

Follow [the repository gate](../AGENTS.md). Run quick and the affected steps for code.
For V9, validate the runner itself. For data and infrastructure, use the fixtures and
bounds in the brief. For visible work, include the following in the PR and README.

- Record commits, build inputs, adapter, preset, light, route, camera, resolution and
  exact reproduction commands. Compare the same views before and after. Include one
  off-route location so success cannot depend on the two V3 corridors.
- Run game/tools/bench.gd on a display and time an uncaptured moving pass separately
  from recording. Report load, median, p95, worst ten-second p95, memory, active counts
  and visible hitches. Repeat noisy comparisons. Aim for 14 ms on M3 Pro High 1080p.
  Check p95 below 16.7 ms on the Mac and on `your-desktop`. If over, reduce the most expensive visible
  layer, repeat and report the tradeoff. Leave unavailable hardware and owner checks open.
- Record comparable main and candidate runs with tools/ride_trace.sh record in separate
  directories. Require tools/ride_trace.sh diff to show byte-identical full traces for
  V5–V8 and V16, and check the affected maps for other runtime changes. Investigate any
  divergence before expanding coverage. Retain raw evidence outside git.
