# W2: The web's views: a trunk in the capture, a wall in the chase camera

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: night/W2-the-web-s-views-a-trunk

## Task

The first real-display renders of web swings (W1, #72, 1920 × 1080, Windows, `main` at 15f001e) show two views that don't show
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

- [ ] Headless, `capture_ride.gd`'s `_beside()` picks an eye from which a ray to the rider's chest meets nothing, at every
      `_beside` shot of the ghost, web, skins and walk sections, or logs that none was found; the run prints which side and height
      each took.
- [ ] Headless, at each of `test_web.gd`'s sites, for 3 s after letting go, every physics frame's chase camera has a clear ray
      to the rider's head and stands at least the PR's figure from the rider and from any surface (a sphere of the camera's
      near-plane half-diagonal at its position meets nothing).
- [ ] The chase camera check fails on `main` as it stands at the second site, and the PR shows that output and the surface
      the ray met.
- [ ] `test_web.gd` and `capture_riders` pass with no check dropped, and `tools/validate.sh` passes.
- [ ] A person looks at `capture_ride.gd`'s web frames at 1920 × 1080 on a display: the views from beside show the rider on the
      web, and the chase camera's after the second swing shows the rider, not the wall.

## Comments

### 2026-11-06

Filed from #72's renders. The judgement above, tool for one and game for the other, is from reading the code; the frames
themselves weren't reachable from the Mac.
