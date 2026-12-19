# From two descents to all Seattle

**Keep snow and light continuous across the map. Spend geometry near the camera.**
A free ride should get the same treatment as a named run. A camera crossing a tile
boundary should see the same tree and doorway on the way back.

## Start here

Compare the straight, fast James Street run with Interlaken's turns, braking and wooded
sightlines. Use the [V4 decision](../tasks/V4-say-what-the-look-should-be.md) to judge
the result. If one layer distracts from skiing, revise that layer before promoting it.

## What the two James Street follow-ups established

Use `9952343` as the James Street visual reference. The [V3 measurements](../tasks/V3-find-the-looks-ceiling.md)
come from separate uncaptured 60-second runs on M3 Pro, High at 1920×1080.

| Route and last addition | Median ms | p95 ms |
|---|---:|---:|
| James Street · snow · `42d5e0f` | 8.361 | 11.282 |
| James Street · shops and masonry · `a1c2b56` | 8.731 | 11.787 |
| James Street · entrances, upper floors and roofs · `9952343` | 8.961 | 11.643 |
| Interlaken · forest · `7df9d22` | 8.960 | 12.273 |

Both latest route measurements are below the 14 ms aim. Single runs cannot isolate
the cost of each addition or predict the combined city. Use the counts below and
Interlaken's 500 trees to reproduce the look. Size cell budgets from measurements in V8.

- **Street level.** At frame 270 of the 30 fps dusk capture, compare the café awning
  and pendant lights with the bookshop shelves opposite. Keep projecting signs,
  curtained hotel windows, illuminated entries and snow on the cornices. The 66 sites
  share 23 batches. The door sits 0.55 m behind the display line. The original wall
  stays intact and the decorative door offers no entry.
- **Upper floors.** At frame 525 compare the brick arches, rectangular industrial
  panes and stone surrounds. Open rails reveal the diagonal steel stairs. The demo
  placed 15 fire-escape stacks and 25 balcony stacks. A lone landing gets a balcony.
- **Roofline.** Inspect from above and on a downhill approach. The demo placed
  49 groups of parapets, paired chimneys, vents and aerials. Several groups can
  share a roof. Preserve variation without repeating equipment at every storefront.

## Architecture handoff

Use the James Street views above to judge V7. Preserve plain ground on Low and Medium.
For the original rollout, V5–V16 targeted `chore/v3-rollout-review`. V3 needs the
owner's motion review and Windows measurements. Keep Windows data, captures, caches
and temporary files on D:.


Keep authored landmarks and entrances recognizable. Check a residential block, a
commercial block and a park. Check the fallback with a missing site. Inspect roof
silhouettes from above and transitions from both directions with trees active.

### Building attributes

Checked on 2026-12-12 with trimesh 5.1.1 and Godot 4.7.2, headless, on a triangle and on a copy of the largest
building tile (349,720 vertices). Every colour and UV came back from Godot unchanged.

- Use `trimesh.visual.TextureVisuals(uv=...)` and set `visual.vertex_attributes["color"]` to the RGBA bytes. trimesh then
  writes both `COLOR_0` and `TEXCOORD_0`. Setting `uv` on a colour visual writes no `TEXCOORD_0` and gives no warning.
- trimesh writes `1 - v`, so pass `1 - v` to have Godot read `v`.
- Strip the material in `tree_postprocessor`. With one, trimesh reloads the glb as a texture visual without
  `vertex_colors`, which `90_preview.py` reads. `flat_shaded()` has to carry the UVs through its vertex split too.
- Each channel is a float32, exact for integers up to 2^24. OSM way IDs reach 1,568,982,153 in `buildings.gpkg` and
  neighbouring ones merged in the test. Split the ID over both channels, such as the low 16 bits in U and the class
  and high bits in V. 481 rows have no way ID and need one assigned the same way on every build.
- A UV turned Godot's vertex compression off for that tile: 16 bytes a vertex became 32. Over the city's 11.9 million
  building vertices that is about 191 MB. V5 measures the real cost and reports it.
- `check_scenes.py` doesn't hash the building glbs, and `50_export_engine.py` rewrites `game/manifest.json` without its
  courses until `51_runs.py` adds them. `make city FROM=50` runs the steps in order through to the scene.

## Handoff between agents

- Keep the isolated V3 launcher as a reference. Production code must run from normal
  scene setup without a course, scripted pilot, scratch saves or local lookdev files.
  Compare the production path directly. A recording of the launcher alone proves only V3.
- Protect the ride. Leave terrain heights, gameplay random streams, collision files,
  course geometry, rider and pilot alone. Preserve authored landmarks and entrances.
  Put presentation behind the existing preset controls and document the fallback.

## Evidence with each change

- Record commits, build inputs, adapter, preset, light, route, camera, resolution and
  exact reproduction commands. Compare the same views before and after. Include one
  off-route location so success cannot depend on the two V3 corridors.
- Run game/tools/bench.gd on a display and time an uncaptured moving pass separately
  from recording. Report load, median, p95, worst ten-second p95, memory, active counts
  and visible hitches. Repeat noisy comparisons. Aim for 14 ms on M3 Pro High 1080p.
  Check p95 below 16.7 ms on the Mac and on `your-desktop`. If over, reduce the most expensive visible
  layer, repeat and report the tradeoff. Leave unavailable hardware and owner checks open.
- Record comparable main and candidate runs with tools/ride_trace.sh record in separate
  directories. Require tools/ride_trace.sh diff to show byte-identical full traces for
  V5–V8 and V16, and check the affected maps for other runtime changes. Investigate any
  divergence before expanding coverage. Retain raw evidence outside git.
