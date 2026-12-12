# V5: Give Seattle facades distinct materials

State: open
Status: blocked
Lane: Look
Needs: V3, V9
Branch: -

## Task

Port the V3 facade shader to ordinary Seattle buildings. Select brick, stone, glass
and painted finishes deterministically from available building data. Keep unknown styles
neutral. Preserve authored landmarks, vertex alpha for walker.gd, the 3.4 m climb grid
and box filtering at distance. V10 owns snow and V7 owns actual street geometry.

Use the original wall colour before tinting to distinguish segmental brick arches from
square industrial glazing. Keep stone surrounds on narrow residential bays. Publish the
window layout for V7, including the wall origin, bay width, floor pitch and sill offsets.

## Touches

game/shaders/building.gdshader, game/v3/facade.gdshader, materials, pipeline/90_preview.py.

## Done when

- [ ] Compare arches, square panes and stone surrounds at James Street frame 525. Verify V7 can reproduce opening centres on masonry and curtain walls.
- [ ] Check style decoding and floor spacing on fixtures. Pass walker and document any CPU preview difference.
- [ ] Compare Kerry Park and three distinct streets including a climbable wall, a landmark boundary and a long oblique view. Check repetition and shimmer in motion.
- [ ] Record shared performance and trace checks. Obtain owner display review.

## Comments

### 2026-11-03

Filed from the owner's notes. It waits on V3, so it runs only after the owner has chosen to stay in Godot.

### 2026-12-12

Rescoped after the two V3 rides. Follow the [shared rollout checks](../docs/V3-ROLLOUT.md).
