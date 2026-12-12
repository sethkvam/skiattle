# From two descents to all Seattle

**Keep snow and light continuous across the map. Spend geometry near the camera.**
A free ride should get the same treatment as a named run. A camera crossing a tile
boundary should see the same tree and doorway on the way back.

## Start here

Run [V9](../tasks/V9-repeat-the-two-descent-comparison.md) now. It makes the evidence
portable and leaves the game unchanged. [V3](../tasks/V3-find-the-looks-ceiling.md)
still needs the owner's motion review, the Windows measurement and a rollout decision.
Compare the straight, fast James Street run with Interlaken's turns, braking and wooded
sightlines. Use the [V4 decision](../tasks/V4-say-what-the-look-should-be.md) to judge
the result. If one layer distracts from skiing, revise that layer before promoting it.

## What the two James Street follow-ups established

Use `78b7730` as the James Street visual reference. The [V3 measurements](../tasks/V3-find-the-looks-ceiling.md)
come from separate uncaptured 60-second runs on M3 Pro, High at 1920×1080.

| Route and last addition | Median ms | p95 ms |
|---|---:|---:|
| James Street · snow · `47ce297` | 8.361 | 11.282 |
| James Street · shops and masonry · `d64f6b5` | 8.731 | 11.787 |
| James Street · entrances, upper floors and roofs · `78b7730` | 8.961 | 11.643 |
| Interlaken · forest · `501b09b` | 8.960 | 12.273 |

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

## Recommended order after review

One task per PR. Follow each file's Needs and the lane rules in [tasks](../tasks/README.md).
The list gives a preferred order within eligible work. It leaves the overnight queue intact.

1. Start [V10 snow](../tasks/V10-seattle-snow-surface.md) and then
   [V11 ski and board contact](../tasks/V11-snow-contact.md). Verify an unmarked slope
   and a restart early. These effects travel with the terrain and player.
   In the City map lane, [V14 sites](../tasks/V14-street-sites.md) can start alongside
   V10 after V3 closes. Establish building, wall and roof ownership before placing props.
2. Build [V12 cells](../tasks/V12-near-detail-cells.md), then prove them with
   [V13 trees](../tasks/V13-stream-winter-trees.md). Existing lidar transforms give
   a known count and location for every replacement. Test camera jumps before adding
   generated detail. Reject any design that scans the full map as the skier moves.
3. Apply [V5 materials](../tasks/V5-real-materials-on-the-city.md), then
   [V7 street kits](../tasks/V7-near-detail-with-levels-and-culling.md). Compare commercial
   and residential blocks against a park where no shops should appear. A missing site
   should leave a convincing plain wall. Follow with [V6 light](../tasks/V6-light-the-city.md).
4. [V8](../tasks/V8-one-look-across-the-game.md) checks the combined Seattle build.
   Then prioritise [V16 ski areas](../tasks/V16-resort-winter-pass.md) over
   [V15 optional effects](../tasks/V15-optional-lighting-trials.md). Coordinate shared
   files even across lanes. Spend GPU time only on a visible, measured gap.

## Architecture handoff

1. **V14 supplies geometry.** Replace the 16 m route samples with stable building,
   wall and roof IDs, usable spans, orientation, slope and clearance. Flag uncertain
   edges. Give a roof crossing a cell boundary one owner. Preserve real entrances.
2. **V5 supplies the window layout.** Choose finishes from original attributes before
   tinting. Share bay width, origin, floor spacing and opening positions with V7.
   The demo uses 3.4 m masonry floors and 4 m curtain walls. Applying the masonry
   grid everywhere can land a balcony between windows.
3. **V7 builds in two passes.** First place the shop and entry kits. Check projected
   depth against the sidewalk, signs against tree crowns and neighbouring shop choices
   across cells. Then attach stairs and balconies to supported openings and group roof
   features by building. Skip uncertain placements independently so a missing roof
   leaves the shop intact. Keep all additions visual.
4. **V8 reviews the combined result.** Revisit both reference frames, an elevated
   roof view and an off-route block. Keep silhouettes visible farther than display
   props. Check transitions from both directions, with the new trees active.

## Handoff between agents

- Keep the isolated V3 launcher as a reference. Production code must run from normal
  scene setup without a course, scripted pilot, scratch saves or local lookdev files.
  Compare the production path directly. A recording of the launcher alone proves only V3.
- V12 and V14 must agree on world X/Z in metres, origin, cell size, floor division for
  negative coordinates and a stable source ID. Put these in versioned metadata. Test
  both sides of zero and a seam. V7 checks compatibility before loading. A provider
  owns its nodes and releases them on eviction. Keep fallback trees and walls available.
- Protect the ride. Leave terrain heights, gameplay random streams, collision files,
  course geometry, rider and pilot alone. Preserve authored landmarks and entrances.
  Put presentation behind the existing preset controls and document the fallback.

## Evidence with each change

Follow [the repository gate](../AGENTS.md). Run quick and the affected steps for code.
For V9, validate the runner itself. For data and infrastructure, use the fixtures and
bounds in the brief. For visible work, include the following in the PR and README.

- Record commits, build inputs, adapter, preset, light, route, camera, resolution and
  exact reproduction commands. Compare the same views before and after. Include one
  off-route location so success cannot depend on the two V3 corridors.
- Run game/tools/bench.gd on a display and time an uncaptured moving pass separately
  from recording. Report load, median, p95, worst ten-second p95, memory, active counts
  and visible hitches. Repeat noisy comparisons. Aim for 14 ms on M3 Pro High 1080p.
  Check p95 below 16.7 ms on Mac and Windows. If over, reduce the most expensive visible
  layer, repeat and report the tradeoff. Leave unavailable hardware and owner checks open.
- Record comparable main and candidate runs with tools/ride_trace.sh record in separate
  directories. Require tools/ride_trace.sh diff to show byte-identical full traces for
  V5–V8 and V16, and check the affected maps for other runtime changes. Investigate any
  divergence before expanding coverage. Retain raw evidence outside git.
