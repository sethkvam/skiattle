# V19: Photographed light, scanned surfaces and a camera's own steps, on every map

State: open
Status: ready-for-human
Lane: Look
Needs: V8, V16
Branch: feat/aaa-rendering-pipeline

## Task

The owner's words, 2026-12-21: "Upgrade the entire rendering pipeline to AAA standards. Implement HDRI-based image lighting,
physically based materials with normal and roughness maps, realistic contact shadows, atmospheric depth, physically accurate
reflections, cinematic tone mapping, subtle bloom, temporal anti-aliasing, velocity-based motion blur, and any other relevant
post processing techniques. Apply these consistently across every object in the scene. Preserve gameplay and optimise for
real-time performance."

No height, collision or ride changes. The rider's figure and the street kits' shapes belong to other threads.

## Touches

game/scripts/city_light.gd, lens.gd, settings.gd, snow_surface.gd, snow_contact.gd, winter_trees.gd, tree_crowns.gd, lodges.gd,
blossoms.gd, needle.gd, look.gd, seattle.gd, resort.gd, game/shaders/, game/assets/sky, game/assets/textures,
pipeline/58 to 61, import_settings.py, meshkit.py, 50_export_engine.py, tools/godot.sh, their tests and the README.

## Done when

- [x] Every map is lit by a photographed sky, and everything drawn on it (ground, buildings, landmarks, bridges, stadiums, trees, water, mountains, lodges,
  lifts, jumps, markers) wears a surface with normals and roughness, in the same light, haze and film curve.
- [x] The steps' own checks pass: `one_look`, `city_light`, `settings`, `snow`, `snow_contact` (three), `facades`, `winter_trees`, `street_detail`, `features`,
  `banked_slalom`, `check_copies.py`, `test_building_id.py`.
- [x] No ride moves: the same ride with the winter pass and without it (`resort_winter_same`, `snow_contact_same`), and every run on skis at its baseline.
- [x] The bridges' collision is the same face for face after their mesh is cut into tiles.
- [x] What each preset costs on the desktop is in the README.
- [ ] The Mac: time High and Ultra there, and look at the picture under Metal.
- [ ] Watch a ride in motion on each map, on High and on Ultra.

## Comments

### 2026-12-23: Built and measured on Windows

README: "The rendering pipeline (V19)" has what is drawn, how, from what, and what it costs. The commits before `a8364be` call this task V18, an id another
branch had taken first.

Fails on this desktop, before this branch as well as on it:

- `tools`: Windows can't link a folder without the right to, and one of its checks reads a path with a forward slash.
- `resort_events` (two lines) and `resort_winter` (one, I-5's count of trees): the desktop's Crystal is an older, partial build (README, "Running it").

What to look at first, and what I would do next:

1. **The Mac.** Everything here was tuned on an RTX 4070 SUPER. The README has an estimate, not a measurement. If High is too slow, its screen-space reflections and ambient
   occlusion are the first to go down a step (`settings.gd`).
2. **Whether the look is the one you want.** AgX keeps bright snow from burning out and takes some of the old picture's saturation with it. `city_light.gd` holds each light's exposure.
3. **The rider** is still the plain figure, and now the least finished thing on the screen. Another thread has it.

After the merge, in the main checkout: `50_export_engine.py --buildings-only` (about 1 min), then `make import` (about 90 s, which also cuts the bridges and mountains into tiles). No
scene needs building again.
