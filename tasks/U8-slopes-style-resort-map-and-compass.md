# U8: Slopes-style ski resort map and compass

State: open
Status: ready-for-human
Lane: Game mode
Needs: -
Branch: night/U8-slopes-style-resort-map-and-compass

## Task

During the Stevens Pass Hogsback review (V16), the owner noted: *"really hard to identify where this is. map is bad. no compass. improve map (at ski resorts) mimicking Slopes app (see screenshots)"*.

Overhaul the ski-resort map overlay (Baker, Stevens, Crystal) and add a compass so a player can orient themselves on the mountain and immediately find any lift or run, inspired by the Slopes app's interactive digital trail maps:

- **Compass:** Add a clear, readable compass (`N`/`E`/`S`/`W` dial or heading tape that rotates with the rider/camera) both on the resort map overlay and optionally on the ride HUD so players can tell which direction they are facing (e.g. south toward the sun).
- **Slopes-style trail map clarity:**
  - Crisp shaded-relief / elevation contour background with peak/summit elevation callouts.
  - Runs drawn in clear difficulty colors (green, blue, black, double-black) with readable, non-overlapping labels (preserving U4's no-overlap guarantee).
  - Lifts drawn as distinct lines with prominent lift-name labels (e.g. *Hogsback Express*) and top/bottom terminal markers.
  - Live rider position marker, heading cone/arrow, and recent run breadcrumb trail.
- **Find / jump ("Where is...?"):** Add a lightweight search/filter box or lift/run quick-finder on the resort map overlay so typing a lift or run name highlights/centers it and lets the player jump or orient straight to it.
- **2D / tilted 3D toggle (optional stretch):** If clean and fast in Godot, support toggling between flat 2D north-up and tilted 3D perspective (or heading-up) like Slopes.

Keep Seattle's free-ride map working cleanly (`test_free_ride.gd` and `test_heli.gd` must keep passing), and preserve U4's non-overlapping label placement checks across 1920 × 1080 and 1280 × 720.

## Touches

`game/scripts/map_overlay.gd`, `game/scripts/free_ride.gd`, `game/scripts/hud.gd`, `game/scripts/resort.gd`, `game/tools/test_free_ride.gd`, `README.md`.

## Done when

- [x] A compass (`N`/`E`/`S`/`W`) shows the live heading on the resort map overlay and during riding, verified headless against known camera/rider yaws (north `-Z`, east `+X`, south `+Z`, west `-X`).
- [x] On Baker, Stevens and Crystal, the resort map renders shaded relief/contours, difficulty-colored runs, distinct labeled lifts, live rider position + heading + breadcrumb, and a quick-find search for lifts and runs (e.g. searching "Hogsback" finds Hogsback Express).
- [x] Headless at 1920 × 1080 and 1280 × 720, U4's non-overlapping label checks still pass on Seattle and all three ski areas, and `test_free_ride.gd`, `test_heli.gd`, and `tools/validate.sh quick` pass.
- [ ] Owner reviews the new resort map and compass on a display at Stevens Pass (and can immediately locate Hogsback Express and orient south).

## Comments

### 2026-12-14

Filed from the owner's V16 display review at Stevens Pass, with Slopes app trail-map screenshots as visual reference (shaded relief, difficulty-colored runs, prominent lift labels, live rider location/breadcrumb, `N`/`E`/`S`/`W` compass dial, 2D/3D toggle, and "Where is...?" search bar).

### 2026-12-14: built, waiting on a display

Built on `night/U8-slopes-style-resort-map-and-compass` as `scripts/compass.gd` (bearings and the dial), `scripts/compass_tape.gd` (the ride HUD's heading tape), `scripts/map_relief.gd` (the ski areas' picture: Horn hillshade, 20 m contours with index contours, the lidar forest and summit heights) and a reworked `scripts/map_overlay.gd`: on a ski area the map opens on its runs and lifts rather than the whole 7 by 6 km, draws each run in its difficulty's colour on a white casing and each lift as a purple line from a bottom dot to a top triangle with its name on a purple pill, keeps a breadcrumb trail and a view cone, and has a left column with the find box, a compass dial and a key. Z shows the whole map. `free_ride.gd` passes each run's name and rating to the map, and `heli.gd` each lift top's lift name. No file on the ride reviewer's list changed, so no trace or review was needed. The README's "The ski areas' maps and the compass" gives the numbers, sources and limits.

The first three boxes rest on these runs, all after the last code change:

- `test_free_ride.gd` (`free ride: PASS in 92.9s`): a test camera at yaws 0, -90, 180, 90, -45 and -225°, tilted and straight down, reads N, E, S, W, NE and SW on the tape and on the map's dial, and the rider's heading and its triangle on the map agree; the tape clears the longest course name and the speed. At Stevens Pass after 5 minutes on the autopilot: 261 breadcrumbs in 4 trails, 2.1 km; "/" then "Hogsback" typed as key presses holds the ride still (0.00 m moved), calls no heli, and finds Hogsback Express alone; Enter takes it, and the tape reads W 283°, 483 m, the bearing the test works out itself.
- `test_map_labels.gd` (`map labels: PASS in 28.3s`): U4's and U7's checks on Seattle and on each ski area's own map and whole map at 1920 × 1080, 1280 × 720, 2560 × 1080 and 3024 × 1898, every lift named on its own map (Baker 8, Stevens Pass 10, Crystal Mountain 10), the picture and its summits baked for each, and the find listing every lift and named run by its name, and every lift by its first word, on all three.
- `test_heli.gd` (`heli: PASS in 33.1s`) and `tools/validate.sh quick` (`validate: ok (quick) in 117 s`).
- `capture_ride.gd map`, run headless to check it rides (`capture_ride: PASS`), with the new Stevens Pass views and its check that "Hog" finds Hogsback Express.

"Renders" in the second box means the picture, lines and labels were made headless on all three, the drawing code ran in the capture at Baker and Stevens Pass, and the pictures of all three were checked as CPU drawings; how it looks on a display is the fourth box's. The optional 2D/3D toggle was left out: the map stays flat and north up (README, known limits). Summits show their heights but not their names, since OSM's peaks never reach the game.

### 2026-12-14: for the owner, at a display

Start a free-ride at Stevens Pass and press G. Say whether you can tell where you are at once: the shaded relief and contours, the runs' colours, the lift names on their lines, your pink triangle with its cone and trail. Press "/" and type "hog", then Enter: Hogsback Express should light up gold with a dashed line from you. Press G to close the map, and turn until the compass tape at the top reads S 180°: the gold diamond and the line under the tape (its name, the distance and how far to turn, such as "Hogsback Express  483 m  103° right") should say which way to go. Press Z on the map for the whole area and Z again to come back. `capture_ride.gd map` leaves `ride_map_stevens.png`, `ride_map_stevens_find.png`, `ride_map_stevens_whole.png`, `ride_compass_stevens.png` and `ride_compass_stevens_hogsback.png` for the same views. The look's numbers sit at the top of `map_relief.gd` (`Z_FACTOR`, `SHADE_FLOOR`, the colours), `map_overlay.gd` (`RATING_COLORS`, the line widths) and `compass_tape.gd` (`W`, `SPAN_DEG`). Tick the fourth box and close the task if it reads; otherwise say what doesn't.
