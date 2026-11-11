# Engine choice

**Decision: Godot 4.7 with the Terrain3D GDExtension.** Both are C++, both are MIT
licensed, and the full map is built, imported and verified in this setup today.
Unreal Engine 5 is the stronger engine for a funded team chasing AAA visuals. The
master data is engine-neutral (GeoTIFF + float EXR + glTF), so moving later is a
re-export rather than a redo.

## What the map needs from an engine

| Need | Size in this project |
|---|---|
| Heightfield | 20 × 30 km at 2 m vertex spacing (10,001 × 15,001 vertices), float heights |
| Streaming | 150 terrain regions of 2 × 2 km; 236 building tiles; 276k buildings |
| Precision | ±16 km from the origin |
| Physics | Fast board movement on terrain collision plus trimesh collision for buildings and bridges |
| Licensing | Small team; no revenue share preferred |

## Options

| | Godot 4.7 + Terrain3D 1.0.2 | Unreal Engine 5 | O3DE | Custom (bgfx + Jolt) |
|---|---|---|---|---|
| Language | C++ engine; gameplay in GDScript or C++ via GDExtension | C++ | C++ | C++ |
| Licence | MIT (engine and Terrain3D) | Source-available EULA; 5 % royalty above US$1M gross per product | Apache-2.0 / MIT | bgfx BSD-2, Jolt MIT |
| Heightfield import | Float EXR imported as-is (no 16-bit quantisation); verified pixel-exact | 16-bit PNG/R16; Z scale = range_m × 100 / 512 | Terrain Gem from image gradients | Whatever you write |
| World size | 32 × 32 regions; at 1024 × 2 m that is 65.5 km per side, 3× what Seattle needs | World Partition, effectively unbounded | Terrain sectors | Whatever you write |
| Precision | float32: 2 mm steps at 16 km, fine here; double builds exist but need extensions rebuilt | Large World Coordinates (doubles) built in | float32 | Your choice |
| Physics | Jolt (selected in project.godot); Terrain3D builds collision around the camera | Chaos | PhysX | Jolt |
| Tooling for a terrain-heavy game | Terrain3D sculpt and paint, instancer; smaller ecosystem | Best in class: Landscape, Nanite, Lumen, PCG | Usable, smallest community | None; months of work before gameplay |
| Practical here | Installed; build and verify run headless | Not installed; editor needs ~100 GB and this disk has ~18 GB free | Not installed | No |

## Why Godot for now

- The pipeline already runs end to end in it, and the checks pass in-engine.
  Terrain3D's own `get_height` matches NGS benchmarks to 0.32 m RMSE. Its horizontal
  registration is within 3 cm. All 300 test rays hit the exact building roof.
- Float heights avoid the 16-bit step. At 3× exaggeration the heights span about
  580 m, which would be 9 mm per step in UE's format. That's harmless, but it is
  one more conversion to get wrong.
- No royalty, and the engine source is small enough to patch.

## When to switch to UE5

Switch if the game needs Nanite-density city detail, Lumen lighting, or a large
art team on Unreal tooling. The port path:

1. Convert `data/out/engine/heights.exr` (true scale) × k to 16-bit PNG. Use
   Z scale = (max − min) × 100 / 512 with k applied, and set the landscape actor's
   Z location to the minimum height in cm.
2. Size the landscape to (quads + 1) vertices per side. The 2 m spacing becomes
   landscape X/Y scale 200.
3. Import the glTF building and bridge tiles as they are. They are already in
   metres, and the frame (x east, y up, z south) maps to UE's left-handed Z-up
   with the usual glTF importer conversion.
4. Re-run `game/tools/verify_engine.gd`'s checks as a UE automation test before trusting it.
