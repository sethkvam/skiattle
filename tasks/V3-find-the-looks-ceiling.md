# V3: Find the look's ceiling on one city block

State: open
Status: needs-info
Lane: Look
Needs: -
Branch: -

## Task

The owner, 2026-11-03: *"I'm interested in what exactly godot's ceiling looks like. current state is already a
bit far below my hopes and visions."*

We can't yet tell the engine's limit from ours, because the game hasn't approached the engine's limit. Every
ordinary building is a flat-shaded box from an OSM footprint and a lidar height, coloured by one 57-line shader
(`shaders/building.gdshader`) that paints a regular window grid and white roofs. The city has no image textures
on its walls, roofs whose snow is one albedo and one roughness, and no global illumination on the default High
preset (only Ultra turns on screen-space indirect light). The captures show no street furniture. `README.md` records those window grids as regular, "not each
building's real pattern". So today's pictures show our content, not Godot's ceiling.

Dress one block as far as Godot's Forward+ renderer can take it, keep it at 60 fps, and look at it. Pioneer
Square or First Hill would do, since a skier sees them close up. Try, and measure each:

- walls with real materials: tiling PBR brick, stone and glass with normal maps, weathering and window
  variation, and sculpted detail on the near facades;
- a snow material with sparkle, subsurface tint, drifts against walls, and ski tracks;
- street furniture, parked cars, lights, signs and wires;
- light: SDFGI or VoxelGI, volumetric fog, screen-space reflections, an overcast or dusk grade, and 4.7's HDR
  output and `AreaLight3D`;
- the far city: how much of this survives at distance, since the map holds 276k buildings.

Then do the same block in Unreal, only if this result doesn't satisfy the owner, using the same meshes, so that
the comparison is one block in both engines rather than a rewrite. Nanite's and Lumen's support on Apple Silicon
is narrower than on a PC, so that test belongs on the Windows desktop, and the owner's Mac's result has to be
checked too.

## Touches

A new scene and `game/assets/` materials for the block; `shaders/`. Nothing in the rider, the autopilot or the
ride tests, and no change to the shipped scene until the owner has chosen.

## Done when

- [ ] Captures of the block on Medium, High and Ultra, from a skier's height and from Kerry Park's distance, beside the same views today.
- [ ] A frame-time table for the block on the Mac and the desktop, with each addition's cost.
- [ ] A short written verdict: what limited the result (engine, content or time), and what the rest of the city would cost at that quality.

## Comments

### 2026-11-03

Needs the owner first: what the vision looks like, ideally a few reference images or games, and whether stylised
or photoreal is the aim. `needs-info` keeps it off the dispatcher's list until then. Set it to `ready-for-agent`
with those answers in the task.
