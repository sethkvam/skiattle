# V3: Find the look's ceiling on one city block

State: open
Status: blocked
Lane: Look
Needs: V4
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
- [ ] The owner has looked at it and chosen: stay in Godot and roll it out (V5 to V8), or try the block in Unreal. A person checks this, so the task stays open as `ready-for-human`, and V5 to V7 wait on it.

## Comments

### 2026-11-03

Needs the owner's vision first, which is V4.

What Godot has and hasn't, checked on 2026-11-03. [4.7's release notes](https://godotengine.org/releases/4.7/) add
`AreaLight3D`, HDR output on Windows, macOS, iOS, visionOS and Linux under Wayland, and clearcoat that conserves energy,
and don't mention ray tracing, virtual geometry, LOD, SDFGI or VoxelGI. The [priorities page](https://godotengine.org/priorities/)
lists an SDFGI overhaul as a long-term effort, hardware ray tracing as an API first with built-in effects later, and texture and
mesh streaming. In [the ray tracing discussion](https://github.com/godotengine/godot-proposals/discussions/5162), commenters say the
API merged in January 2026 and the built-in renderer doesn't use it yet. Nothing official found ties virtual geometry to the
roadmap; [GodotNext](https://github.com/Legoless/GodotNext/issues/2), a community project, plans it. Check these again when
this task starts, since a newer Godot or a fork could change what a block can reach.
