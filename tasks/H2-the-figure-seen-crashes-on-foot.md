# H2: The figure seen: crashes on a board, on foot, and on skins

State: closed
Lane: Rider
Needs: -
Branch: night/H2-the-figure-seen-crashes-on-foot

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

- [x] Headless, in `test_rider_figure.gd`'s crash on each of the four profiles, the head joint stands at least its radius over
      the snow under it, and both shoulders over the snow; the check fails on `main` as it stands for the snowboard and the
      snowskate, and the PR shows that output.
- [x] Headless, in the crash on the board and the snowskate, seen from the side as `capture.gd`'s `side` view
      sees it (`:161`, 3.6 m off), the plank's projected rect covers at most the PR's stated share of the body's (pelvis,
      spine, head) projected rect.
- [x] Headless, on foot on each profile, from the chase camera's eye (6 m back, `CHASE_HEAD_Y` up) a ray to the head joint
      and one to the chest meet none of the carried plank's parts (by their boxes).
- [x] Headless, on skins, some part of the skins stands above the ski's top face or past its tip or tail, and seen from the
      chase camera's eye it is not hidden by the ski.
- [x] Every other `test_rider_figure.gd` check passes unchanged, `tools/ride_trace.sh diff` shows the rides unchanged, and
      `tools/validate.sh` passes, `capture_riders` reading 48 of 48.
- [x] The PR includes `tools/figure_preview.py`'s sheets for the four profiles before and after, with the crash and the
      skinning poses.
- [x] A person looks at `capture.gd -- --riders`' crash views and `capture_ride.gd`'s walk and skins frames at 1920 × 1080 on
      a display: the crashed rider lies on the snow with the head out, the walker's head and torso show over or beside the
      plank, and the skins can be seen.

## Comments

### 2026-11-06

Filed from #72's renders. `rider_figure.gd` isn't on the ride-reviewer's list, but this task is in the Rider lane because H1
put the figure there.

### 2026-11-06: from the implicit-state-machine audit

A read of the figure's pose choice found three more on-foot faults in the functions this task opens. None is in the renders'
list above, and none changes how a rider rides. Fold them in if the carry work reaches them, or say in the PR that they stay.

1. **A boarder walks and climbs in the board's stance.** Checked in the code: `_frame_for()` (`rider_figure.gd:451`) sets
   `_torso_yaw` and `_hips_yaw` from `profile.stance` with no on-foot case, `_choose()` calls it every frame (`:517`), and
   `_on_foot()` (`:581`) never sets them back. `walker.gd`'s `_build_figure()` builds the figure from the riding profile, so
   on the snowboard and the snowskate (`stance = 1`, `shoulder_open_deg = 25`) the hips stand about 80° and the chest about
   65° off the walking heading. The audit also traced the feet resting at the board's bindings (`_rest_foot()`, `:215`,
   z ±0.28 m), about 0.56 m apart front to back. Not yet seen rendered: `ride_walk_standing.png` and `ride_walk_climb.png`
   are where to look, or `tools/figure_preview.py`. `_frame_prone()` (`:766`) already zeroes the yaws, a model to follow.
2. **Off the floor, the walker takes a riding pose.** The on-foot branch needs `p.on_foot and p.on_snow` (`:533`), so a
   walker dropping off a kerb, letting go of a wall or falling into the Sound shows `_on_snow`'s riding stance for 0.1 s,
   then `_in_air`. The walker never sets `p.sunk`, so it never splashes either.
3. **A step-out blends in from the last walk's pose.** `pose()` returns before blending while the body is hidden (`:357`),
   and `walker.step_out()` calls `place()` (`walker.gd:400`) before `visible = true` (`:404`), so the snap `place()` asks
   for is skipped: each step-out after the first eases for 0.15 s from where the last walk ended, hands on holds if a heli
   took it mid-climb. A `_snap_next` flag that `pose()` honours whether or not the body is visible would fix it.

