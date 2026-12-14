# V3: Find the look's ceiling on a Pioneer Square descent

State: open
Status: ready-for-human
Lane: Look
Needs: V4
Branch: chore/v3-rollout-review

## Task

Build a playable test of [the approved look](V4-say-what-the-look-should-be.md) in Godot Forward+.
Choose an existing downhill approach into Pioneer Square. Record the start, route and camera so another
checkout can repeat it. Capture today's ride first. Dress one focal block fully and carry the treatment
across the adjoining blocks far enough to judge the transition at speed. Use the real rider and chase camera.
The earlier prototypes are visual references. Keep the scene reproducible without untracked lookdev files.

- Start with snow. Show the slope in shade with surface variation, banks against walls and parked cars,
  tracks that remain through the ride and powder kicked up on turns. Keep these effects visual.
- Give the first floors depth with recessed windows, doors, awnings, brick, stone, glass and warm shopfronts.
  Add snow-laden trees, lamps, signs and wires along the route. Preserve clear sightlines through turns.
- Match the violet skyline and peach horizon at blue hour. Check the same route in clear morning light and
  overcast snowfall. Simplify distant detail and check for visible changes as the rider approaches.
- Measure snow, facades, street detail and lighting separately on the same route. Aim for 14 ms at High
  on the M3 Pro at 1080p. If an expensive effect addresses a visible gap, compare it on and off at Ultra.
  Defer citywide GI, an engine comparison and rollout until the owner reviews the ride.

## Touches

A new scene and `game/assets/` materials for the route, shaders and a repeatable capture script. Nothing in the rider, the autopilot or the
ride tests, and no change to the shipped scene or defaults.

## Done when

- [x] Document how to launch the isolated scene and repeat the baseline and prototype rides from a clean checkout with linked data.
- [ ] Compare 60 seconds of gameplay before and after on the identical route at High, including blue hour. Show the other two lights and check the snow, turns and detail transitions in motion.
- [x] Pair current and prototype captures at skier height and from Kerry Park on Medium, High and Ultra.
- [ ] Report median and p95 frame times, each addition's cost, memory use and load time on the M3 Pro and Windows desktop. Record hardware and settings, and identify any stretches missing 60 fps at 1080p on Mac High. Time separately from video recording.
- [x] Explain what limited the result and estimate the work and performance cost of extending it across Seattle, including procedural placement and levels of detail.
- [ ] The owner has watched the ride and decided whether to roll out the look to V5–V8 or revise the slice. Leave unavailable display or hardware checks unticked with reproduction steps. Hand off as `ready-for-human` and keep V3 open until reviewed.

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

### 2026-12-12

V4 closed with the owner's approval. The playable descent replaces the still-only block comparison.
Keep V4 in Needs for the decision record. V5–V7 still wait for V3 to close.

### 2026-12-12 — First playable pass

On the M3 Pro, Godot 4.7.2 Metal Forward+, High at 1920×1080, one uncaptured minute per
stage in order. Wall times exclude the countdown. Memory is Godot's end-of-run counters
in decimal MB. See README, “James Street in blue hour”, to reproduce.

| Cumulative stage | Median ms | Change ms | p95 ms | Load s | Static MB | Video MB |
|---|---:|---:|---:|---:|---:|---:|
| Original | 9.415 | — | 11.241 | 11.188 | 2775.7 | 3416.6 |
| Snow and tracks | 9.728 | +0.313 | 11.572 | 11.579 | 2779.3 | 3417.2 |
| Street pieces | 9.846 | +0.118 | 11.646 | 11.213 | 2780.3 | 3417.4 |
| Blue hour and lamps | 8.023 | -1.823 | 10.109 | 11.235 | 2779.6 | 3419.5 |
| Facades | 8.667 | +0.644 | 10.317 | 11.205 | 2779.8 | 3419.5 |
| Distance haze | 8.701 | +0.034 | 10.539 | 11.203 | 2779.8 | 3419.5 |

All six passes reached 1,026.78 m of the 1,272.24 m course at 60 seconds. The highest final
segment p95 was 10.77 ms at 40–50 s. No segment p95 exceeded 16.67 ms. Individual frames
can still miss. Dusk switches off the shadow-casting sun. Small differences need repeat runs.
The separate 30 fps video matches the route within one physics tick. Medium, High and Ultra
each have six paired chase views and a Kerry Park pair. Morning and snowfall have High stills.
The local review page is under `.work/v3/index.html` in the originating worktree.

The limit here is content. Check the rider against dark snow, track breaks over crests,
repeated fir silhouettes and buried cars on steep grades. The 66 ray-placed shop fronts
are illustrative. A city pass needs intersection exclusions, slope-aware placement, varied
kits and batches split by tile with distance culling. Budget roughly 4–7 weeks for those
tools, assets and route checks, an estimate from the V4 studies. Aim to keep visible detail
within the measured corridor density. Allow 1–2 ms for nearby pieces and materials as a
planning budget, then measure dense intersections before expanding. This one ride cannot
predict whole-city memory. No extra GI or reflection passes were warranted.

