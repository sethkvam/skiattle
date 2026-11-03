# C1: Off the skis: walk and climb buildings

State: open
Status: blocked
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

- [ ] A headless test steps out at the foot of the Blaine Street Stairs and walks up them in the time the cited stair rate gives (±10 %).
- [ ] It climbs a punched-window facade to the roof, is refused by a curtain wall, then clicks in on the roof and rides off from a standstill with no speed jump at the switch.
- [ ] A 5-minute random walk never leaves the walker inside a mesh or under the ground.

## Comments
