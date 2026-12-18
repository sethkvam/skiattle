# I19: A flight of steps rides on its nosings

State: closed
Lane: Rider
Needs: I13
Branch: night/I19-a-flight-of-steps-rides-on-its-nosings

## Task

Filed by I13 (2026-12-04). I13 lets a built corner go when the snap can reach no snow past it, FLOOR_SNAP and the safe
margin under where the velocity takes the soles (0.62 m), and keeps the snap's hold where it can. A riser under 0.6 m
keeps it: Godot's snap pulls the rider down onto the next tread, and the capsule's contact with the nosing reads as a
floor up to 55° round it. So down a flight of steps, which frame the body spends on each nosing decides how much of its
speed it keeps. That is the dependence I13 took away from taller corners.

Pike Street's Salish Steps show it: 0.5965 m risers on 0.62 m treads, about 44°, built by `pipeline/market.py` to at most
`FLOOR_SNAP`, at 2,061–2,076 m. On the board:

| | `main` at 490331c | I13 |
|---|---|---|
| At the top step | 5.13 m/s | 5.16 m/s, 6 cm apart in phase, after two let-gos higher up the Overlook Walk |
| The first nosings | the body leaves the corner and the first tread takes it to 3.4 m/s, then 1.5 m/s | the snap puts it on the first tread at 5.38 m/s |
| Down the flight | hops tread to tread at 0.6–0.8 m EFH | bounces at 4–7 m/s and lands tilted on a nosing at 0.05 m EFH at 2,063.4 m: a fall |

Neither rider lets go anywhere on the flight. On skis both hop down it at about 0.65 m EFH a tread, with no fall.

I13's ride review laid a flight like this, a trimesh, and rode it from 16 starts 1 cm apart with `main`'s rider and
I13's. The two match in every row, so the dependence is `main`'s:

| Speed at the top | Starts that fall (of 16) | Speed across the ground 1 s past the edge |
|---|---|---|
| 3.0 m/s | 0 | 1.1–1.3 m/s |
| 5.15 m/s | 1 | 1.2–1.7 m/s on 15; the one that falls keeps 5.8 m/s |
| 8.0 m/s | 13 | 2.7–7.7 m/s |

Make a flight's ride not depend on the frame. Either read a nosing as the tread it tops, not the corner's normal, or
ride a flight as the slope through its nosings. And let the tilt check read the tread, not the nosing: a tilted landing at
0.05 m EFH is a crash only by the corner's normal. The autopilot comes to the flight at 5 m/s, pushing across the
platform above it. If the flight's ride can't be made steady, the other way is to bring it there at 3 m/s or less, with
the snow under the line read as the flight's slope (`autopilot.gd`'s `_read_snow()`).

## Touches

`game/scripts/rider.gd` (`_on_snow()`, `_along_floor()`, the landing's tilt); or `game/scripts/autopilot.gd`
(`_read_snow()`, `_lip_speed()`), if the autopilot's speed is the answer.

## Done when

- [x] In `test_rider_physics.gd`, a flight of 0.5965 m risers on 0.62 m treads is ridden from 16 starts 1 cm apart at 3,
  5.15 and 8 m/s on skis and the board. At each speed the speed 1 s past the edge is the same within 0.5 m/s from every
  start, and none falls at 3 or 5.15 m/s.
- [x] `make rides` passes with Pike Street to the piers riding the Salish Steps without a fall on skis and the board, and
  no more falls than `main` on either profile; `tools/ride_trace.sh compare` names each run that changed, and the ride
  review is answered.

## Comments

2026-12-18: Done in afbdc9a (the rider, the autopilot's lip, the test) and 23087e7 (the ride review's fixes). The rider rides
a flight of built steps as the slope through its nosings, and reads a landing's tilt off the tread.

- `test_rider_physics.gd` (386 checks, 41 s): from 16 starts 1 cm apart the speed 1 s past the edge is 8.84–8.95 m/s from 3,
  11.08–11.18 from 5.15 and 13.82–13.92 from 8, on skis, the board and the snowskate, with no fall. On `main` at 8fd4b80 the
  board's lay 2.3, 8.2 and 9.3 m/s apart, with 0, 5 and 14 falls.
- `make rides` (1,256 s, `RIDE_JOBS=2`): 21/21, 45/45, 75/75 and 139/139 on skis and the board. `tools/ride_trace.sh compare`
  against 8fd4b80 names one run that changed on each, Pike Street to the piers: 223.85 to 223.97 s on skis, 250.35 to 244.73 s on
  the board, each with the one fall off MarketFront's terrace it had, and none on the Salish Steps. The other 279 are `main`'s.
- The autopilot's lip at the steps' foot was part of it: at `main`'s 8 m/s there the steady flight ended in a fall off the
  last tread, 1.32 m over the plaza. It now reads that landing's pitch at the foot, and comes off at 4 m/s.
- Ride review: a flight met 75–85° off its fall line still hung on the frame, now fixed and tested; the rest is answered in
  the PR.

Left for others: F5, the steps' foot, where the three race rivals fall; I29, the same reading of a landing on the terrain.
