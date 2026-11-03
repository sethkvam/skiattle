# H1: The rider as a jointed figure

State: open
Status: ready-for-agent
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

- [ ] A headless test reads the figure's joint angles in a tuck, a carve each way, the air with a grab, a crash and prone, and each differs from standing in the joint the pose names; standing, the head is within 0.1 m of 1.6 m over the soles.
- [ ] Every ride trace is identical to `main`'s on all three profiles, in every field, city and ski areas: the figure reads the rider and writes nothing to it.
- [ ] `capture.gd` has views with the rider in them (a tuck, a carve, the air, the mat) for the owner to render.
- [ ] A person looks at the views and the figure riding, and says what to fix.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`). The last box needs a person: the task closes `ready-for-human` with the rest ticked.
