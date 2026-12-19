# I25: The snowskate's shuttle stop on a pitch its brake crawls down

State: closed
Lane: Game mode
Needs: I24
Branch: night/I25-the-snowskate-s-shuttle-stop-on-a-pitch-its-brake-crawls-down

## Task

Filed by I24 on 2026-12-15, from its ride review. I24 reckons the autopilot's stop for a survival's shuttle down the
pitch from the rider to the line's end (`survival_ride.gd`'s `stop_m()`): the brake and the glide take
g (μ cos θ − sin θ) off along the slope, and the air k v². Where that pitch is steeper than atan μ, the stop brakes as
for flat snow and the rider runs on past the end. Skis and the board (μ 0.685, 34°) meet no such pitch in the city:
the steepest from any point of the 21 lines to its end is 28.7°. The snowskate's brake (`riders/snowskate.tres`,
`mu_brake` 0.35, μ 0.385, 21°) meets one at the Admiral Way cross, from 165 m out to the end and on past it.

What the review's rides and I24's own found on the snowskate at the cross, seed 9, the cross alone in a new event:

| From | Before I24: shuttle after | I24: shuttle after | I24: farthest past the end |
|---|---|---|---|
| 160 m, inside the steep part | none in 400 s, 96.9 m past | 245.3 s | 77.5 m |
| 300 m | 96.1 s | 96.6 s | 62.5 m |
| 500 m | 55.1 s | 112.2 s | 60.2 m |
| 700 m | 130.3 s | 151.3 s | 58.0 m |
| 1,300 m | 172.5 s | 217.6 s | 61.6 m |

Two things make it no better than before:

- Where the pitch to the end is just under 21°, 178 m out, `stop_m()` gives hundreds of metres, so the stop brakes
  from 14 m/s and stands the rider on the 10° above the steep part, 139 m short. It is let go, rides on, and the rest
  goes as for flat snow.
- In practice the snowskate's brake holds the cross's 23° at a crawl of 1 to 4 m/s (a trace on I24's review branch),
  which μ = 0.385 says it can't: something more than `mu_brake` acts when it brakes (the skid's `mu_skid`, or the
  edges), and `stop_m()` doesn't know it. Read `rider.gd`'s brake for the snowskate before changing the reckoning.

Find what the snowskate's brake really takes off on a pitch, reckon its stop with that, and stand it in the marker at
the cross, or say why it can't; then the stop on every pickable profile, not only skis and the board. Leave skis and
the board where I24 put them: on each of the 21 courses, from 300 m out, they first stand 3.3 to 8.6 m from the end,
with one stop.

## Touches

`game/scripts/survival_ride.gd` (`_stop_at_shuttle()`, `stop_m()`), `game/tools/test_survival.gd` (the course
mid-event's stop, on the snowskate too), the README's Zombie survival known limits.

## Done when

- [x] `test_survival.gd`'s course mid-event stops the snowskate on the Admiral Way cross within `Survival.SHUTTLE_R_M`
  of its end, or prints how far past it stands and the README says why, with one stop engagement.
- [x] `tools/validate.sh --only survival` passes, with skis and the board standing where I24's check has them.

## Comments

### 2026-12-15

Filed by I24 from the review of its PR. The review's probe, `ends4.gd`, rode each course's end on each profile from a
set distance and counted the stop's engagements; it is scratch and isn't kept.

### 2026-12-19

Closed by I25's PR. The snowskate's brake takes off what μ 0.385 says; the crawl was its plank, turned off the fall line by the
bumps, where the pull along it is less. `survival_ride.gd` now turns it on purpose: where the straight brake can't hold the
pitch, the stop goes down in check turns at 5 m/s (54feaf8 and the commit after it, from the ride review).
`test_survival.gd` rides the cross on the snowskate from 300 m before its end: it stands 4.0 m from the end with one stop, and
the shuttle comes after 57.5 s. On skis and on the board it stands 7.2 and 6.9 m short, to the digit what `main` prints without this
change; I24's 7.0 and 7.2 m moved with the merges since. A probe's 126 rides on skis, the snowboard and the splitboard over the 21 courses are
the same before and after. `tools/validate.sh --only survival` (224 s) and `tools/validate.sh quick` (120 s) pass. `make rides`
doesn't apply: `test_runs.gd` never rides a survival.

The ride review (54feaf8) found that a rider taken over at speed rode on past the end at 5 m/s, that the stop steered in the
air, that its brake flickered, and figures in the README that were off. All are fixed, and its 30 hand-over rides were ridden again
(README, "The snowskate's stop, in check turns"). The snowskate's slide off the cross's bend before the stop is I23's, and the
Interlaken ravine stays a known limit.
