# G16: The capture's secret-building views frame what they name

State: open
Status: ready-for-agent
Lane: Tools
Needs: -
Branch: -

## Task

Found in the display check of 2026-12-06 (E3), rendered with `capture_ride.gd -- library suzzallo underground web` on the
Windows desktop at 1920 × 1080 on `main` at `8bbcfb9`; all 78 frames are in `D:\dev\skiattle\game\captures\` on the
desktop, and the first below is on the orphan branch `scratch/captures-8bbcfb9` (`4c47cfc`). Several views don't show what
their names say, so a person checking them has nothing to judge:

- `ride_underground_from_the_air.png` doesn't show the street over the passage: the horizon is tilted and the right half
  is blank white. The 2026-11-23 frame is the same.
- `ride_suzzallo_entrance.png` points up at the ceiling, with the doorway only at the bottom edge (the same on 2026-11-23).
- `ride_suzzallo_ride_240m.png` has a green gate pole right in front of the camera, and `ride_underground_ramp_up.png` a
  tree's canopy filling the top-right corner close to it.

Aim each at what it names, and keep near geometry out of the frame the way W2 makes `_beside()` do, so a view that can't
be framed says so in the report rather than saving a frame of a wall.

## Touches

`game/tools/capture_ride.gd` (the `suzzallo` and `underground` views, perhaps a shared clear-frame check with W2), the
README's line on the capture tool.

## Done when

- [ ] Headless, each of these views reports what it framed and whether the frame was clear, by the rule the PR states.
- [ ] `tools/validate.sh quick` passes.
- [ ] A person looks at the `suzzallo` and `underground` views at 1920 × 1080 on a display: each shows what its name says.

## Comments

### 2026-12-06

Filed from E3's display check at the owner's call. Not a game bug: the capture tool's views only.