The whole fix is an on-foot branch at the top of the chain with its own frame (no stance yaws, the feet at a walking rest)
and its own air pose. `test_rider_figure.gd` has no on-foot or climbing check today; a headless check that the hips' yaw is 0
on foot for each profile would fail on `main` for the snowboard and the snowskate.

### 2026-11-07: done but for the display (branch `night/H2-the-figure-seen-crashes-on-foot`)

`a5c219b` sits a board and a deck back on the heel side in a crash (the same 80° lean, the plank turned back flat, a
deck 1.1 m on along the slide), carries skis and a splitboard's halves in an A-frame and a board or a deck across the
small of the back, puts a tip loop and a tail clip on the skins, and folds in the audit's three on-foot faults: the walker
faces the way it walks with its feet under the hips, has a pose off the floor, and a `place()` made while hidden snaps at
the first pose shown. The splash (`walker.gd` never hands the figure `sunk`) stays, as a README limit. `49c5a3c` checks
the crash ridden switch and writes the README.

Box 1: the head 0.54 m and the shoulders 0.30 and 0.48 m over the snow on the board and the deck (on `main` −0.12, 0.08
and −0.11 m: it fails there for the snowboard, the splitboard and the snowskate, output in the PR); the skier's 0.27,
0.45 and 0.01 m, as on `main`. Box 2: the stated share is 25 %; the board covers 10 % and 8 %, the deck 0 % (on `main` 44 %
and 38 % from one side). Box 3: from 6 m back at 1.6 m and at the camera's 2.3 m, lines to the head joint, the chest and
halfway out to each one's sides pass the plank in all 204 looks on each profile, through a stride and on a wall (the
skier's 68 of 204 on `main`). Box 4: 6 of the skins' 8 parts show over the skis from the chase camera (0 of 2 on `main`).
Box 6: the sheets are linked from the PR, with a view from behind added to `figure_preview.py`. `ride_trace.sh diff`:
all 12 traces the same (786 and 814 s). Box 5: every `test_rider_figure.gd` check passes, 180 of them, the existing ones
unchanged; the 46 steps `tools/gate_steps.py` named passed in 2747 s at a load of 6–22 (`validate: partial`), with
`capture_riders` reading 48 of 48 in view and the ski areas 45/45, 75/75 and 139/139 on both profiles.

For the person (the last box): `capture.gd -- --riders`' crash views on the three profiles, and `capture_ride.gd`'s
`walk` frames (`ride_walk_standing`, `ride_walk_climb`, `ride_walk_stairs`) and `skins` frames at 1920 × 1080. Look for
the crashed boarder lying back on the snow with the head out and the board flat, the deck ahead of the snowskater, the
walker's head and torso showing between the skis' A-frame or over the board, and the blue tail clips on the skins.

### 2026-11-23

The display check, rendered on the Windows desktop at 1920 × 1080, fullscreen, the High preset, on `main` at `0df0f55` with its data rebuilt for that commit (`make city-scene resort-scenes`, `suzzallo`, `underground`, `needle`, `library`); `capture_ride.gd` (all views) exit 0, `capture_ride: PASS`, and `capture.gd -- --riders` exit 0, no SCRIPT ERROR in either log. The deciding frames are on the orphan branch `scratch/captures-0df0f55` (`f087764`), named by task; all 231 are in `D:\dev\skiattle\game\captures\` on the desktop. The frames were judged by the desktop's agent and by the owner's
agent on the Mac at the owner's request (`H2_*.png`): the board's and the snowskate's crashes lie on the snow with the
head clear; in the ski crash's side view the near ski crosses in front of the head and torso, but the head stays above
the snow. Walking, the head and torso show between the two carried skis. The skins show as blue strips past each ski's
tip and tail from the side, and blue tabs on the tails from the chase camera: seen, though small. All boxes ticked, so
this closes.