Local checks after rebuilding the stale city scene with `make city-scene`:
`validate: ok (quick) in 115 s, load 9.67` and `validate: partial: 1 steps passed in 28 s, load 8.88`
(ride_mode). The display runs exercise the separate launcher. Windows timing, continuous motion
review across lights and owner approval remain open. Keep the rollout blocked.

### 2026-12-12 — Second playable pass

Each groove follows its own terrain samples. Cars follow the curb pitch, with steep sites skipped.
17 nearby lidar conifers use layered crowns. The blue-hour fill makes the rider easier to see and
reduces the contrast around the lamps. Check that tradeoff and the remaining regular branch shapes.

The local `.work/v3b/Four-views.mp4` has first and second dusk passes above morning and overcast.
All three new recordings have 1,800 frames each. Sampled frames at 10, 30 and 50 seconds. Continuous
owner review and Windows timing remain open. The preset pairs above are from the first pass.
On the same Mac at High, the separate 60 s dusk run reached 1,026.78 m again. Load 10.245 s,
median 7.868 ms, p95 11.127 ms, highest segment p95 11.527 ms, static 2,782 MB and video
3,420 MB. One run per version cannot establish a speedup. Quick gate passed in 92 s
(`validate: ok (quick) in 92 s, load 5.67`). The final crown change was exercised in the display runs.

### 2026-12-12 — Third playable pass

James Street now has 66 shop fronts with three canopy treatments and varied bay counts, and
175 terrain-fitted drifts (44,800 triangles). Upper floors take their window pattern from the
facade colour. The layouts illustrate a possible streetscape. They can repeat and do not
reconstruct the actual businesses. Check door clearance and the edge of the banks on steep grades.

The local `.work/v3c/Four-views.mp4` pairs second and third dusk passes above the new morning
and overcast rides. All five logged positions per recording matched the previous blue-hour pass.
The separate M3 Pro High benchmark reached 1,026.78 m after 60 s. Load 10.385 s, median 8.125 ms,
p95 11.414 ms, highest segment p95 11.791 ms, static 2,809 MB and video 3,421 MB. The change
from pass two is within a fraction of a millisecond in this sample. No repeated timing trials.
Quick gate passed (`validate: ok (quick) in 100 s, load 7.55`). The final drift colour adjustment
was checked in the display runs. Windows timing and owner review remain open.

### 2026-12-12 — Fourth playable pass, snow

Each ski draws a shaded cross-section, with raised lips and a separate powder plume. Shallow
wind ridges give a speed reference in the shade. The near-camera fade sinks the lips on crests.
Watch for seams on sharp transitions and judge the sense of speed. James Street is mostly straight,
so the recording gives limited evidence for sustained carving or braking. The effects are visual.

Local review files in `.work/v3snow/` are `Ski-detail.mp4` (third pass left, fourth right)
and `Four-views.mp4` (the same pair above morning and overcast). Both are 60 s at 30 fps.
All five logged positions in each light matched the third dusk pass. Sampled the recordings
including the 97 km/h crest. Owner review in motion and Windows timing remain open.

High at 1080p on M3 Pro, separate uncaptured run, 1,026.78 m after 60 s. Load 10.044 s,
median 8.361 ms, p95 11.282 ms, highest segment p95 11.685 ms, static 2,810 MB and video
3,421 MB. Excluded an earlier timing run that overlapped recording. One run per revision
cannot resolve the small cost difference. Gate: `validate: ok (quick) in 101 s, load 10.10`.

### Interlaken snow stress test (12 December)

Replace `play` with `carve` in the README's V3 command. The 60 s High dusk capture at
1080p and 30 fps follows the ravine for 621 of 644 m. No fallen ticks. Its 60 one-second
samples match the headless stage 0 carve run for rounded distance, speed and input counts.
Earlier steering patterns led to falls on the approach. Keep the extra steering within
145–240 m, clear of the narrow footway. The standard pilot supplies all braking.

At 18–24 s the demo recorded 57 left and 101 right ticks past 60% steering on snow
with brakes released, against zero in either direction for `carve plain` (headless).
Speed fell from 61 to 35 km/h at 25–30 s. The minute includes 1,132 braking ticks
at 60 Hz. These are input counts, not measured edge angles. Reviewed sampled frames
for the twin cuts, lean and powder. The trees still use the game's simple geometry.
This second course supplements the James Street review. No new timing claim.

Gate: `validate: ok (quick) in 107 s, load 9.71`.

### Interlaken forest (12 December)

The ravine now gets a separate forest pass at stage 2 and up. On this Seattle build it
replaces 240 evergreens and 260 bare trees near the route. The 60 s High dusk recording
matches the previous 60 one-second input summaries and all six logged positions exactly.
Checked the approach, both edges of the linked turns and the opening onto the skyline
at frames 320, 590, 664 and 1330. Snow breaks into separate boughs and the skyline shows
through the forks. Close tips are still angular. Only the Interlaken demo has this pass.
The default game and the original James Street slice keep their own trees.

