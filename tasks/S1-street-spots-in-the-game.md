# S1: Street spots in the game

State: open
Status: ready-for-agent
Lane: City map
Needs: -
Branch: -

## Task

Put `street_spots.json` (942 rails, 807 stair sets, 358 ledges, 576 walls, 11 banks,
22 skateparks) into the scene as collidable features. Rails become thin colliders in a
`rail` group, ledges and walls become boxes in a `ledge` group, and banks become ramps.
Each one carries its spot ID and line as metadata. Watch the 3× relief: the new runs
route round the Blaine Street and West Mercer stairs because the ground there became a
cliff. Measure each spot's drop and pitch on the engine ground, not the true one, and
flag the spots the exaggeration made unrideable rather than placing them as found.

## Touches

`build_scene.gd`, new `scripts/spots.gd`, `56_street_spots.py` if fields are missing.

## Done when

- [ ] A headless probe finds the Blaine Street Stairs rails at their exported line (±0.2 m) and in their collision group.
- [ ] Every placed spot's collider lies within 0.3 m of its line, and the unrideable ones are counted in the README.
- [ ] The city's runs still ride 10/10, or any spot that blocks a run is reported and moved off it.

## Comments
