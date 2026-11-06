# H2: The figure seen: crashes on a board, on foot, and on skins

State: open
Status: ready-for-agent
Lane: Rider
Needs: -
Branch: -

## Task

The first real-display renders of H1's jointed figure (#72, 1920 × 1080, Windows, `main` at 15f001e) show three poses that hide
the rider. The gate's frustum check (`capture.gd -- --riders`) reads 48 of 48 in view, because it checks the figure is in the
frame, not that it can be seen; every other view shows the whole figure.

1. **A crash on the board or the snowskate puts the head and shoulders in the snow, and from the side the board hides the
   rest.** `rider_figure.gd`'s `_down()` (`:746`) is one pose for every plank: pelvis 0.72 m, pitch 0.60, spine 0.35, the rig
   dropped 0.75 m and shifted `−_fall_side × 0.18`, the arms out; and `_lean_for()` (`:414`) rolls the root `FALL_LEAN` 1.4 rad
   (`:85`) about the heading. On skis the body faces the heading, so that roll lays it on its side. A candidate, not confirmed:
   on a board or a deck the body stands across the heading, so the same roll pitches it onto its face or back, and the plank,
   still flat to the root (`_down()` sets no `PLANK_LIFT` or `PLANK_PITCH`), comes up on its edge as a 1.56 × 0.25 m wall between
   the body and a camera from the side. `test_rider_figure.gd`'s `_crash()` (`:311`) checks the lean is over 1.1 rad and the
   spine's middle is over the capsule, not where the head is.
2. **On foot, the plank on the back hides the head and the torso.** `_build_carried()` (`:303`) hangs it on `_spine` at
   `TRUNK_LENGTH × 0.45` up and 0.19 m behind, tips up: a board 1.56 m tall raised 0.2 m, two skis 1.7 m raised 0.3 m with their
   poles, a deck 0.826 m. Its top stands over the 1.75 m stature, between the body and the chase camera, which looks from
   `CHASE_HEAD_Y` 1.6 m 6 m back (`chase_camera.gd`). `walker.gd`'s `_build_figure()` (`:900`) calls `carry_plank(true)`.
3. **Skins show nothing on the figure.** On skins each ski gets a slab 0.006 m thick, 0.8 of its width, under its base
   (`build()`, `:202`, dark blue-grey), which the chase camera, above and behind, can't see; only the HUD says so.

Choose how, and say which and why: a crash pose per stance (a board rider sits back or falls on the hip with the board flat or
downhill; a deck can leave the feet); the plank carried diagonally across the back, or low on one side, or the board under one
arm; and something of the skins that shows from above, such as the tip loop over the ski's tip and the tail clip, in a colour
that reads against the ski. Real-world references for each are welcome and cited. Nothing here may change how a rider rides:
the figure has no collision and writes nothing to the rider (`test_rider_figure.gd`'s `_blend_and_writes`).

Frames, on the Windows desktop (not reachable from the Mac), under `D:\dev\skiattle-tools\captures\merged-15f001e-1080\`:
`riders\rider_snowboard_crash_front.png`, `riders\rider_snowboard_crash_side.png`, `riders\rider_snowskate_crash_front.png`,
`riders\rider_snowskate_crash_side.png`; `walk\ride_walk_standing.png`, `walk\ride_walk_climb.png`, `walk\ride_walk_stairs.png`;
`skins\ride_skins_ski_on.png`, `skins\ride_skins_ski_walking.png`; the same names under `merged-15f001e\` at 3024 × 1898.

## Touches

`scripts/rider_figure.gd` (`_down`, `_lean_for`, `_build_carried`, `build`), `tools/test_rider_figure.gd`, the README's
figure section. `walker.gd` only if the carry changes with the walk. No change to `rider.gd`.

## Done when

- [ ] Headless, in `test_rider_figure.gd`'s crash on each of the four profiles, the head joint stands at least its radius over
      the snow under it, and both shoulders over the snow; the check fails on `main` as it stands for the snowboard and the
      snowskate, and the PR shows that output.
- [ ] Headless, in the crash on the board and the snowskate, seen from the side as `capture.gd`'s `side` view
      sees it (`:161`, 3.6 m off), the plank's projected rect covers at most the PR's stated share of the body's (pelvis,
      spine, head) projected rect.
- [ ] Headless, on foot on each profile, from the chase camera's eye (6 m back, `CHASE_HEAD_Y` up) a ray to the head joint
      and one to the chest meet none of the carried plank's parts (by their boxes).
- [ ] Headless, on skins, some part of the skins stands above the ski's top face or past its tip or tail, and seen from the
      chase camera's eye it is not hidden by the ski.
- [ ] Every other `test_rider_figure.gd` check passes unchanged, `tools/ride_trace.sh diff` shows the rides unchanged, and
      `tools/validate.sh` passes, `capture_riders` reading 48 of 48.
- [ ] The PR includes `tools/figure_preview.py`'s sheets for the four profiles before and after, with the crash and the
      skinning poses.
- [ ] A person looks at `capture.gd -- --riders`' crash views and `capture_ride.gd`'s walk and skins frames at 1920 × 1080 on
      a display: the crashed rider lies on the snow with the head out, the walker's head and torso show over or beside the
      plank, and the skins can be seen.

## Comments

### 2026-11-06

Filed from #72's renders. `rider_figure.gd` isn't on the ride-reviewer's list, but this task is in the Rider lane because H1
put the figure there.
