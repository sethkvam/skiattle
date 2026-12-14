# L2: Events at the ski areas: the crosses, Bear Pits and the Exterminator

State: closed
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

- [x] A headless test rides the Brennan's Trail cross from qualification to its final under the autopilot with no wall hit, and the result reaches the career file.
- [x] The Queens cross and the Exterminator finish under the autopilot on skis and on the board, and the Exterminator's medal times are the autopilot's, with their rule in the README.
- [x] The Crystal freeride starts at its gate, ends through its arch and is never put back on a line, and the README gives the face's vertical, median slope and share over 50° on K4's ground.
- [x] Every ski area holds its baseline on both profiles.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`). GAME_LOOP's course figures were measured before K4 and K5 moved the ground (2026-10-23): measure again before placing.
- 2026-11-03: the audit's evidence, checked on `main`'s data before placing anything (`pipeline/game_loop_courses.py --events`). One claim is wrong: "K4 put Crystal on its own point cloud" doesn't reach Crystal Peak's face. Its whole line is on the 1/3 arc-second DEM (`ground_source.tif` code 3) and its face is 92 % that and 8 % filled, with no lidar, so GAME_LOOP's rule still takes Bear Pits (351 m, 34.4 deg, 7 % over 50 deg, all lidar). "These are data and a test" is also short by a little: `ride.gd` had no `timed` event, whose run would have gone to the judged path with no medals by time, and it showed another map's cross as 0.00 km, so it gained a `timed` branch and a `length_m` fallback. The figures moved slightly: Brennan's Trail is 1183 m as a whole run (1179 m was the window search's), and the Exterminator 1093 m and 552.1 m (not 1098 m and 553 m). Queens holds. `ground_strip` works from a resort's Terrain3D unchanged.
- 2026-11-03: `events.json` and the README had Cowboy Cliffs' arch at its line's lowest point, 327 m under the gate. The line has moved since: the arch is 280 m under it, and the line falls 9.5 m more in the 38 m to its end. This corrects the text and leaves `arch_s_m` at 808 for the owner to decide. `docs/GAME_LOOP.md`'s table of faces is also out of date; it's the Design lane's, so it stays, and the new figures are in the README.
- 2026-11-03: all four boxes ran on `6240c80`, but the gate hasn't passed, so this stays open. `tools/validate.sh` stopped at survival: its 600 s limit under load 83 (1 min average at the failure), with the tick budget's 2 ms at the 99th percentile read as 5.055 and 4.620 ms. L2 doesn't touch `survival.gd` or what it calls. The steps after survival ran by hand, once each, and passed. To close: a strict `tools/validate.sh` on a quiet machine, then step 4 of `tasks/README.md`. The ride review ran; the PR answers its findings.

### 2026-11-03: closed

Closed on `integration-2026-11-03`. `tools/validate.sh` on `integration-2026-11-03` at `475df7a`, merged with `main` at `e538640` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine, with `resort_events` in it. Against X1's rivals Brennan's Trail reads silver and Queens gold on skis; the ski pin stays. Bear Pits' medals are on S4's scale (`8dad21c`), and with R4's clearing its fall is the lip at 157 m. Cowboy Cliffs' arch stays where it is, the owner's to decide.
