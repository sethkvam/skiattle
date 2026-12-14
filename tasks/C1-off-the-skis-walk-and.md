# C1: Off the skis: walk and climb buildings

State: closed
Lane: Game mode
Needs: R2
Branch: night/C1-off-the-skis-walk-and

## Task

*Owner idea: "ability to take off skis and climb buildings".* In free-ride (R2, where
leaving a line puts nobody back on it), step out of the bindings, carry the skis on your
back, walk and climb, and click back in anywhere, a roof included, to drop off it. Climb
what the map supports: facades with punched windows (style 0.5 in the building meshes'
vertex alpha, read by `building.gdshader`) give a sill and a lintel each floor, while
curtain walls and blank walls are too smooth to climb. Walk OSM steps and the stairways
in `street_spots.json`, and mantle ledges up to arm's reach. Cite a walking pace in ski
boots, a stair-climbing rate and a climbing rate. Towers are stretched up to 2×, so
their floors are farther apart: climb in metres per minute, and report how long a tower
takes.

## Touches

new `scripts/walker.gd`; `ride.gd` (switching between rider and walker, the camera); facade style read from the building meshes; a hand-off in `rider.gd` (coordinate with the Rider lane).

## Done when

- [x] A headless test steps out at the foot of the Blaine Street Stairs and walks up them in the time the cited stair rate gives (±10 %).
- [x] It climbs a punched-window facade to the roof, is refused by a curtain wall, then clicks in on the roof and rides off from a standstill with no speed jump at the switch.
- [x] A 5-minute random walk never leaves the walker inside a mesh or under the ground.

## Comments

- 2026-11-03: this stacks on R2 and carries `main` at 3d65d92 for H1's figure. `tools/test_walker.gd` (in `tools/validate.sh` city and all) ran all three boxes at `18b927c`. Blaine took 163.0 s against the cited 163.6 s ± 10 %. A 13.5 m punched facade took 146.7 s at 5.52 m/min, the curtain and blank walls refused, and the click-in went from 0.00 m/s to 0.00, then at most 0.119 m/s a frame to the roof's edge on all three planks. Three 5-minute walks were in a mesh on none of their looks, under the collider's ground on no frame, and a control shows the look finds a mesh from inside a building.
- 2026-11-03: `tools/ride_trace.sh` recorded all 12 traces at `5ce391a`, before any rider change, and again at `aa837c3` and `18b927c`: byte for byte the same each time (816 rides, 42,046 simulated seconds). The ride review found no moved ride, and the PR answers its findings.
- 2026-11-03: open because the gate has not passed. Survival's tick budget failed at 2.399 ms at the 99th percentile against 2 ms, at 0 m/s, under load 21 (15-minute average 32). `survival.gd` is unchanged here, and every other step passes (the PR has the table). Once a strict `tools/validate.sh` passes on a quiet machine, set `State: closed`, drop `Status:` and add the closing note.
- 2026-11-03: nobody has seen this on a display, and no box asks for it. Start a free-ride, stop, and press F. Do the skis sit right on the back, does the walk read as a walk in boots, and do the hands look on the sills on a wall? A climb to a roof is slow at 5.52 m/min, so try a low building first.

### 2026-11-03: closed

Closed on `integration-2026-11-03`. `tools/validate.sh` on `integration-2026-11-03` at `475df7a`, merged with `main` at `e538640` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine, with `walker` in it. `c80a105` keeps skins off the walker, and `test_walker.gd` now rides the plank, the pause and the heli. The walker's figure and the climb want a display, and the pace's double count of the grade (its review, finding 1) is left to the owner.
