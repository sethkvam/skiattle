# V7: Dress nearby Seattle streets from validated sites

State: open
Status: blocked
Lane: Look
Needs: V12, V14, V5
Branch: -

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
- [ ] Test cell re-entry and seams for stable placement, no duplicate instances and no dressing of excluded sites. Missing data falls back to plain facades. The test is a step of `tools/validate.sh`.
- [ ] In the same test, check draw batches per cell, the lamp cap at a dense junction, and lamps and windows through a change of light in both directions. Report the draw calls per cell.
- [ ] Compare three streets close up and at 300 m. Record a fast approach, reversal and a free ride across a junction. Check doors, drift clipping, sightlines and popping.
- [ ] Report peak active instances, shared performance and trace checks. Obtain owner review on a ride.

## Comments

### 2026-11-03

Filed from the owner's notes. It waits on V3, so it runs only after the owner has chosen to stay in Godot.

### 2026-12-12

Rescoped after the two V3 rides. Follow the [shared rollout checks](../docs/V3-ROLLOUT.md).

### 2026-12-12 — Contract locked

Instance colours, the lamp cap, V6's light mode and openings from V14's fields are approved. The curb trees are out.
