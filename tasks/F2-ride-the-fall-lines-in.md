# F2: Ride the fall lines in the gate

State: closed
Lane: City map
Needs: -
Branch: night/F2-ride-the-fall-lines-in

## Task

The run picker lists the fall lines after the ten hand-picked runs and the three event courses
(README, Playing; `ride.gd` `_setup` puts every course whose kind isn't "hand-picked" after them;
`pipeline/40_courses.py` traces one from every local summit and `tools/build_scene.gd:170` gives them
the kind "fall line"), and a player can click any of them. The gate never rides them:
`tools/test_runs.gd:69` rides only "hand-picked", "piste" and "event". The one place a fall line is
ridden, the survival, found that the autopilot stalls 137 m from the end of the High Point fall line
"in a timed run too" (README, Zombie survival, Known limits), so at least one run in the menu is known
not to finish, and the rest are unknown. A player who picks one can be stuck with no message: the
ride's own reset fires only at 60 m off the line or 30 m under it.

Ride every fall line in `test_runs.gd` under the ride test's rules (finish, within 12 m of the line,
never under 0.6 m/s for 3 s, no hit over 8 m/s), on both main profiles. For each one that fails, fix its
line in `40_courses.py` or `51_runs.py` (a start on the snow, a stretch rerouted round a building or
water, an end moved up from a dead flat), or take it out of the picker with the reason in the README,
as T1 brought the ski areas' runs to 252/252. The High Point stall is a line that goes flat: look at
whether the course should end where pushing can't carry it, as K4's reroute ends a course "at the
bottom of a final climb". Report the count and each failure as the README's ski-area sections do.

## Touches

`tools/test_runs.gd` (kind "fall line"; a ride-review file), `pipeline/40_courses.py` and `51_runs.py`
(the lines), `tools/validate.sh` (the city's count), `game/seattle.tscn` (rebuilt), the README's Playing
section and Verification rows.

## Done when

- [x] `test_runs.gd` rides the fall lines by default, every fall line left in the picker rides on skis and on the snowboard under the ride test's rules, and each one taken out is named in the README with why.
- [x] The High Point fall line finishes, or ends where a rider can reach, and the survival's known limit about it is updated.
- [x] The hand-picked and event courses' ride traces are unchanged, and the `ride-reviewer` has read the diff.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`).
- 2026-11-09: closed by `night/F2-ride-the-fall-lines-in` (4946dae, 8246e65, and the README in 7cda5fb, c7b4021,
  21908fa and the last commit). On `main` at fcb7ad8, 1 of the 6 fall lines passed on both riders (Highland Park).
  `51_runs.py` now lays them on the engine's ground (README, The fall lines, ridden), `50_export_engine.py` no longer
  writes them, and `test_runs.gd` rides kind "fall line" by default. Box 1: the gate's `city_runs_ski` and
  `city_runs_snowboard` read 21 runs, all pass, the six fall lines among them; none is taken out of the picker. Box 2:
  High Point ends 198 m short, at the foot of the hump the survival stalled on, and finishes in 371.9 s on skis and
  385.6 s on the board (385.7 before T6 merged); the survival's known limit says so. Box 3: `tools/ride_trace.sh record` on `main`'s
  `test_runs.gd` and scene, and on this branch: the 15 hand-picked and event courses are the same on every tick on
  skis and on the board; the `ride-reviewer` read the diff, and the PR answers its findings. The full gate
  (`tools/validate.sh`, as `tools/gate_steps.py` names for a diff that touches it) passed at 8246e65 in 2688 s,
  `validate: ok (all)`. The survival's seed-13 figures moved (12:05.1 gold on skis, 11:26.0 on the board with T6 merged; 11:31.1 and
  11:41.1 on `main`, each ridden twice), and the README says so. After the merge the main checkout needs
  `51_runs.py --fall-lines` and `make city-scene`, or its city ride steps ride the old lines and fail.
