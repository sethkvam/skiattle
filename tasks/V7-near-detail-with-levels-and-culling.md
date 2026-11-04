# V7: Detail up close, with detail levels and culling we build

State: open
Status: blocked
Lane: Look
Needs: V3
Branch: -

## Task

A skier sees streets from a metre up at speed, and today those streets are boxes on snow. Add detailed near views: door
frames, ledges, sills, street furniture, parked cars, lights, signs, wires, and drifts against walls. Godot has no
equivalent of Nanite that we found (V3's comment), so this needs the detail levels, instancing and culling that Unreal
would do automatically: visibility ranges, `MultiMesh` for repeated things, and detail streamed by the rider's position
as the trunks and boughs are.

The map has 276k buildings. The README's Ultra has 1.9 ms to spare at p95 downtown, and High 7.3 ms, as of the owner's
bench of 2026-10-23, so V2's fresh figures set the real budget. Terrain3D keeps every region in memory and on the GPU, so
watch memory as well as frame time.

Detail is for looking at only and has no collider unless a task says so, so that the rider, the spots and the ride tests
don't move. Where detail would look solid to a rider, such as a parked car or a bench, say what happens when a rider
passes through it, because that's the owner's call.

## Touches

New scripts and `game/assets/` models for the detail, `pipeline/` for placing it from OSM, `tools/build_scene.gd`.

## Done when

- [ ] Captures of three streets at a skier's height, before and after, and the same streets from 300 m, showing detail levels change without visible popping at speed.
- [ ] `tools/bench.gd` on the Mac and the desktop stays under 16.7 ms at p95 on the preset V4 names, with frame time and memory in the README.
- [ ] A full `tools/ride_trace.sh` is byte-identical to `main`.
- [ ] The owner has ridden through it on a display.

## Comments

### 2026-11-03

Filed from the owner's notes. It waits on V3, so it runs only after the owner has chosen to stay in Godot.
