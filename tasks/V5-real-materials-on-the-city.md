# V5: Give Seattle facades distinct materials

State: open
Status: ready-for-human
Lane: Look
Needs: V3, V9
Branch: chore/v3-rollout-review

## Task

Port the V3 facade shader to ordinary Seattle buildings. Select brick, stone, glass
and painted finishes deterministically from the building's class and ID. Keep unknown styles
neutral. Preserve authored landmarks, vertex alpha for walker.gd, the 3.4 m climb grid
and box filtering at distance. V10 owns snow and V7 owns actual street geometry.

Use the original wall colour before tinting to distinguish segmental brick arches from
square industrial glazing. Keep stone surrounds on narrow residential bays.

**Identity in the mesh.** Extend `pipeline/50_export_engine.py` and `pipeline/meshkit.py` to write the real building class
(`facade()`'s curtain, midrise, house or blank) and a stable building ID into `TEXCOORD_0`, then rebuild with
`make city-scene`. Follow [Building attributes](../docs/V3-ROLLOUT.md#building-attributes) for the working trimesh
pattern, the float32 limit and the memory cost. Parts and setbacks of one building share its ID. Leave `COLOR.rgba` as it
is: `walker.gd` and `90_preview.py` read its alpha. The shader stops hashing the wall colour for identity.

**Landmarks keep their own walls.** `seattle.gd` puts the same material on `_facade` landmark nodes. Exempt them from the
warehouse and townhouse tints and the segmental arches, through a separate material instance or a shader uniform.

**One window layout.** Add `game/scripts/facade_layout.gd`: from a class, an ID, `facade_rgba` and a wall, it gives the wall
origin, bay width, floor pitch, sill and lintel offsets and opening centres. The fixtures, `walker.gd` (in place of its own
`FLOOR_M`, `BAY_M`, `SILL` and `LINTEL`) and V7 call it. `walker.gd` recognises a facade by the shader's path, so keep
`shaders/building.gdshader` there. Have `tools/check_copies.py` check the shader's and the preview's numbers against it.

## Touches

pipeline/50_export_engine.py, pipeline/meshkit.py, game/shaders/building.gdshader, game/v3/facade.gdshader, materials,
game/scripts/facade_layout.gd, game/scripts/walker.gd, game/scripts/seattle.gd, pipeline/90_preview.py,
tools/check_copies.py, tools/validate.sh and the rebuilt building glbs and city scene.

## Done when

- [ ] Compare arches, square panes and stone surrounds at James Street frame 525. Verify V7 can reproduce opening centres on masonry and curtain walls.
- [x] Check style decoding, floor spacing and `facade_layout.gd`'s opening centres on fixtures, in a step of `tools/validate.sh`. Pass walker and document any CPU preview difference.
- [x] Export every building with its class and ID. Two builds give the same IDs, each ID reads back exactly in Godot, and `COLOR` matches the previous export on every vertex. Report building vertex memory before and after.
- [ ] Check that `_facade` landmarks render without the tints and arches. Compare Smith Tower and the Market before and after.
- [ ] Compare Kerry Park and three distinct streets including a climbable wall, a landmark boundary and a long oblique view. Check repetition and shimmer in motion.
- [ ] Record shared performance and trace checks. Obtain owner display review.

## Comments

### 2026-11-03

Filed from the owner's notes. It waits on V3, so it runs only after the owner has chosen to stay in Godot.

### 2026-12-12

Rescoped after the two V3 rides. Follow the [shared rollout checks](../docs/V3-ROLLOUT.md).

### 2026-12-12 — Contract locked

The export pass, the landmark exemption and the shared layout helper are approved. The attribute pattern was tried on a
copy of one building tile. Nothing under `game/` was rebuilt.

### 2026-12-12, implementation

Built on `feat/v5-real-building-materials`, from `chore/v3-rollout-review`. The README's "Building materials" describes it.
Everything below ran headless on the Mac. No display ran, so nobody has seen the new shader yet.

**Memory.** Measured in Godot 4.7.2 over the scene's 236 building tiles, vertex and attribute buffers:

| | Before | After |
|---|---|---|
| Vertices | 11,942,623 | 11,942,623 |
| Bytes a vertex | 16 | 32 |
| Vertex memory, bytes | 191,081,968 | 382,163,936 (+191,081,968) |
| Index memory, bytes | 73,680,432 | 73,680,432 |
| Glb files, bytes | 414,042,340 | 509,659,668 (+95,617,328, 23.1 %) |

Tangents are 4 of the 32 bytes (47.8 MB). Godot's importer adds them to a mesh with UVs and the shader doesn't read them.
That is a known cost of Godot 4.7.2 and stays: the review showed `meshes/ensure_tangents=false` doesn't save it. It turns on
the importer's attribute compression, which quantises every integer UV to 16 bits and corrupts every ID, and
`meshes/force_disable_compression=true` still allocates 32 bytes a vertex with the tangent bit set.

**Export.** `50_export_engine.py --buildings-only` takes 57-59 s, and two builds gave the same files to the byte. Positions,
normals, `COLOR_0` and indices match the previous export on every vertex. 276,295 rows give 274,966 IDs, of which 274,826
are in the tiles. `test_facades.gd` finds as many of each UV and colour in every imported tile as in its glb, and looks
58,153 vertices up one by one. The 236 collision shapes are the same as before. A mesh without UVs comes out of
`meshkit.py` the same to the byte as before.

**Choices.** 481 rows have no way: their ID is 0x60000000 with 29 bits of a CRC-32 of the centroid. An OSM
`building:part` takes the ID of the largest outline it lies in (56 rows), so "parts of one building share its ID" holds for
OSM's parts as well as the lidar tiers. `lit_energy` is 0, so rooms don't glow until V6. The finish is drawn by lot from the
ID: OSM's `building:material` picks only the class and colour, as before.

**CPU preview.** `90_preview.py` draws plain and curtain walls without the finishes. Kerry Park, `run_james_street` and
`blind_03` are the same on every pixel from the old and the new glbs.

**Openings for V7.** The centres worked from a wall's exported normal are 0.0 mm from the ones worked from the imported mesh,
on 45,582 masonry and curtain walls. This needs `FacadeLayout.stored_normal()`, because Godot rounds normals. The shader's
copy of the grid is held by `check_copies.py` and by reading, not by a picture, so the first box stays open.

Checks: `tools/validate.sh quick`: `validate: ok (quick) in 227 s`. `--only walker,facades`: `2 steps passed in 91 s`.
`check_copies.py`: 65 copies match in 71 places. `test_tools.sh`: all pass. `check_scenes.py`: ok.

**For a person at a display.** Compare with `main`, at `SKIATTLE_PRESET=high` and 1920 x 1080:

- James Street at V3's frame 525: segmental arches, square panes and stone surrounds.
- Smith Tower and the Market: wall colours and panes as before, with no tints or arches.
- Kerry Park, then three other streets: a wall you can climb (Space off the skis), one where a landmark meets an ordinary
  building, and a long oblique view. Look for repeating patterns, and for shimmer while moving.
- Frame times with the shared checks in `docs/V3-ROLLOUT.md`, on the Windows desktop too. Setting `interiors` to 0 shows
  what the rooms cost.

### 2026-12-12, review fixes

Fixed on `fix/v5-building-facade-review`, from the review of the commit above. Nothing ran on a display.

- **Compression, on purpose.** `50_export_engine.py` writes `meshes/force_disable_compression=true` into every building tile's
  `.import` (`meshkit.pin_import()`), over an earlier build's `false`, so no importer default decides it. `test_facades.gd` fails
  on a tile whose `.import` lacks it or whose surface has `ARRAY_FLAG_COMPRESS_ATTRIBUTES`, and still reads every ID back exactly.
  The 47.8 MB of tangents is documented as a known Godot 4.7.2 cost (README, "Building materials").
- **IDs.** `building_ids()` gives a remainder of an outline, its parts and the parts of an outline inside a larger one
  the largest outline's ID. `building_id()` refuses an OSM way at or over `ASSIGNED`, and `building_ids()` refuses two buildings
  that come to one ID. `pipeline/test_building_id.py`, in `tools/test_tools.sh`, covers tiers, parts, nested outlines,
  relations, reordered rows, the range guard and the encoding; four of its tests fail on the old code. The re-export
  tripped neither guard and wrote the same 236 tiles.
- **Presets.** `Settings.FACADE_DETAIL` turns `interiors` and `pane_wobble` off at Low and Medium and on at High and Ultra;
  `apply_map()` sets them on the city and `seattle.gd` does in `_ready()`. `seattle.gd` keeps both materials:
  `building_materials()`, `set_facade_detail()` and, for V6, `set_facade_light(lit_fraction, lit_energy)`.
  `test_settings.gd` checks all four presets on both materials, a city starting under Low, and the light hook.
- **Landmarks up close.** `building.gdshader` takes the recess, reveal, frame, sash bar, room and pane tilt off a neutral wall
  at every distance, so a `_facade` landmark has its pre-V5 flat panes near and far. No display has compared them.
- **Class 0.** No `NAMED` row reaches a tile (every vertex is class 1 to 4: the landmark modules rebuild both), but a row that
  did would be class 0 with an ID, drawn neutral. `test_facades.gd` allows that, counts it, and skips the alpha rule for it.
- **Rides.** The city's ski and snowboard rides, recorded on `aa205db` and again on this branch with the rebuilt glbs and
  scene (`tools/ride_trace.sh compare`): the traces are byte for byte the same
  (`ride_trace.sh diff`: `same: city_ski.trace (21 runs, 4751 seconds)`, `same: city_snowboard.trace (21 runs, 4878 seconds)`),
  and `compare` says `city_ski: 21/21 pass -> 21/21, falls 7 -> 7; 21 same, 0 moved` and
  `city_snowboard: 21/21 pass -> 21/21, falls 9 -> 9; 21 same, 0 moved`.

Checks: `tools/validate.sh quick`: `validate: ok (quick) in 134 s`. `--only walker,facades,settings`: `validate: partial: 3 steps
passed in 105 s`. `tools/test_tools.sh`: `test_tools: all pass`. `check_copies.py`: 65 copies match in 71 places.
`check_scenes.py`: ok. `tools/tracker.sh check`: `tracker: ok (128 tasks)`. `pipeline/test_building_id.py`: 14 tests.

**After merging.** The building glbs aren't in git and `check_scenes.py` doesn't hash them. The main checkout needs
`(cd pipeline && ../.tools/env/bin/python 50_export_engine.py --buildings-only) && make import city-scene`, about 3 minutes,
and so does any worktree cloned before that: the export also writes each tile's `.import`, and the import applies it. Without it every building shows as a neutral wall and `facades` fails with
that command.

### 2026-12-12 — Wave 1 integration

Merged into `chore/v3-rollout-review` with V10, V12 and V14, and the buildings exported again from the merge (58 s).

- **Distinct building IDs after the review's fixes: 274,826 in the 236 tiles, of 274,966 over the 276,295 rows.** Both are what they were
  before: joining nested outlines moved no count on this map. 392 of the IDs in the tiles are made from a centroid.
- **Headroom.** The highest OSM way here, 1,568,982,153, is 2.6 % below `ASSIGNED` (0x60000000). The README says what happens when a newer
  extract passes it.
- `test_facades.gd` points `Settings.path` at its scratch folder, as `test_settings.gd` does.
- `check_copies.py` reads 66 copies in 72 places with V14's.
