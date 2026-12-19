# F5: The Salish Steps' foot on the engine's ground

State: closed
Lane: City map
Needs: -
Branch: night/F5-the-salish-steps-foot-on-the-engine-s-ground

## Task

Filed by I19 (2026-12-17). `pipeline/market.py` builds the Salish Steps down to the lowest reading of the raw DEM round
their outline (`bot_y`, 7.82 m in the engine), but the ground the game rides there, at the foot on Pike Street's line, is
7.10 m. So the flight ends over the plaza instead of on it. Where the run crosses it, at 2,074–2,076 m:

| | Along the line | Height (engine) |
|---|---|---|
| The steps above | 0.62 m treads, 0.5965 m risers | |
| The last tread | 0.26 m deep, x −875.59 to −875.85 | 8.42 m |
| The plaza's snow past it | | 7.10 m, 1.32 m down |

I19 rides a flight as the slope through its nosings, but a 1.32 m drop is past the floor snap's 0.62 m reach, so the rider
flies off the last tread. It was the one hard landing left on the steps: at the autopilot's old 8 m/s there the rider fell
on every profile (4.3–4.9 m EFH), and I19 had the autopilot read that lip as the rider lands it, at 4 m/s. It lands there
at 2.62 m EFH on skis, 2.69 m on the board and 2.66 m on the snowskate, 0.31–0.38 m under a fall, and a player who comes
down the steps faster still falls at their foot. So do the race rivals, who come off no lip slower than 8 m/s: in
`test_rivals.gd` Kai, Ines and Wren each land there at 4.1–4.3 m EFH, a fall each (before I19 Kai and Wren fell on the steps
above, and Ines on neither).

Build the flight down to the ground the engine has at its foot, with whole treads and risers of at most `FLOOR_SNAP`, as
the real steps meet the plaza.

## Touches

`pipeline/market.py` (the Salish Steps' `bot_y` and their count), with the city rebuild its PR names. It moves Pike
Street's ride: `make rides` and the ride review.

## Done when

- [x] Along Pike Street's line no riser of the Salish Steps is over `FLOOR_SNAP`, the last one down to the plaza's snow
  included, read off the built scene's collision with rays.
- [x] `make rides` passes with Pike Street to the piers leaving the steps' foot without a flight long enough to count as a
  landing (0.15 s) on skis and the board, and no more falls than `main` on either profile; the ride review is answered.
- [x] In `test_rivals.gd` none of Kai, Ines and Wren falls on Pike Street past 1,950 m.

## Comments

2026-12-19: The cause is the outline, not `bot_y`. `bot_y` comes out at 6.63 m, already under the plaza, so the flight's lowest
treads lie at 7.22 and 7.82 m. They run north-south, but the west end of the walk's OSM outline lies 20° off them, so it cut
those two away on Pike Street's line and left the third, at 8.42 m, as the last. 360c14a carries the lowest treads whole out
to the outline's westmost corner, as the real steps run on past it (OSM ways 1320933922 and 1320933923). `bot_y`, the count,
the 0.5965 m risers and the 0.62 m treads stay. Read off the rebuilt `overlook_walk.glb`, the line now comes down 8.42, 7.82
and 7.22 m onto a plaza at about 7.17 m in `heights.exr`, which the rebuild wrote byte for byte as `main`'s.

2026-12-19: Done in 360c14a (the treads, and `test_rivals.gd` printing where each rival falls) and the ride review's fixes after
it, which build the same model byte for byte. The worktree's city was rebuilt with `make city FROM=50` (1,005 s).

- Rays 5 cm apart down Pike Street's line in the built scene (`probe_collision.gd`): 27 risers, the highest 0.60 m, the last
  0.06 m onto the plaza's snow. The same rays on `main`'s scene read 1.32 m there.
- `make rides` (`RIDE_JOBS=4`): quick in 116 s, then 11 steps in 559 s, with 21/21, 45/45, 75/75 and 139/139 on skis and the
  board. Pike Street takes 216.38 s on skis (223.97 s) and 237.18 s on the board (244.73 s), each with the one fall off
  MarketFront's terrace it had. Traced every tick, neither leaves the snow on the steps or at their foot, where each flew
  0.33 s before. `tools/ride_trace.sh compare` names no other city run that moved.
- `test_rivals.gd`: Kai, Ines and Wren fall once each on Pike Street, at 1,918-1,919 m, and nowhere past 1,950 m. Before, each
  also fell at 2,076 m, at 4.1-4.3 m EFH.
- Ride review: no ride defect. The corner was picked by a fixed easting, which a shifted outline would have shrunk in silence;
  it is now read off the outline, and the export stops if the foot ends over `FLOOR_SNAP`. The rest is answered in the PR.
