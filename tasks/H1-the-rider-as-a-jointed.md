# H1: The rider as a jointed figure

State: open
Status: ready-for-human
Lane: Rider
Needs: -
Branch: night/H1-the-rider-as-a-jointed

## Task

The player looks at capsules for the whole game. The skier "is still built from capsules" (README,
Graphics settings, Known limits, line 1138); the boarder is "one plank, two angled bindings, no poles,
the torso turned to the stance" (README, Rider profiles); the snowskater's figure "is primitives,
headless, and nobody has looked at it" (README, The snowskate); and V1 wrote that "a posed figure is a
follow-up that S3 and C1 need" (`tasks/V1-graphics-settings-and-a-look.md`, line 22), which no task took.
The figure lives inside `rider.gd` (`_visual`, from line 1444), so every look change goes through the
physics file and its review.

Build a jointed figure and pose it from the rider's state:

- **Out of `rider.gd` first.** Move the figure to a new `scripts/rider_figure.gd` that `rider.gd`
  instantiates and hands a pose each frame (speed, on_snow, tuck, steer, the carve's lean, air, the
  spin and flip angles, grabs, fallen, grinding, wall_riding, prone on the biathlon's mat), so later
  figure work stays off the physics and off the ride reviewer's list.
- **A body with joints**: head, torso, upper and lower arms, hands, thighs, shins, boots, the skis or
  the board or the deck, and poles on skis, sized from Drillis and Contini's segment lengths as
  fractions of stature (Drillis, R. and Contini, R., 1966, *Body segment parameters*, New York
  University report 1166-03, as Winter's *Biomechanics and Motor Control of Human Movement* prints the
  table) for a 1.75 m rider whose head stays where the chase camera looks (`chase_camera.gd`: 1.6 m
  up). Primitives are fine; a CC0 rigged model is fine if its source and licence are in the README.
- **Poses**: standing; the tuck (the README's 0.22 m² drag area is the tucked figure); a carve leaning
  in by the edge angle; a skid; a jump's crouch and extension; the air with the grab's hand on the
  plank the grab names; the board's switch stance; a manual's lift; the slide on a crash with the
  figure on its side; getting up; the grind's lean; the wall ride; and the prone shooting pose that
  `ride.gd`'s `_lie_down()` makes today by turning `_body`. Blend between poses over about 0.15 s so
  nothing snaps.
- The chase camera's ray and the physics stay on the capsule; the figure casts shadows only.

## Touches

`scripts/rider.gd` (the figure removed, a pose handed over), new `scripts/rider_figure.gd`, `ride.gd`
(`_lie_down()` asks the figure instead of turning `_body`), `tools/capture.gd` (views that show the
rider, which `capture.gd` removes today: D1's closing note). The rider means a ride review
(`AGENTS.md`).

## Done when

- [x] A headless test reads the figure's joint angles in a tuck, a carve each way, the air with a grab, a crash and prone, and each differs from standing in the joint the pose names; standing, the head is within 0.1 m of 1.6 m over the soles.
- [x] Every ride trace is identical to `main`'s on all three profiles, in every field, city and ski areas: the figure reads the rider and writes nothing to it.
- [x] `capture.gd` has views with the rider in them (a tuck, a carve, the air, the mat) for the owner to render.
- [ ] A person looks at the views and the figure riding, and says what to fix.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`). The last box needs a person: the task closes `ready-for-human` with the rest ticked.
- 2026-11-03: the audit's evidence holds: the README's lines on the skier, the boarder and the snowskater, V1's line 22, D1's closing note on `capture.gd`, `_lie_down()` turning `_body`, and the chase camera's 1.6 m. Two corrections: the figure wasn't all from line 1444 of `rider.gd` (built from 1443, posed from 1343, the deck from 1385), and 0.22 m² is the skis' tucked drag area, the board's and the deck's being 0.35 m².
- 2026-11-03: box 1 is `test_rider_figure.gd`, in the gate. Box 2 is `tools/ride_trace.sh`: main's rider recorded at `5191a20` before any rider change, this branch's at `66ce900`, all 12 traces byte for byte the same (816 rides, 42,046 simulated seconds, each tick's fields in a SHA-256). The traces cover `test_runs.gd`'s rides; heats, the biathlon and the survival are covered by their own tests. Box 3 is `capture.gd -- --riders`, 42 views checked headless to hold the figure and never rendered: no display here.
- 2026-11-03: open for two things. **The strict gate**: `tools/validate.sh` hasn't passed end to end, because the survival's tick budget fails under the day's load (the PR has the figures), and the parent will run it on a quiet machine. **A person**: render `capture.gd -- --riders`, and ride all three profiles. Look at whether the carve's lean reads as a carve at the 50° cap or as falling over (the figure rolls about its soles while the capsule stays upright), whether the tuck, grabs and crash read at chase-camera distance, whether a heat's riders look right, and whether the joints' sizes want changing. Ride a biathlon on skis and on the board for the rifle on the back; prone can only be seen in the capture, because the bout's view is down the sights.
- 2026-11-03: the ride review found no ride moved. Its findings are answered in the PR.
