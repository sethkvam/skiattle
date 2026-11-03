# R4: Tree runs in the city

State: open
Status: ready-for-agent
Lane: City map
Needs: -
Branch: night/R4-tree-runs-in-the-city

## Task

*Owner idea: "trees".* Add one or two runs through dense lidar forest: Discovery Park,
Seward Park, Schmitz Preserve or the Interlaken ravine. Fix the known limit that a skier
passes through a small conifer's low boughs: add bough colliders for conifers under
about 6 m, streamed like the trunks, in the city and at the ski areas.

## Done when

- [ ] The autopilot finishes the new runs, `test_tree_collision` covers bough hits, and the frame-time cost of the streamed colliders is reported.

## Comments
