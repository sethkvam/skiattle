# I16: The climb costs against how the rider climbs

State: open
Status: blocked
Lane: Baker
Needs: I9
Branch: night/I16-the-climb-costs-against-how-the-rider-climbs

## Task

Filed from I9's contract test (`game/tools/test_contracts.gd`, claim 5, on 2026-11-11). The ski areas' path search
(`r40_runs.py`) and the city's fall lines (`51_runs.py`) cost a climb by the same four numbers, which the test reads from
both files: a step climbing up to `SKATE_DEG` (10°) is free, steeper costs `CLIMB_COST_M` (50 m of open snow) a metre
climbed, and `STEEP_CLIMB_X` (10) times that on ground steeper than `STEEP_CLIMB_DEG` (25°). Ridden on made-up planes
by the autopilot, as rides climb:

- **The push doesn't hold speed up `SKATE_DEG`.** The rule's reason, "a 2 m/s² push holds speed up asin(2/9.81),
  11.8°, less the glide's 2°", leaves out air drag. Tucked at 0.5 m/s under `skate_max`, the push holds speed up 9.5°
  on skis, 9.4° on the board and 9.6° on the snowskate, and loses 0.065–0.104 m/s² a second up 10°.
- **The steep factor doesn't describe the rider climbing straight up.** In the middle of the costed grades (17.5°) the
  rider steps up at 0.30 m/s of height, so a metre at 50 m stands for open snow at 15 m/s, a pace the autopilot rides.
  Up 37.5°, halfway from `STEEP_CLIMB_DEG` to `WALL_DEG`, it steps up at `CLIMB_V`, 0.40 m/s, as fast as at 25°. There
  500 m a metre stands for open snow at 198 m/s, against the autopilot's `v_cap` of 26. The factor stands for the board
  stalling on I-405 (README, "Rideable"); straight up, made-up ground doesn't show such a stall, and T3 found the
  board sliding on a traverse there.
- **A free climb across steep ground needs edges.** A line climbing 5° across 37.5° costs nothing. Skis and the board
  keep within 0.43 m of it at their push's speed; the snowskate, whose edges hold 19.3° (`edge_hold` 0.35), slides
  21.7 m off it and slows from 3.4 to 0.7 m/s. The gate rides no runs on the snowskate.

Decide each: `SKATE_DEG` to the grade the push holds, or the push's reason corrected; `STEEP_CLIMB_X` measured, or the
stall it stands for found and named (on a traverse, say) and the test's claim changed to match; and whether the
snowskate needs a cost of its own. Any change to these re-routes lines: rebuild, `make rides`, and the ride review.

## Touches

`pipeline/r40_runs.py`, `pipeline/51_runs.py` (the City map lane's; they keep copies of the four, which I10 will check),
the README ("Rideable", "The fall lines"), `game/tools/test_contracts.gd` (its `KNOWN` entries for I16).

## Done when

- [ ] `test_contracts.gd`'s climb claims hold on every profile, or the claim changed with the reason in the README, and
  the `KNOWN` entries for I16 are gone.
- [ ] Every area keeps its baseline, the city rides 21/21 on both profiles (`make rides`), and the ride review is answered.

## Comments

### 2026-11-11

Filed by I9.
