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

The V3 notes record High 1080p p95 of 11.282 ms on James Street after the snow pass
and 12.273 ms on Interlaken after the forest pass on M3 Pro. These are different scenes.
Neither measures the combined city. The latter leaves about 1.7 ms to the 14 ms aim
on that ride. The 500 nearby trees are a visual reference, not a per-cell allowance.

## Recommended order after review

One task per PR. Follow each file's Needs and the lane rules in [tasks](../tasks/README.md).
The list gives a preferred order within eligible work. It leaves the overnight queue intact.

1. Start [V10 snow](../tasks/V10-seattle-snow-surface.md) and then
   [V11 ski and board contact](../tasks/V11-snow-contact.md). Verify an unmarked slope
   and a restart early. These effects travel with the terrain and player.
   In the City map lane, [V14 sites](../tasks/V14-street-sites.md) can start alongside
   V10 after V3 closes. Find out where the data supports street dressing.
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
