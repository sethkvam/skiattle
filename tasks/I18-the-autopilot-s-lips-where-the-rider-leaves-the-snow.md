# I18: The autopilot's lips where the rider leaves the snow

State: closed
Lane: Rider
Needs: I12
Branch: night/I18-the-autopilot-s-lips-where-the-rider-leaves-the-snow

## Task

The rest of I12 (2026-11-20). I12 flew the autopilot's lips with the rider's tucked drag and read a flight past the
look-ahead as unknown, but it still reads a lip wherever the snow under the line steepens by `LIP_STEEPENS` (8°) within
`RES`. On made-up ground (`test_contracts.gd`, claim 1) a rollover on the terrain from 5° to 30° reads as a lip that
lands at 0.49, 1.57–1.58 and 3.15–3.27 m EFH at 8.1, 14.0 and 19.8 m/s, where the rider rides down it on the snow every
time: off anything but a built takeoff the floor snap (`FLOOR_SNAP`, 0.6 m; `_snap_holds()`) holds it on. That is T2
and T5's "one 8° with two meanings", and it brakes the autopilot for steps the board rides down (High Point's 2 m step
at 3,266 m, read at 33–40°, ridden down at 18 m/s; README, the autopilot's limits).

Reading only where the rider leaves the snow is not enough on its own. I12 tried it three ways, each ridden in full
(`tools/ride_trace.sh` against `main` at `667ba69`, skis and the board):

| Where a lip is read | Runs that fail | Falls, skis / board (main 15 / 14) |
|---|---|---|
| Where the rider leaves the snow under the line: a face past 55°, a takeoff's lip past `SNAP_OFF`, a fall from its way past the snap in a frame | High Point on the board (lands 3.59 m EFH at 3,246 m off the bluff path's knee, then sinks at 3,343 m); pickhandle ridge on skis (a tree at 16.3 m/s at 1,214 m) | 16 / 18 |
| ... and the top of snow within 10° of the floor's 55°, by the line's pitch | pickhandle ridge on skis; Northway Bowl on the board (8.56 m/s into the ground at 69 m) | 16 / 18 |
| ... or by the snow's own tilt (Terrain3D's normal, or the ray's on a model) | the same two | 18 / 16 |

What the rides showed:

- **The rider isn't on the line.** Down Cowboy Cliffs (Stevens) it runs 1.2–4.2 m beside the line and up to 3.8 m above
  the snow under it. It leaves the snow at 468.6 m from a floor tilted 50.6° (normal (0.372, 0.635, −0.677)), going 31°
  down, where the line reads 37–40°; it flies 0.6 s and lands at 5.91 m EFH at 479 m. With I12's drag alone it falls
  there too, on both profiles (5.4 and 5.3 m at 478 m): the drag-free flights' caps had kept it slower. Down the bluff path on High Point
  the knee reads 9° to 50.5° under the line, all of it floor to the snap; the rider, 1.1 m beside it, is thrown.
- **The phantom lips were holding the speed down on steep snow.** On O-Meadows (Crystal) main reads lips at 142.5–150 m,
  rolls from 7° into 18–39°, at 14 m/s. Carried back (`carry_back()`) up 35–44° snow that the brake can't hold (34.4°
  on skis and the board, 21° on the snowskate), they brake the rider from 4 s on, at 14–16 m/s. Without them it reaches
  25 m/s by 100 m, leaves the snow at 111 m 2.2 m off the line, and lands at 17.4 m EFH on the board.
- **Where the brake can't hold, the plan can't help.** Down pickhandle ridge at 1,180–1,213 m the plan wants 7–10 m/s
  and the rider goes 18–22, braking all the way, 6–7 m off the line, on snow tilted 40–50°.
- **The bluff path's knee decides High Point's skim.** It throws the rider at 9.3–9.5 m/s on every variant, and a few
  centimetres at its edge decide whether it lands on the 45° snow under it and keeps its speed or flies on to the 33° and
  loses 3–4 m/s: across I12's variants the board left Colman Pool at 5.89–9.14 m/s over its 5.3 stall (8.58 as shipped;
  README, the board's skim). Reading the knee as the rider meets it should take that luck out.
