# Good tests

Tests that caught a real mistake between 2026-11-24 and 2026-12-24, in a pull request, a nightly gate or an agent's
own run (task G20). Keep each one, and its limits, when you trim or speed up the suite. When a test catches something
new, add its line here.

The list comes from pull requests 1 to 27, the nightly gates and the logs and transcripts left on both machines. Some
logs were already gone, so a test that isn't here hasn't been shown to be useless.

| Test | Check | What it caught |
|---|---|---|
| `test_runs.gd` (the ride steps) | every run | Capitol Hill's fall line on the board hit at 8.3 m/s (I22); Greg's Gulch rode into a trunk (I18); a fall at Kinnear Park's start (R7); falls on the Salish Steps |
| `test_net.gd` | the whole step | other riders drawn up to 1 m out after a 100 ms stall, in the nightly gate (G19); a newcomer announced before it had a name |
| `test_contracts.gd` | the whole step | the autopilot's braking left out drag and slope length (I20), it read a turn past a line's end (I21), it never counted a slanted face as stuck (I22), it stalled at a step |
| `test_check_scenes.py`, `check_scenes.py` | the whole step | scenes and data built from older inputs than the checkout's |
| `ride_order.sh` | every order | rides that changed with the run before them: 0 of 12 alike before T4 |
| `test_rider_physics.gd` | `rides lifted up`, the 0.45 m ledge | the rider lifted up steep faces (T8) |
| `test_rider_physics.gd` | `down 24 steps`, `down a 40° model`, the leaving angle | riders thrown off stairs (I19), models and ledges |
| `test_events.gd` | clean best, big final, `places 1-16` | a ledge-corner change that also moved the berms |
| `test_events.gd` | `every rival finishes it with no wall hit` | a rider change that pinned a rival on a berm (T8) |
| `test_rivals.gd` | `_grudge_starts` | rivals who hunted the player off the start (X3) |
| `test_features.gd` | the berms' ends | four berms ended up to 1.22 m off the street (J2) |
| `test_ride_mode.gd` | `the menu after … every field as after a plain run` | a line of the HUD that outlived the return to the menu |
| `test_ride_mode.gd` | the find banner, the bus prompt, the spot line | HUD texts over one another |
| `test_map_labels.gd` | the you-are-here mark, `no wrap parts a count` | a mark over the names, and names wrapped badly |
| `test_free_ride.gd`, `test_heli.gd` | an arrow held through "/" | a find box that ignored typing (U8) |
| `test_web.gd` | the chase camera after 12 swings | a camera that lost sight of the rider's head (W2) |
| `test_secrets.gd` | the height map sent for each region | a cut in the ground that never reached the drawn terrain (E3) |
| `test_snow.gd` | `pr_snow_scale scales the mask` | a multiplier left out of the shader |
| `test_visual_cells.gd` | `starts with no position`, a cell the provider no longer has | two faults in the cell manager (V12) |
| `test_one_look.gd` | no cell built twice, the order things fade in | cells rebuilt on the way, and small props that faded in before large ones (V8) |
| `test_city_light.gd` | a light that leaves puts the sun back | the shared environment left changed after a light went |
| `test_sound.gd` | `the screen, open, fits the window` | four new settings rows that pushed the settings screen to 1,041 px, past its 960 (on `main` since V19) |
| `test_street_sites.py` | the roof the ground buries | sites on walls under the ground (V14) |
| `capture.gd -- --riders` | it runs | a script error when settings were applied before the map was ready |
