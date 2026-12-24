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

@@BOXES@@

## Comments

@@COMMENTS@@
