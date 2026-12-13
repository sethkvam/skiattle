# V5: Give Seattle facades distinct materials

State: open
Status: blocked
Lane: Look
Needs: V3, V9
Branch: -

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
- [ ] Check style decoding, floor spacing and `facade_layout.gd`'s opening centres on fixtures, in a step of `tools/validate.sh`. Pass walker and document any CPU preview difference.
- [ ] Export every building with its class and ID. Two builds give the same IDs, each ID reads back exactly in Godot, and `COLOR` matches the previous export on every vertex. Report building vertex memory before and after.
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
