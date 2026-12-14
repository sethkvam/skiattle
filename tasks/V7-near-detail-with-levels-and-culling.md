# V7: Dress nearby Seattle streets from validated sites

State: open
Status: blocked
Lane: Look
Needs: V12, V14, V5
Branch: chore/v3-rollout-review

## Task

Consume V14 anchors through V12. Port the V3 first-floor kit, drifts, signs and lamps
to seeded local batches with slope-aware foundations. Start with one commercial and one
residential kit. Skip unsuitable sites. Retain distant facade shading. Exclude the V3
route-wide ray loop and tree replacement. Keep solid-looking cars and benches out of
rideable space pending owner review of pass-through props. Add no colliders.

Use the [James Street reference](../docs/V3-ROLLOUT.md#architecture-handoff). First adapt
the café, bookshop and hotel fronts with recessed doors, lit soffits and distinct displays.
Then use V5 openings and V14 support data for open steel stairs, braced balconies and snow
caps. A single level gets a balcony. Place chimneys, vents and aerials per supported roof.
Keep the wall intact and omit any detail whose clearance or support is unknown.

**Openings from data.** Read `building_id`, `building_class` and `facade_rgba` from the V14 site and get opening centres
from V5's `game/scripts/facade_layout.gd`. Cast no rays against building meshes.

**Few draw calls.** Batch each piece in a `MultiMesh` with `use_colors = true` and shared materials, so a tint is an
instance colour and not a new batch. Aim for 4 to 6 draw calls a cell. V3 keys its batches by shape and paint, 23 on James Street.

**No invented trees.** Drop `street.gd`'s curb `_tree()`. V13 owns every tree, at its lidar position.

**Bounded lamps.** Cap the active `OmniLight3D` nodes and their radius, nearest to the camera first. Choose the cap
from a dense junction's timing and publish it. Lamps past it keep their emissive head. Read V6's `light` setting for lit
windows and lamps and follow `Settings.changed`, with no copy of the light mode here.

## Touches

game/v3/street.gd, street provider, game/assets/ kits, visual scene setup, a provider test and tools/validate.sh.

## Done when

- [ ] Check opposite and adjacent shops, tree-obscured signs, door clearance, landing alignment and duplicate roof fixtures across a seam. Inspect from above and at skiing speed.
- [x] Test cell re-entry and seams for stable placement, no duplicate instances and no dressing of excluded sites. Missing data falls back to plain facades. The test is a step of `tools/validate.sh`.
- [x] In the same test, check draw batches per cell, the lamp cap at a dense junction, and lamps and windows through a change of light in both directions. Report the draw calls per cell.
- [ ] Compare three streets close up and at 300 m. Record a fast approach, reversal and a free ride across a junction. Check doors, drift clipping, sightlines and popping.
- [ ] Report peak active instances, shared performance and trace checks. Obtain owner review on a ride.

## Comments

### 2026-11-03

Filed from the owner's notes. It waits on V3, so it runs only after the owner has chosen to stay in Godot.

### 2026-12-12

Rescoped after the two V3 rides. Follow the [shared rollout checks](../docs/V3-ROLLOUT.md).

### 2026-12-12 — Contract locked

Instance colours, the lamp cap, V6's light mode and openings from V14's fields are approved. The curb trees are out.

### 2026-12-12 — Built, headless

`game/scripts/street_detail.gd` is the provider and `game/scripts/street_kits.gd` the kits. `seattle.gd` attaches it to the V12 cells.
README, "Street kits (V7)", has the rules, the figures and the limits. The test is `game/tools/test_street_detail.gd`, the
`street_detail` step of `tools/validate.sh` (city mode, 15 to 18 s).

The second and third boxes rest on that test:

- **Re-entry, seams, exclusions.** The first place's 29 cells come back the same to the bit after three other places. No site ID is in
  two tile files and no piece stands twice. Uncertain sites have nothing at their foot. Without the data nothing is registered.
- **Draw calls.** At most 6 a cell: 5 in 37,817 of the city's 51,280 cells, 6 in 3,637. That is before shadows and fading.
- **Lamps.** At most 8 lights, the nearest, at the junction and among 64 lamps put in one cell. Windows, signs and lamps follow a `light` in
  `Settings.values` and `Settings.changed` both ways.

Rides: the city's 21 runs on skis and on the board are byte-identical to d77f0a0's with the cells forced on.

**V14's data gained a field.** A site's `normal` is its whole wall's, straightened by up to 0.1 m, and the shader counts windows
from each edge's own normal. Fronts worked out from `normal` were off the drawn windows by 0.56 m at the 95th percentile and 1.9 m at
most, and 172 of 2,890 had an edge inside a window. `57_street_sites.py` now also writes `face`, that edge's normal. With it
the slip is 0 at the 95th percentile, and 11 of the 2,890 still have an edge in a window, mostly where a tower stands flush on its podium. The
sites, their IDs and every other field are as they were. Sites built before this have no `face`, so `format_version` is 2 (below).
The main checkout needs `make city FROM=57` (about 80 s) after the merge.

For a display and the owner, so these boxes stay open:

- Nobody has seen this in the game. CPU renders on the building meshes and the terrain showed the fronts, porches, signs, fire escapes and lamps
  on their walls and on the ground. Look at the three shaders, the fades, popping and drift clipping.
- **The lamp cap, 8, is a choice and not a measurement.** The task asks for one from a dense junction's timing. `LAMP_CAP` in `street_detail.gd`.
- Signs aren't checked against tree crowns. V14 doesn't look at trees either.
- Frame time at High and Ultra, close up and at 300 m, and the fast approach, reversal and free ride.

`game/v3/winter.gd` has the kits stand down (`StreetDetail.stood_down`) while the V3 study runs, so its street isn't drawn twice.
The winter trees' cells stay.

Left out: V3's windrows, overhead wires, cars and benches.

Checks, on an M3 Pro, with no display:

- `tools/validate.sh quick`: `validate: ok (quick) in 118 s, load 11.48`.
- `tools/validate.sh --only visual_cells,facades,street_detail`: `validate: partial: 3 steps passed in 34 s, load 9.36`.
- `tools/validate.sh --only snow,settings,start_check,free_ride,walker`: `validate: partial: 5 steps passed in 213 s, load 15.91`.
- `tools/check_copies.py`: 67 copies in 73 places. `tools/tracker.sh check`: `tracker: ok (128 tasks)`. `check_scenes.py`: ok.
- `tools/ride_trace.sh diff`: `same` for `city_ski.trace` and `city_snowboard.trace`, 21 of 21 each.
- The test was run on broken copies too, and failed each time: no wait for a worker's task, no wait in `cancel()`, no cap on the lamps, empty cells
  left holding a slot, and uncertain sites dressed.

### 2026-12-12 — Reviewed and merged to the rollout branch

- **No piece pops in (R1).** The walls' trim, the glass and the roof pieces fade from 120 to 160 m. A cell comes up at 160 m, so
  its pieces start from nothing. They faded to 192 and 170 m before, and a cell came up partly opaque. The test checks every batch.
- **Lamps and windows at the blue hour alone,** as in V3, and not in the morning. They follow the map's `CityLight` node, so they
  stay off while a study holds the day.
- **`format_version` is 2.** The game refuses files without `face`, or with a tile entry that has no whole mask, and the warning names
  `make city FROM=57`.
- **With the winter trees.** They share the cells' cap of 160. At the four places both hold 76 cells at most, and the cap leaves none
  out. Nothing has measured them together in motion.
