# I10: One home for each number the rider's files copy

State: open
Status: blocked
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

- [ ] Each Godot-side fact in the table has one home, and `grep` finds no other copy of its number.
- [ ] `tools/ride_trace.sh diff` reads every traced ride the same before and after (byte for byte), on all three profiles.
- [ ] The pipeline check fails when a Python copy is changed alone, and passes on the branch.
- [ ] `tools/validate.sh quick`, `make rides` and the ride review pass.

## Comments

### 2026-11-11

Filed from the coupling investigation at the owner's request, third of four (G10, I9, I10, I11). Needs I9, whose
contract tests should catch any model this would carry over wrong.
