# W3: The chase camera cuts on steep snow

State: closed
Lane: Game mode
Needs: -
Branch: chase-camera-cut

## Task

The review of #148 (W2, 2026-12-04) rode the three steepest runs at Baker and in the city behind W2's chase camera. On
open steep snow the camera cut 1 to 4.5 m in a single frame, 2 to 13 times a run, where the camera before W2 never moved
more than 0.53 m. Its spot also swapped between behind and 30° higher up to 54 times in 75 s: the 3 m line it looks round
at has no band, and down a pitch near 30° the way back crosses it constantly. The owner merged W2 and asked for the fix
the same day.

Find what makes the camera cut on open snow, and stop it there without losing what W2 bought: the ray from the eye to
the head blocked in no frame, and the eye never under 3 m from the head. Then settle the swaps. The review's other two
findings ride along: `test_web.gd`'s camera check reads its 3 m from the camera it checks, and the README names walls and
trees as the only places the camera cuts.

## Touches

`game/scripts/chase_camera.gd`; `game/tools/test_web.gd`'s camera check; a probe in `game/tools/` for the steep runs; the
README's paragraph on the chase camera.

## Done when

- [x] Down the review's six runs, each move over 1 m in a frame that is left is named, and the moves over 1 m are under
  a fifth of the review's 51.
- [x] The swaps between behind and risen within 0.5 s of the last fall below 2 a run on all six.
- [x] The ray from the eye to the head stays blocked in no frame and the eye never comes under 3 m, on all six runs.
- [x] `test_web.gd`'s camera check holds its own 3 m and passes 12 of 12.
- [x] `tools/validate.sh quick` passes, and so do the steps that ride behind the chase camera or read it.

## Comments

- 2026-12-04: closed by its PR (`chase-camera-cut`, `f86238e` and the README commit after it). Instrumented, the camera
  showed why the review's 51 moves over 1 m fired. 45 were `_clear()`'s overlap test alone, at a point where the eased
  eye's sweep had stopped against the snow. 3 were the eased eye coming under 3 m from the head, and 3 were moves with
  no cut. `_clear()` now runs its ray and overlap test only when the ball touches something at the head, since a sweep
  that starts clear has checked the way out. The look-round lasts until the way back is clear all the way out; a 1 m
  band left 0–9 quick swaps a run, and a 2 m band 0–4. On the six runs, `tools/probe_chase_camera.gd` counts 7 moves
  over 1 m (3, 1 and 2 in the city, 0, 1 and 0 at Baker): 3 cuts of 1.1 m, 3 pull-ins of 1.1–1.6 m in front of a crest
  of snow, and one of 4.52 m in front of a trunk on the Interlaken ravine. Quick swaps are 0, 1, 0, 1, 1 and 0. The ray to
  the head is blocked in no frame, and the eye is never under 3 m. `test_web.gd`: 12 of 12, the nearest 3.53 m. Gate:
  `validate: ok (quick) in 91 s, load 4.25`, then `validate: partial: 11 steps passed in 894 s, load 5.72` (`web`,
  `capture_riders`, `rivals`, `walker`, `biathlon`, `heli`, `events`, `resort_events`, `secrets`, `free_ride`,
  `survival`). For a person on a display, with W2's check: ride Gabl's or Blueberry Chutes at Baker with the autopilot on
  (`P`), and say whether the camera's rise over the pitch and its way back behind read as a fault.
