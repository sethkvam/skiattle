# V15: Measure optional lighting against the approved base

State: open
Status: ready-for-human
Lane: Look
Needs: V8
Branch: feat/v15-optional-lighting-trials

## Task

Revisit V6's expensive candidates only after measuring the combined scene. Rank visible
defects from matched shots. Test the highest-value candidate in one PR, with an off switch.
Consider SDFGI, VoxelGI, volumetric fog, reflections, HDR or area lights. Record why the
others are deferred, including hardware limitations. Keep High and Medium unchanged.

## Touches

game/assets/environment.tres, graphics settings and tests, benchmark notes.

## Done when

- [x] Compare one effect on and off on identical hardware, camera and exposure. Show the defect, effect, memory and frame cost, including a moving view.
- [ ] Keep only a visible improvement within the chosen optional preset budget. A measured rejection with no runtime changes is a valid result. Test fallback on unsupported hardware.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.

### 2026-12-13 — Measured on the Mac and turned down; nothing in the game changed

Six effects were tried over V8's finished look on Ultra. Glow is the only one worth having, and it misses Ultra's frame on Interlaken. The README,
"Optional lighting, measured (V15)", has every figure, the ranked defects, the limits and the commands. `game/tools/trial_light.gd` draws and times the
trials; nothing in the game loads it. `capture_look.gd` was split so the new tool can open its scene and views. No setting, preset, environment, light or test changed.

Glow on the rides, at the blue hour on an M3 Pro at 1920 × 1080, with no other Godot drawing. Each figure is the mean of four passes, in ms:

| Route | Glow | Median | p95 | Frames of the minute over 16.7 ms |
|---|---|---|---|---|
| James Street | off, on | 13.21, 13.77 | 14.95, 15.31 | 20, 27 |
| Interlaken | off, on | 13.64, 14.07 | 16.39, **16.74** | 141, 225 |
| Interlaken, two-level glow | off, on | 13.66, 13.97 | 16.43, 16.63 | 137, 195 |

Glow takes 27 MB of video memory and no static memory. The candidates, best first:

1. **Glow**: lamps and shops look lit. Turned down on cost, and it shows in the streets at the blue hour only.
2. **Area lights in shop windows**: warm snow by the shops, for 3.2 ms on James Street. V7's pool of plain lamps is the cheaper thing to widen.
3. **Volumetric fog**: 0.3 to 0.4 ms and 18 MB. At the one setting tried it draws no cones and turns the violet skyline blue.
4. **Screen-space reflections**: 1.0 to 1.2 ms for patches on a few towers. The bay's reflections need towers that are off the screen.
5. **SDFGI**: 1.5 to 2.7 ms and 341 MB, and the streets go nearly black.
6. **VoxelGI**: 4.5 ms and 547 MB for one 200 m box, baked in 3.5 s where it stands.

HDR output wasn't tried.

The boxes:

1. **On and off: done.** Same stopped frame, same camera and exposure, off before and after; then the two rides in real time and ten seconds of film on James Street.
2. **Keep or reject: half done.** The rejection is made, with no runtime change. Fallback was tested only by forcing Godot's Mobile and Compatibility renderers on this Mac:
   fog, reflections and SDFGI leave the picture as it was with one warning each, while glow and area lights still draw. **No machine that lacks Forward+ was tried, so the box stays open.**

For a person:

- Say whether the box can close on the forced renderers, since nothing ships that needs a fallback.
- `your-desktop` hasn't run any of this. If glow fits there it could be offered as a choice that no preset turns on:
  `trial_light.gd -- --effects glow --ride ravine --passes 2`, then `--ride james`.
- **Ultra by day is over the frame without any effect:** 17.2 ms at the median and 23.4 at p95 on James Street, 20.7 and 27.0 on Interlaken. V8 timed Ultra at the blue hour only.
  It needs a task of its own.
- The Compatibility renderer draws the ski tracks black and the bare trees' bark nearly so. Left alone too.

Checks, on an M3 Pro (last lines):

- `tools/validate.sh quick`: `validate: ok (quick) in 107 s, load 6.93`.
- `tools/validate.sh --only settings,city_light,one_look`: `validate: partial: 3 steps passed in 74 s, load 4.04`.
- `python3 -I tools/check_scenes.py`: `scenes: ok, each built from the files beside it (Seattle 21, baker 45/45, stevens 75/75, crystal 139/139 runs) in 0.03 s`.
- `tools/tracker.sh check`: `tracker: ok (128 tasks)`.
- `capture_look.gd -- --views james_525 --lights dusk`, after the split: `capture_look: done in 21.1s, res://captures/look`.
- The player's saves hash the same before and after the display runs.
