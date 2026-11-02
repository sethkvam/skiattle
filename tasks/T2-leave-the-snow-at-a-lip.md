# T2: Leave the snow at a lip

State: closed
Lane: Rider
Needs: -
Branch: night/T2-leave-the-snow-at-a-lip

## Task

*From J1.* A rider who rides up a kicker without pressing jump doesn't leave its lip: `rider.gd`
holds it to the lip's edge and turns its speed down the far side. J1 built the Lumen Field big air,
Kinnear Park's kickers and Admiral Way's jumps, and found this with `tools/test_features.gd`:

- Sent up the big air's kicker to reach its 25° lip at 16.5 m/s, the rider leaves it at 14.9 m/s
  **45° down**, lands 3 m out on the deck and crashes at 8.3 m EFH. Set going from the lip at the
  same speed and angle instead, it lands 29.3 m out at 1.47 m EFH, as the landing was shaped for.
- The autopilot rolls both of Admiral Way's jumps and Kinnear Park's second kicker without leaving the
  snow, and drops onto the decks of the first and third kickers 2 m past their lips. On the big air it
  lands on the deck 15.5 m out at 2.9 m EFH, just short of a crash.

What happens, frame by frame at 15 m/s on the big air (60 Hz): as the body's capsule passes over the
lip's edge, the rider is no longer on the floor after `move_and_slide()`, so it calls
`apply_floor_snap()` (the snap that keeps it on the snow riding up a slope). The snap finds the
edge, whose contact normal is first straight up, so `_along_floor()` turns the 25° velocity level
(keeping its speed); a frame later the edge's normal leans 54° forward, still a floor under
`floor_max_angle` (55°), and the velocity is turned 54° down. Godot's own snap in `move_and_slide()`
doesn't run while the velocity points up, so it is only the rider's.

A fix to try: snap only onto snow that the path doesn't leave by more than the autopilot's own lip
(`LIP_STEEPENS`, 8°). `test_move()` the snap first, and skip `apply_floor_snap()` when the velocity's
angle off the snow it would land on is more than that. A rise's crest or a terrain seam steepens by
a few degrees and keeps the snap; a kicker's lip, a deck's edge or a curb drops by more and launches.

## Touches

`game/scripts/rider.gd`; `game/tools/test_features.gd` (turn its "ridden up the kicker" report into a check).

## Done when

- [x] Ridden up a 25° kicker at 16 m/s without the jump (`test_rider_physics.gd`), the rider leaves the lip within 1° of 25°.
- [x] `test_features.gd` sends the rider up the big air's kicker to leave the lip at 15, 16.5 and 18 m/s: every touchdown at 1.8 m EFH or less.
- [x] The city's runs, the three event courses and the ski areas ride at their baselines, with a before-and-after ride trace (`docs/OVERNIGHT.md`, "Review").

## Comments

### 2026-10-24

Filed by J1 (`night/J1-built-features-kickers-berms`). J1 couldn't change `rider.gd`: D1 holds the
Rider lane tonight.

### 2026-11-01

Launches only off takeoffs (kicker, jump, big air). The rule the task suggested, on all snow, sank High
Point in Colman Pool at 3,362 m and added falls on Pike Street and Volunteer Park, so terrain, models,
rollers and berms keep the snap; the README's Known limits say so. J1's "reach 16.5 m/s" actually reached
the lip at 14.9: the test's first step used the last landing's stale floor normal, which took speed off the
ramp. `_ride_up` now clears it, and the check requires the lip speed within 0.2 m/s.

Closed by `634e66a`, `5b6a00d` and `3d6cf7d`, with this note's commit. `tools/validate.sh` passed on merge `bb87b94`
(1238 s); the commits after it change only the README and this file. Compared run by run with `main`'s
rides: all 252 ski-area runs identical on both profiles; in the city only the five runs that cross
features moved, with falls 7 to 7 on skis and 6 to 5 on the board. The ride review found no ride-breaking defect.
