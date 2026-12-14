# R4: Tree runs in the city

State: closed
Lane: City map
Needs: -
Branch: night/R4-tree-runs-in-the-city

## Task

*Owner idea: "trees".* Add one or two runs through dense lidar forest: Discovery Park,
Seward Park, Schmitz Preserve or the Interlaken ravine. Fix the known limit that a skier
passes through a small conifer's low boughs: add bough colliders for conifers under
about 6 m, streamed like the trunks, in the city and at the ski areas.

## Done when

- [x] The autopilot finishes the new runs, `test_tree_collision` covers bough hits, and the frame-time cost of the streamed colliders is reported.

## Comments

- 2026-11-03: the box's checks have run on this branch's rebuilt data. `test_runs.gd` finishes both new runs on skis and on the board; `test_tree_collision.gd` covers the boughs on all four maps, and prints the frame time with and without them. Figures are in the README, Forest runs and boughs.
- 2026-11-03: open for the strict gate. `tools/validate.sh` hasn't passed end to end: the survival's tick budget failed at a load of 28 (6.706 ms at the 99th percentile against 2 ms), and at the parent's word the other steps ran by hand, once each. The parent runs `tools/validate.sh` on a quiet machine; close this when it passes.
- 2026-11-03: the main checkout's data needs this branch's steps after the merge (the PR gives them). Don't rerun `56_street_spots.py` for it. Main's `street_spots.json` is from 2026-10-25, before S7, and rebuilding it with S7's rules fails `test_wall_rides.gd` (31 wall sites set aside against a limit of 25), with or without boughs.

### 2026-11-03: closed

Closed on `integration-2026-11-03`. `tools/validate.sh` on `integration-2026-11-03` at `475df7a`, merged with `main` at `e538640` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine. The README now says plainly that Crystal's falls went from 6 to 3 by deleting two trees with the 12 m corridor, plus a knock-on lip fall, and reports the node's own `update` p99. Interlaken's falls are task R5. The 12 m clearing stays, for the owner to weigh.
