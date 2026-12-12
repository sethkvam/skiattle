# V3: Find the look's ceiling on a Pioneer Square descent

State: open
Status: ready-for-agent
Lane: Look
Needs: V4
Branch: -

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

- [ ] Document how to launch the isolated scene and repeat the baseline and prototype rides from a clean checkout with linked data.
- [ ] Compare 60 seconds of gameplay before and after on the identical route at High, including blue hour. Show the other two lights and check the snow, turns and detail transitions in motion.
- [ ] Pair current and prototype captures at skier height and from Kerry Park on Medium, High and Ultra.
- [ ] Report median and p95 frame times, each addition's cost, memory use and load time on the M3 Pro and Windows desktop. Record hardware and settings, and identify any stretches missing 60 fps at 1080p on Mac High. Time separately from video recording.
- [ ] Explain what limited the result and estimate the work and performance cost of extending it across Seattle, including procedural placement and levels of detail.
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