- **Drag alone moves the falls too.** The old drag-free flights landed 0.3–0.8 m harder than the rider's, a margin that
  covered the line's misses beside it. Flown tucked with the autopilot tucking in all its airs, Northway Bowl on skis
  strayed 22.9 m off the line; flown standing with the autopilot standing in the air, the board fell 19 times against 14
  and its skim kept 0.59 m/s. I12 shipped tucked flights with `main`'s air tuck: falls 16 / 14 against 15 / 14.
- **Flown along the line, a launch off steep snow lands soft.** Read where the snow under the line turns steep, those
  lips cap nothing (Cowboy Cliffs at 461.5 m, O-Meadows at 97.5 m, pickhandle ridge at 1,167–1,176 m): the rider beside
  the line launches flatter than the line's pitch and comes down harder.

So the autopilot needs a way to keep the rider's speed and line on steep snow, which the phantom lips gave it by chance,
before it reads lips only where the rider leaves the snow. Then make the rollover claims hold. The leave model I12
built is in its branch history at `254f023` (`_leaves()`, `Rider.is_takeoff()`, `BESIDE_STEEPER`, the snow's tilt
`_tilt`). What found the cases above: the snow under a line every 0.5 m with each model's cap, and a ride logged every
tick between two arc lengths with the rider's offset, its height over the snow under the line, and its floor normal.

## Touches

`game/scripts/autopilot.gd` (`rivals.gd` shares its `_lip`), `game/scripts/rider.gd` (`is_takeoff()`, if it comes
back), `game/tools/test_contracts.gd` (its `KNOWN` entries for I18).

## Done when

- [x] `test_contracts.gd`'s lip claims that name I18 hold on every profile, and their `KNOWN` entries are gone.
- [x] `make rides` passes with no more falls than `main` on either profile; `tools/ride_trace.sh compare` names each
  run that changed, and the ride review is answered.

## Comments

### 2026-11-20

Filed by I12. The rollover at 8 m/s already holds, by 0.01 m: with drag its flight lands at 0.49 m against `LIP_TOL`'s
0.5. It came out of `KNOWN`, and will fail again if the drag or the flight changes it by more.

### 2026-12-16

Closed by ead5bf3 (lips read only where the rider leaves the snow, on the line and 4 m either side of it), 0f7b440
(steering by the way the plank goes), aee2fb3 (the dodge's side) and a7f2667 (the README, and tasks I26, I27, I28 and J2
for what it leaves). `test_contracts.gd`: 117 claims, 117 hold, 0 known, in 26.1 s. `make rides`: quick ok in 119 s,
then 11 steps passed in 459 s at a load of 10 (45/45, 75/75 and 139/139 on skis and the board, the city's 21 on each,
the start and order checks), with 10 falls on skis and 10 on the board. Traced with `tools/ride_trace.sh` against `main`
at 6028731, every run passes on skis and the board and every run moved; falls 14 → 10 on skis and 14 → 10 on the board,
though four runs began to fall (Queens on both, Kinnear Park's two lines on both, Lower Canuck's on the board; task
I26). The other steps that ride the autopilot pass: features, wall_rides, grinds, events, net, spot_book, progression,
progression_restart, biathlon, secrets and secrets_restart on 2026-12-15, and survival, rivals, banked_slalom,
resort_events, free_ride, snow_contact (and off, same), sound (and off, same), resort_winter (and off, same), bus,
walker, heli and one_look on 2026-12-16 (18 steps in 957 s). The ride review's seven findings are answered in the PR:
three are new tasks (I26, I27, I28), and the README names them. PR #6's second review found the race rivals slower,
from the lips read beside the line (on First Hill Kai 81.9 → 90.4 s, Ines 85.4 → 96.4 s): I27 lists them, with a box
for their times. It also split the four falls' causes, which I26 now gives: Kinnear Park on both profiles and Queens on
skis fall with the steering alone, Queens and Lower Canuck's on the board only with the lips and the steering together.
The README's races, the ski areas' events and High Point's goal text (`goals.gd`, which no longer calls 10:16.27 the
autopilot's time) were brought to this branch's gate logs; `tools/validate.sh quick` passed in 116 s and progression
and progression_restart in 24 s.