Gate: `validate: ok (quick) in 107 s, load 8.76`.

Uncaptured High 1080p on M3 Pro, one minute at dusk. Load 10.343 s, median 8.960 ms,
p95 12.273 ms, highest segment p95 12.677 ms. Windows remains unmeasured.

### 2026-12-12 — Rollout handoff

[Map-wide plan and agent briefs](../docs/V3-ROLLOUT.md). V9 can prepare portable
comparisons now. The rollout still waits for the open checks above. V10 and V11
own snow, V12 and V13 own streaming and trees, V14 supplies sites to V7, and V8
reviews the combined city before the optional lighting and resort passes.

### James Street shop fronts and masonry (12 December)

The stage 5 dusk ride now uses 23 street batches for the same 66 shop sites (18 before).
Compare frames 270 and 525 of a fixed 30 fps capture. The first shows different shops on
opposite sides. The second shows segmental arches on the brick side and square panes on
the pale side. Selecting arches after tinting the wall made the pale buildings too similar,
so the final shader reads the original vertex colour. Street signs use shared TextMesh
geometry and the displays use opaque silhouettes. Branches can obscure the hotel sign.
V14 and V7 still need to check clearance and replace the route samples with real sites.
The facade shader is shared with the Interlaken demo. The normal game is unchanged.

Quick passed in 101 s before the final colour threshold change. The display capture tests
the final shader directly. Windows and owner motion review remain open.

All five logged positions match the previous James Street dusk capture. Both movies
contain 1,800 frames. Uncaptured High 1080p on M3 Pro, 60 s to 1,026.78 m. Load 10.220 s,
median 8.731 ms, p95 11.787 ms, highest segment p95 12.137 ms, static 2,811 MB and
video 3,422 MB. One pass does not establish the incremental cost.

### James Street entrances, upper floors and roofs (12 December)

Use the standard stage 5 dusk command. At frame 525 the approach shows open steel
stairs to the right and snow on the balconies opposite. The original solid end
panels obscured the flights. The final version uses open bars and diagonal braces.
A single supported level gets a balcony instead of a stair opening.

The 66 shop sites yielded 15 fire-escape stacks, 25 balcony stacks and 49 roof
placements. Several sites can share one roof. Inspected eight elevated views of
the new parapets, chimneys, vents and aerials. The 60 s High recording and the
previous storefront pass match at all five logged positions, 1,800 frames each.
The shop surround projects toward the sidewalk to form a recess. No collision
or walkable interior was added. Individual bays are illustrative and may miss
windows. Corner clearance and full building identity remain for V14 and V7.

High 1080p on M3 Pro without capture, one minute. Load 9.955 s, median 8.961 ms,
p95 11.643 ms, highest segment p95 11.845 ms, static 2,813 MB and video 3,422 MB.
Gate: `validate: ok (quick) in 94 s, load 8.06`. Windows and owner review remain open.

### 2026-12-12 — Wave 0 fixes and the rollout contract

The rollout stacks on `chore/v3-rollout-review`. The approved decisions are in the
[rollout plan](../docs/V3-ROLLOUT.md) and the V5 to V16 briefs. Fixed in the demo:

- `descent.gd` logs positions from the physics tick. James Street and Interlaken each print six checkpoints, at
  600 to 3600, the same to the last digit timed in real time, at a fixed 30 fps and recorded on a display. Each
  recording has 1,800 frames. Earlier recordings logged five. Settings changed while playing go to the scratch
  saves with the rest. The Kerry Park view reaches 300 km, and a still that can't be saved fails the run.
- `facade.gdshader` keeps a room's back wall when the view runs parallel to its side walls or floor.
- `winter.gd` splices the snow into a deep copy of the terrain's material and puts the original back on exit. Setting
  it up four times leaves one splice. Each light sets the same values whichever light came before it.

The table's timings predate these fixes and were not repeated. Windows timing, the comparison in motion and the owner's
decision remain open.

### 2026-12-14 — Windows combined production timing on `your-desktop`

Measured the merged production scene (`db20726`, `main`) on `your-desktop` (`D:\dev\skiattle`, RTX 4070 SUPER, Ryzen 7 5800X3D,
Windows 11, Godot 4.7-stable Vulkan Forward+, `.tools/windows.env` sourced, output on `D:`):

- `SKIATTLE_WINDOW=fullscreen python3 -I tools/v3_compare.py --production`: James Street 2.747 ms median / 3.931 ms p95 (load 19.08 s, 2,845 MB static, 3,647 MB video); Interlaken 3.124 ms median / 4.427 ms p95 (load 18.87 s, 2,843 MB static, 3,646 MB video); 1,800 frames each, 0.00 m drift.
- `bench.gd` all stops p50 / p95: Low 1.85 / 2.21, Medium 2.64 / 3.10, High 2.42 / 3.22, Ultra 3.09 / 4.73 ms (all `< 16.7 ms`).

Box 4 remains unticked only because stage-by-stage V3 additions were timed on M3 Pro rather than separately on Windows; in-motion review and owner decision (Boxes 2 and 6) remain open.
