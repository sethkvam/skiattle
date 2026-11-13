# I10: One home for each number the rider's files copy

State: closed
Lane: Rider
Needs: I9
Branch: night/I10-one-home-for-each-copied-number

## Task

The coupling investigation of 2026-11-11 (the owner's thread) listed the facts that live in more than one of the
rider's files. All of them agree today, and each is typed separately, so nothing stops them drifting apart:

| Fact | Copies |
|---|---|
| Course points sit 1 m over the snow | About 13. Written by `r40_runs.py`, `51_runs.py`, `r41_banked_slalom.py`. Read by `autopilot.gd`, `ride.gd` (−0.85), `race_ride.gd`, `features.gd`, `rivals.gd`, `markers.gd`, `freeride_ride.gd` |
| A landing needs 0.15 s of air | `rider.gd` (a literal), `autopilot.gd` (a literal), `WALL_RIDE_MIN_S` |
| The autopilot's lip EFH, 0.5 m short of a crash | `LIP_EFH` 2.5 typed beside `Rider.EFH_CRASH` 3.0 |
| The braking and turn plan | `Autopilot.allowed()` and `Rivals.Bot.plan` hold the same logic twice; `PLAIN_A` 6.0 says it is "Autopilot's a_lat" |
| The steering gain 2.5 | `autopilot.gd`, `rivals.gd`, `free_ride.gd` |
| A run's time limit, length/2 + 120 s | `test_runs.gd`, `race_ride.gd`, and five tests |
| The finish, length − 3 m | Five places |
| Off the map, 30 m under the lowest point | Three places |
| The pipeline's model of the rider | `START_M` 50, `START_DROP_M` 1.5, `CLIFF_M` 3, `SKATE_DEG` 10 and the climb costs, in `51_runs.py` and `r40_runs.py`; they assume `rider.gd`'s `EFH_CLEAN`, `EFH_CRASH` and the profiles' push |

Give each Godot-side fact one home and have the others read it: a constant on the class that owns it (`Course`
for the 1 m and the finish, `Rider` for the air and the EFHs), and one plan function that the autopilot and
`Bot` share. A refactor, not a behaviour change: every traced ride stays byte for byte the same.

For the pipeline, don't derive Python from GDScript. Add a small check, run by the `tools` step, that the Python
copies match the game's constants, so a change on one side fails the gate until the other follows.

Leave alone two things this task doesn't decide. One is `test_runs.gd` starting its rider 1.15 m over the snow
where the game starts it 0.15 m (a one-line fix that moves every trace: the owner's call). The other is the
different "how far off the line" rules (the test's 12 m, the game's 30 and 60 m, `groom`'s 4 m band), which are
different questions. Name both in the PR.

I9's contract tests go first, so a model that turns out wrong is found before this moves it.

## Touches

`game/scripts/course.gd`, `rider.gd`, `autopilot.gd`, `rivals.gd`, `ride.gd`, `race_ride.gd`, `features.gd`,
`markers.gd`, `freeride_ride.gd`, `free_ride.gd`, `game/tools/test_runs.gd` and the five tests with the time limit;
a new check under `tools/` (or in `tools/test_tools.sh`) for the pipeline's copies. `course.gd` is an input of the
scenes' stamps (`tools/check_scenes.py`), so the main checkout needs `make build` after this merges: say so in the PR.

## Done when

- [x] Each Godot-side fact in the table has one home, and `grep` finds no other copy of its number (but one, below).
- [x] `tools/ride_trace.sh diff` reads every traced ride the same before and after (byte for byte), on all three profiles.
- [x] The pipeline check fails when a Python copy is changed alone, and passes on the branch.
- [x] `tools/validate.sh quick`, `make rides` and the ride review pass.

## Comments

### 2026-11-11

Filed from the coupling investigation at the owner's request, third of four (G10, I9, I10, I11). Needs I9, whose
contract tests should catch any model this would carry over wrong.

### 2026-11-12

Done. Each fact in the table has one home: `course.gd` holds the line's (`LINE_OVER_M`, `START_OVER_M` behind ride.gd's
0.85, `FINISH_M` and `finished()`, `time_limit()`, `OFF_MAP_M`, and `snow_at()` and `start_at()` for the scripts and
tests that wrote out `point_at(t) + Vector3.DOWN * …`). `rider.gd` holds `LAND_AIR_S`, which `WALL_RIDE_MIN_S` reads.
`autopilot.gd` holds `A_LAT`, `V_CAP`, `STEER_GAIN`, `LIP_EFH` as `EFH_CRASH` less 0.5 m, and `carry_back()`, one
PLAN_STEP of the plan, which `allowed()` and `Bot.plan()` share with `_turn()` and `_lips()`. Each keeps its own loop:
the table caps at `v_cap` every metre and carries back from the finish, and `allowed()` doesn't. Which is right is I14's
to decide, so this moves neither (I9's closing note). free_ride's and survival_ride's own `OFF_MAP_M` (30 m under the
ground) read `Course.OFF_MAP_M` too. The pipeline names its copies as the game does in `51_runs.py`, `r40_runs.py`,
`r41_banked_slalom.py`, `secret_library.py` and `secret_suzzallo.py`. `tools/check_copies.py` holds the 12 copies to
the game in 18 places, and the tools step runs it.

`grep` finds one copy of a table fact left: `rider_figure.gd:564`'s 0.15 s, in the figure's absorb after a landing.
Reading `Rider.LAND_AIR_S` there would make the figure, a leaf script that ghost, walker and capture also load,
preload `rider.gd`, which preloads it. That cycle isn't worth one literal in a pose that moves nothing. The other hits
share a number, not the fact: walker.gd's 2.5 turn gain, markers.gd's 3 m clamp on a banner's direction, the pipeline's
level ray 1 m over the snow, and `test_runs.gd`'s 1.15 m start (`probe_start.gd` and test_web's `_trial` place riders the
same way), which the task leaves to the owner, as it does the different "how far off the line" rules. `WALL_CRASH_V`
(7.67 m/s) is √(2g·`EFH_CRASH`) rounded; deriving it would move the walls by 0.002 m/s.

Closed by `9080b2a` (taking it), `9dd31b5` (the homes, the shared plan step, the named Python copies and the check),
`57b6139` (the copies the ride review found; the check reads a game constant only as a bare number) and the commit with
this note (README, AGENTS.md). Checks on 2026-11-12:
- `tools/ride_trace.sh` recorded the city and the three ski areas on skis, the board and the snowskate on main's
  scripts (712 s) and on this branch after `make build` (581 s). `diff` read all 12 traces `same:`, 840 runs.
- A scratch script ran main's `allowed()`, `read_steps()` and `plan()`, copied verbatim, against the new ones on all 280
  courses and three profiles: 2,026,536 comparisons, 0 differ.
- `trace_game_mode.gd` (9 rides through `ride.gd`, 87,358 lines) reads the same as main's.
- `test_tools.sh` passes. Each of these, changed alone, exits 1 naming the copy and the game's number: `r40_runs.py`'s
  `LINE_OVER_M` to 1.2, `rider.gd`'s `EFH_CRASH` to 3.5, the snowboard's `skate` to 2.5, and `course.gd`'s
  `LINE_OVER_M` turned into an expression.
- `make rides` passed in 480 s. Its quick gate read `validate: ok (quick) in 84 s`; the rides the city 21/21 on both
  planks, Baker 45/45, Stevens 75/75 and Crystal 139/139 on both, `start_check` and `ride_order` passing.
- The steps that read the changed code passed, after `make suzzallo` built the Reading Room, which main's checkout also
  lacks (`docs/OVERNIGHT.md`, the merge step). `make suzzallo` ran the edited `secret_suzzallo.py` and its `--verify`.
- The ride review found nothing that moves a ride. Its four low findings are answered in the PR.
