# I16: The climb costs against how the rider climbs

State: closed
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

- [x] `test_contracts.gd`'s climb claims hold on every profile, or the claim changed with the reason in the README, and
  the `KNOWN` entries for I16 are gone.
- [x] Every area keeps its baseline, the city rides 21/21 on both profiles (`make rides`), and the ride review is answered.

## Comments

### 2026-11-11

Filed by I9.

### 2026-11-13, closed

Each number decided, ridden on made-up planes in `test_contracts.gd` on skis, the board and the snowskate; I16's three
`KNOWN` entries are gone (91 claims, 58 hold, 33 known for other tasks, 0 fail):

- **`SKATE_DEG` stays 10°, its reason corrected.** The push holds speed up 9.4–9.6° (the old reason left out air drag),
  and up 10° loses 0.065–0.104 m/s², so it still skates 14–30 m of height before the step-up's 1 m/s; the longest
  unbroken free climb on a ski area's line gains 4.3 m, and on the city's 5.7 m. 9° was tried: it moved 50 lines and laid Highland Park's fall line over a
  7.8 m drop that failed `city_runs_ski` (8.06 m/s hit), so it was dropped and the data rebuilt at 10°. The claim is
  now that the push holds speed within 1° of `SKATE_DEG` (a choice) and the rider still skates up it after 10 s.
- **`STEEP_CLIMB_X` stands for a stall, named.** Past asin(`CLIMB_V` / 0.6 m/s) = 41.8° the step-up is slower than the
  ride test's stuck speed and the autopilot's hop throws the rider back; ground over 25° by its 5 m slope holds such
  faces on the ski areas' 2 m grids (1.3–2.4 % at 25–30°, 0.1–0.2 % below). The test rides the costed pace at 33.4°
  without the factor and the stall at 45.9° with the hop held off; no plane binds the factor or the 25°.
- **The snowskate gets no cost of its own.** Its free traverse is ridden across the 19.3° its edges hold; the README
  gives how far it slides off steeper ones and how much the lines climb that way.

No pipeline number changed, so no line moves. Checks: `tools/validate.sh quick`, `contracts`, and `make rides` (11
steps: the city 21/21 on skis and the board, Baker 45/45, Stevens 75/75, Crystal 139/139 on both, start check, ride
order) on data rebuilt to lay every run where main's does. The `ride-reviewer` read it; the PR answers each finding.
Commits: `0980b55` (the decisions and claims), `4e1b7bc` (the first review's answers), `22885a2` (main merged, I10's
names kept) and `21e8030` (the second review's answers); `quick` passed again after the merge (`contracts`: 91 claims,
58 hold, 33 known, 0 fail).
