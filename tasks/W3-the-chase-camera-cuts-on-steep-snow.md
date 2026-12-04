# W3: The chase camera cuts on steep snow

State: open
Status: ready-for-agent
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

- [ ] Down the review's six runs, each move over 1 m in a frame that is left is named, and the moves over 1 m are under
  a fifth of the review's 51.
- [ ] The swaps between behind and risen within 0.5 s of the last fall below 2 a run on all six.
- [ ] The ray from the eye to the head stays blocked in no frame and the eye never comes under 3 m, on all six runs.
- [ ] `test_web.gd`'s camera check holds its own 3 m and passes 12 of 12.
- [ ] `tools/validate.sh quick` passes, and so do the steps that ride behind the chase camera or read it.

## Comments
