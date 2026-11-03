# L2: Events at the ski areas: the crosses, Bear Pits and the Exterminator

State: open
Status: ready-for-agent
Lane: Baker
Needs: -
Branch: night/L2-events-at-the-ski-areas

## Task

`docs/GAME_LOOP.md` gives each ski area its events (section 3, the "Ten hours" table): Stevens a cross
on Brennan's Trail and the Cowboy Cliffs freeride; Crystal a cross on Queens, a freeride on Bear Pits
("Crystal Peak's face once its ground is lidar, Bear Pits until then") and "the long Exterminator race
(1098 m, 553 m drop)"; Baker the banked slalom. `game/events.json` has the Cowboy Cliffs freeride and
K3's banked slalom and nothing else off Seattle: a player who takes the bus finds timed runs only. L1
built the formats and K3 showed an event at a ski area rides in the gate
(`tools/test_banked_slalom.gd`), so these are data and a test:

- **Brennan's Trail cross** (Stevens): the whole run, 1179 m, 225 m, 10.8° (GAME_LOOP, "Other city
  fits", measured by `pipeline/game_loop_courses.py`), format `cross`.
- **Queens cross** (Crystal): its first 1296 m, 228 m, 10.0°, format `cross` with `s1_m`.
- **The Exterminator** (Crystal): 1098 m, 553 m drop, a timed event with medal times from the
  autopilot's time on skis, as the biathlon's are ("Medal limits are the skis'", README, Biathlon), and
  the README saying so.
- **A second freeride at Crystal.** K4 put Crystal on its own point cloud, so measure Crystal Peak's
  face and Bear Pits again with `face()` in `game_loop_courses.py` and take the one GAME_LOOP's rule
  picks (the steeper face on lidar ground), with a gate and an arch as Cowboy Cliffs has.

A cross heat needs ground for the other riders away from the camera (`Events.ground_strip`, built from
Terrain3D in Seattle); check that a resort's `Terrain3D` gives it the same way. The run picker already
greys an event "by bus" when its venue is another map (`ride.gd` `_fill_events`), so the menu needs no
change. The crosses' medals go by place, as Admiral Way's do.

## Touches

`game/events.json`, `pipeline/game_loop_courses.py` (the two faces measured again), a headless test that
rides Stevens' and Crystal's events (`tools/test_events.gd` rides Seattle; a new
`tools/test_resort_events.gd`, or `test_banked_slalom.gd` widened to every ski-area event),
`tools/validate.sh` (one more run), the README's Events table and a note under Ski areas. If `ride.gd`
or `events.gd` needs a change for a resort, coordinate with the Game mode lane.

## Done when

- [ ] A headless test rides the Brennan's Trail cross from qualification to its final under the autopilot with no wall hit, and the result reaches the career file.
- [ ] The Queens cross and the Exterminator finish under the autopilot on skis and on the board, and the Exterminator's medal times are the autopilot's, with their rule in the README.
- [ ] The Crystal freeride starts at its gate, ends through its arch and is never put back on a line, and the README gives the face's vertical, median slope and share over 50° on K4's ground.
- [ ] Every ski area holds its baseline on both profiles.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`). GAME_LOOP's course figures were measured before K4 and K5 moved the ground (2026-10-23): measure again before placing.
