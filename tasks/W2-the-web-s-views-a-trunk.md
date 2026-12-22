# W2: The web's views: a trunk in the capture, a wall in the chase camera

State: open
Status: ready-for-human
Lane: Game mode
Needs: -
Branch: night/W2-the-web-s-views-a-trunk

## Task

The first real-display renders of web swings (W1, #72, 1920 × 1080, Windows, `main` at e321134) show two views that don't show
the swing: a tree trunk fills the view from beside at 1.2 s of the first site's swing, and after the second site's swing the
chase camera sits against the wall behind the rider. Both webs held (4.5 and 3.0 s), so the swings are fine; the views are not.

**Which camera each is, from the code on `main`:**

- **`ride_web_0_1.2s_beside` is the capture tool's camera, not the game's.** `capture_ride.gd`'s `_web()` (`:557`) takes a view
  from beside at shots 2 and 4 with `_beside(ride, r, …, 9.0, 1.0, 60.0)` (`:587`), and `_beside()` (`:841`) makes a
  `Camera3D` of its own 9 m to the side of the rider's heading and 1 m over the ground (`_over`), with no check for anything
  between it and the rider. A player never sees this view. Fix it in the tool.
- **`ride_web_1_after` is the game's chase camera.** The "after" shot (`:593`) is `_shoot()` with whatever camera is current,
  and `_beside()` hands back to the game's (`back.make_current()`), so it is `chase_camera.gd`. Its `_wanted()` (`:34`) casts
  one ray from the rider's head (+1.6 m) to its spot 6 m back and 2.3 m up along `_dir` and, on a hit, stands 0.4 m in front
  of it; `_dir` follows the velocity, or the heading under 4 m/s. Next to a building that leaves the camera pressed to the wall
  with nothing else tried. Trees are on layer 1 too, but only in cells `tree_collision.gd` has built round its target
  (192 m). Trace which surface the ray met in that frame before choosing the fix.

Choose how, for the game's camera: when the ray's hit leaves the camera closer than a figure the PR states, rise or swing
round the rider to the side with the longest clear ray, with a sweep (`ShapeCast3D` or a sphere `intersect_shape`) rather than
one ray so its near plane can't sit in the wall. Say which and why. For the tool: `_beside()` tries the other side, then
further heights, until a ray from the eye to the rider meets nothing, and logs which it took.

Frames, on the Windows desktop (not reachable from the Mac), under `D:\dev\skiattle-tools\captures\merged-15f001e-1080\web\`:
`ride_web_0_1.2s_beside.png`, `ride_web_1_after.png`; the same names under `merged-15f001e\` at 3024 × 1898.

## Touches

`tools/capture_ride.gd` (`_beside`), `scripts/chase_camera.gd` (`_wanted`), `tools/test_web.gd` or `tools/test_ride_mode.gd` (a
camera check). The chase camera follows every ride, so `capture.gd -- --riders`, which the gate runs, must still read 48 of 48.

## Done when

- [x] Headless, `capture_ride.gd`'s `_beside()` picks an eye from which a ray to the rider's chest meets nothing, at every
      `_beside` shot of the ghost, web, skins and walk sections, or logs that none was found; the run prints which side and height
      each took.
- [x] Headless, at each of `test_web.gd`'s sites, for 3 s after letting go, every physics frame's chase camera has a clear ray
      to the rider's head and stands at least the PR's figure from the rider and from any surface (a sphere of the camera's
      near-plane half-diagonal at its position meets nothing).
- [x] The chase camera check fails on `main` as it stands at the second site, and the PR shows that output and the surface
      the ray met.
- [x] `test_web.gd` and `capture_riders` pass with no check dropped, and `tools/validate.sh` passes.
- [x] Headless, at 12 and at 60 frames a second, every view from beside is drawn on the tick its eye was chosen, with the
      figure (head, chest, shins) and the first 2 m of its web in the frame on clear rays, and nothing nearer than the figure
      over 10 % of it; a view with no clear eye, or with no web holding the rider, isn't saved and the run says so.
- [ ] A person looks at `capture_ride.gd`'s web frames at 1920 × 1080 on a display: the views from beside show the rider on the
      web, and the chase camera's after the second swing shows the rider, not the wall.

## Comments

### 2026-11-06

Filed from #72's renders. The judgement above, tool for one and game for the other, is from reading the code; the frames
themselves weren't reachable from the Mac.

### 2026-12-03

Headless, both judgements hold. Replayed the capture's way in the full game, the first site's view from beside at 1.2 s
had a trunk (`TreeCollision`) between its eye and the chest. The second site's swing crashes into the west wall of
`tall_5_6/bldg_tall_5_6` on the rope, falls 20 m down it and stops at its foot. The chase camera's one ray then met that wall
(facing −X) 2.35 m behind the head, which left the camera 0.4 m from it and 1.96 m from the head at the "after" frame.

- **The game's camera:** a swept ball (`cast_motion`, 0.15 m, over the near plane's 0.126 m at 84° on 2560 × 1080) rather
  than one ray. Under 3 m from the head (`closest`, half its usual 6.04 m) it rises 30° and 60°, then swings 45° and 90°
  to either side, and takes the first spot clear all the way out, or else the furthest. Its easing is swept too and jumps
  to the spot when cut short. Its 3 m look ahead shrinks to nothing between 60° and 90° round, since the check caught the
  head out of view for 4 frames while the camera caught up after a reversal.
- **The tool:** `_beside()` tries the other side, then 1.5, 3 and 6 m higher, and prints which it took. `capture_ride.gd`
  now runs headless, drawing nothing, and its race goes by game time there.
- `test_web.gd`'s camera check, on `main`'s camera with only `HEAD_M` and `closest` added: 7 of 12 swings fail, the held
  second site in 138 of 180 frames. On this branch all 12 pass, the nearest frame 3.53 m from the head.

For a person, at 1920 × 1080 on a display: `capture_ride.gd -- web`. `ride_web_0_1.2s_beside.png` now looks from the
rider's right. Check that it and the other three views from beside show the rider on the web, and that `ride_web_1_after.png`
shows the rider from 45° round with the wall to one side, not the wall itself. Riding past walls and trees, whether the
look-round and its cut to a clear spot feel right.

### 2026-12-06

The display check fails for the views from beside, rendered on the Windows desktop at 1920 × 1080, fullscreen, the High preset, on `main` at `cb1fc0e` with the library's inside rebuilt for that commit (`make library`, byte for byte the same) and `game/secrets.json` as tracked; `capture_ride.gd -- library suzzallo underground web` exit 0 in 297 s, `capture_ride: PASS`, no SCRIPT ERROR, nothing failed in `ride_report.json`. The deciding frames are on the orphan branch `scratch/captures-8bbcfb9` (`4c47cfc`), named by task; judged by the desktop's agent and by the owner's agent on the Mac, at the owner's request. `ride_web_1_after.png` passes: the rider lies in
the snow at the wall's foot, seen from about 45° behind and to one side, the wall at the right. Of the four views from
beside, all took the first eye tried, "90° round (its left), 1.0 m up":

- `W2_ride_web_0_3.0s_beside.png` and `W2_ride_web_1_1.2s_beside.png` show the rider swinging, the web line clear.
- `W2_ride_web_0_1.2s_beside.png` shows the rider on the web at the frame's left edge, from the rider's left, not the
  right this task's closing note expected, with a tree trunk filling the middle of the frame. `_beside_eye()` takes an eye
  when one ray to the chest is clear (`game/tools/capture_ride.gd`, `_between()`), and the trunk stands off that ray.
- `W2_ride_web_1_3.0s_beside.png` shows the rider against the building with the head in the wall and no web line: that
  swing held 3.02 s and ended in a wall crash, so the frame came 0.02 s before letting go.

Reopened for an agent by the owner, with `Branch:` cleared so the dispatcher can launch it (the first branch was
`night/W2-the-web-s-views-a-trunk`). The eye needs a clear view of the frame, not only of the chest (the rider's box and
the web's anchor, say, or the share of the frame that is near geometry), and a shot needs the web still attached, or it
moves or is skipped and says so. The desktop's trees differ from the Mac's (it rebuilt on a newer OSM extract), which
may be why the Mac's headless runs took the other side here. The chase camera's look-round, and whether its cut to a
clear spot feels right riding past walls and trees, is still the owner's to judge by playing.

### 2026-12-22

The second pass, for the views from beside only; the chase camera is as it was. Two faults, both in `capture_ride.gd`:

- **The picture was drawn after the rider had moved on.** `_beside()` chose its eye on one tick and shot at least three
  frames later. Headless at 12 frames a second the rider was 4.07 m past the frame's middle by then (2.59 m at 20, 1.11 m at
  60), in a frame 5.2 m to each side, and the second site's web had let go after 3.02 s, as the desktop reported. That is the
  rider at the left edge, and the frame with no web. The game now stops from the choice of the eye to the picture.
- **One ray to the chest said little of the frame.** The views from beside now use G16's frame check (`_framed()`): the
  figure's head, chest and shins and 2 m of its web in the frame on clear rays, both ways since walls have one side, and
  nothing nearer than the figure over 10 % of the frame or of its middle half. 40 eyes are tried where there were 8.

The second swing's view at 3.0 s is now at 1.6 s: at 3.1 s, with the rider against the wall, none of the 40 eyes is clear.
All 16 views from beside are clear headless, from the same eyes at 12 and 60 frames a second, and G16's 38 views take the
same eyes as before. The frames were also ray-cast headless with the figure and the web drawn over them, which showed one
eye inside a building (the climb's) before the rays went both ways.

For a person, at 1920 × 1080 on a display: `capture_ride.gd -- web`. `ride_web_0_1.2s_beside.png`,
`ride_web_0_3.0s_beside.png`, `ride_web_1_1.2s_beside.png` and `ride_web_1_1.6s_beside.png` should each show the whole rider
in the middle with the web running from the hand. The run no longer writes `ride_web_1_3.0s_beside.png`; one in the folder is
from an older run. The desktop's trees differ, so its eyes may too. If a line says `NOT CLEAR` or `SKIPPED`, send that line.
Still the owner's to judge by playing: whether the chase camera's look-round, and its cut to a clear spot, feel right riding
past walls and trees.
