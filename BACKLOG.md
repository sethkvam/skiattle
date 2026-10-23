# Backlog

Overnight tasks, each sized for one agent session ending in one PR. They come from
`OWNER-TODO-THOUGHTS.md`, the owner's answers, and the README's known limits. Small
fixes are left out. Reviewed against `main` at `f76fb99` (2026-10-22).

## How to pick a task

1. Take the first task in **Ready** whose dependencies have merged and whose
   **Touches** doesn't overlap a task with an open PR. Tasks in the same lane share a
   file and never run on the same night.
2. Put your branch name next to the task in this file in your PR. If the task is too big,
   ship the first slice that passes its checks and add the rest here as a new task.
3. A task is done when its **Done when** checks pass headless, the existing checks still
   pass (`test_rider_physics`, `test_runs` on the city and all three ski areas,
   `test_ride_mode`, `test_bus`, `test_tree_collision`), and the README describes what
   was added in the same style (sources, numbers, known limits).
4. Screenshots need a display and can't be taken headless. Leave `capture.gd` or
   `capture_resorts.gd` views in the PR for the owner to render; use `90_preview.py` or
   `r65_preview.py` if a CPU render is enough.

Data and generated assets (`data/`, `.tools/`, `game/seattle.tscn`, `game/terrain_data/`,
`game/assets/*.glb`, `game/resorts/`) live only in the main checkout,
`~/.t3/projects/skiattle`. A worktree has none of them until P0 lands. Lidar from the
USGS Entwine tiles needs `s3-us-west-2.amazonaws.com` allowed in the sandbox.

## Lanes

| Lane | Owns | Order |
|---|---|---|
| Rider | `game/scripts/rider.gd` | T1 → D1 → S2 → S3 → S5 → D2 |
| Game mode | `game/scripts/ride.gd`, HUD, menu | B1 → R2 → R3 → S4 → X1 |
| City map | Seattle `pipeline/*`, `build_scene.gd` | P0 → S1 → R4 |
| Baker | `pipeline/r*.py`, `resort_spec.json`, `build_resort_scene.gd` | K1 → K2 → K3 |
| Research | `docs/` only | S6 |

You can run one task per lane each night. Suggested next night: **P0** first, then
**T1, B1, S1, K1, S6** in parallel.

## Done since the first draft

- Lincoln Park's pond skim over Colman Pool, the Fauntleroy ferry, and the High Point
  run onto its car deck (`4a3aa7b`, `0c4f3cd`). Skimming also works on Drumheller Fountain.
- Ten city runs, with eleven landmarks along them.
- Mt. Baker, Stevens Pass and Crystal Mountain as their own maps, with 252 runs from OSM,
  checks against what the resorts publish, and buses from Seattle (`5f35168`).

---

## Ready

### P0. Worktrees that can build and test — script landed, environment pending
`tools/link_main_data.sh` symlinks `.tools` and clones `data/`, Godot's import cache and
the generated game files into a worktree; there, `test_runs.gd` rode the city's 10/10.
The pipeline can't run anywhere yet. PR #1 committed `.tools` as a symlink to the main
checkout's own `.tools`, and the main checkout's pull replaced its ignored conda
environment with that self-link. `environment.yml` rebuilds it.
- **Left (owner, in the main checkout, after this merges and is pulled):**
  `micromamba create -y -p .tools/env -f environment.yml`, then
  `(cd pipeline && ../.tools/env/bin/python 56_street_spots.py)`. `street_spots.json`
  still doesn't exist.
- **Done when:** `.tools/env/bin/python -c "import pdal, rasterio, open3d"` works in the
  main checkout and in a linked worktree, and `street_spots.json` loads.

### T1. Traverse at low speed across steep slopes (Rider)
The ride test fails 12 of 252 ski-area runs: Crystal's I-5, I-405 and Kelley's Gap Road,
Stevens' Skid Road, and cliff lines like Cowboy Cliffs and Tye Cliffs/Chutes. Since
`2724dbb` stopped carves adding speed, the rider slows to a stop on a slow traverse or
a slight climb and slides off down the fall line. The README rules out the autopilot's
braking plan, so the fix belongs in the rider. A real skier holds an edge across a
slope at a standstill and skates or side-steps up small rises. Model that without
bringing back free speed.
- **Touches:** `rider.gd`, `test_rider_physics.gd`.
- **Done when:** the check against free speed added in `2724dbb` still fails the old
  rule. A new check holds a stopped rider on a 30° side slope with its edges set, with no
  slide. The ski areas ride at least 250/252, and any still failing are listed with the
  reason. The city stays at 10/10.

### B1. Biathlon: ski and shoot (Game mode)
*Owner: "sniper rifles", as biathlon.* Add a biathlon mode. Ski a loop, stop at a range,
and shoot five targets at 50 m, prone and standing. Each miss sends you round a penalty
loop. Use the IBU rules for distances, target sizes (prone 45 mm, standing 115 mm) and
the 150 m penalty loop, and cite them. Aim sways with the rider's heart rate, which rises
with recent effort (skating, climbing, speed) and falls while you hold still; breathing
steadies it for a moment. The rifle rides on the skier's back and comes off at the mat.
Choose the first range site and justify it: flat, open, a clear 50 m sight line, on or
next to an existing run. A park in the city or a flat at a ski area base both work.
- **Touches:** `ride.gd` (mode, HUD), new `biathlon.gd`, new range and rifle models, a
  heart-rate value read from the rider (read only; leave rider physics to the Rider lane).
- **Done when:** a headless test fires scripted shots and scores hits and misses against
  the target geometry. Sway amplitude rises after a hard climb and settles at rest, at a
  rate set by a cited heart-rate recovery figure. Each miss adds one penalty loop that
  the course enforces. A biathlon run finishes under the autopilot with scripted shooting.

### S1. Street spots in the game (City map)
Put `street_spots.json` (942 rails, 807 stair sets, 358 ledges, 576 walls, 11 banks,
22 skateparks) into the scene as collidable features. Rails become thin colliders in a
`rail` group, ledges and walls become boxes in a `ledge` group, and banks become ramps.
Each one carries its spot ID and line as metadata. Watch the 3× relief: the new runs
route round the Blaine Street and West Mercer stairs because the ground there became a
cliff. Measure each spot's drop and pitch on the engine ground, not the true one, and
flag the spots the exaggeration made unrideable rather than placing them as found.
- **Touches:** `build_scene.gd`, new `scripts/spots.gd`, `56_street_spots.py` if fields
  are missing.
- **Needs:** P0.
- **Done when:** a headless probe finds the Blaine Street Stairs rails at their exported
  line (±0.2 m) and in their collision group. Every placed spot's collider lies within
  0.3 m of its line, and the unrideable ones are counted in the README. The city's runs
  still ride 10/10, or any spot that blocks a run is reported and moved off it.

### K1. Baker from its own point cloud (Baker)
*Owner: Baker first.* Baker's ground is USGS's gridded 1 m DEM, and its trees come from
the Meta/WRI canopy map, because the point-cloud download failed (USGS rockyweb HTTP
429, WA DNR HTTP 403). Find a source for the Western North 2016 QL1 points that works:
the USGS Entwine bucket, OpenTopography, or rockyweb with backoff. Then rebuild Baker
the way Stevens was built: class-2 ground and first returns, and trees from the lidar
canopy instead of imagery. If no source works, document each attempt and its response,
and stop there.
- **Touches:** `r20_lidar.py`, `r30_trees.py` (Baker path), `resort_spec.json` sources.
- **Done when:** Baker's streamed ground matches USGS's 1 m DEM to a median ≤ 0.1 m. Its
  trees come from the CHM, with a count and height check against the canopy map they
  replace. `r60_verify` still passes Baker's elevation and vertical checks, and its
  ride test stays at least 37/38.

### S6. Reference list of urban ski spots (Research)
*Owner idea: "feed newschoolers city vids for inspo (rails, banks up buildings)".*
Agents can't watch video, so work from written sources: urban segments in Newschoolers
and ski films (titles, descriptions, forum threads, stills), skate spot databases, and
photos. Write `docs/STREET_SPOT_REFERENCE.md` with:
- the feature types (down rail, kinked rail, flat bar, gap, drop, wallride, bank to
  wall, roof drop, stair set), their typical dimensions and the speeds they're hit at;
- at least 20 known Seattle spots with coordinates, each checked against
  `street_spots.json`: found, found with the wrong dimensions, or missed.
- **Touches:** `docs/` only. Needs `street_spots.json` (P0), or run `56_street_spots.py`
  into `$TMPDIR`.
- **Done when:** the recall table is filled in, and each miss names the detection rule
  in `56_street_spots.py` that would find it. Fixing those rules is a follow-up task.

### D1. Rider profiles: ski and snowboard (Rider, after T1)
*Owner idea: "snowboard / split ski".* Move the rider's constants (drag areas, μ, edge
grip, brake, stance, planing area) into a profile resource, with a ski profile and a
snowboard profile. The board rides sideways: heelside and toeside edges with different
grip, a single plank's drag and wetted area, and a sideways-stance model. Add a rider
picker to the run menu. Every later rider task builds on these profiles.
- **Touches:** `rider.gd`, new `rider_profile.gd` + two `.tres`, a board model, the
  picker in `ride.gd`. Coordinate with the Game mode lane on the menu.
- **Done when:** `test_rider_physics` passes for both profiles, including the check
  against free speed and the T1 check. With each profile the city rides 10/10 and the
  ski areas hold T1's count.

### R2. Free-ride and cross-country (Game mode, after B1)
*Owner idea: "cross country skiing / pushing off course".* A mode with no course: start
anywhere on the city or a ski area map, with no reset for leaving a line (falling off
the map still resets you to the nearest street or piste). Tune skating and poling on
the flat to real cross-country speeds; cite the figure. B1's heart rate should rise
with the effort. Add a map overlay with your position, run starts and bus stops. R3
reuses it.
- **Touches:** `ride.gd` (mode, overlay). Hand the skate tuning to the Rider lane as a
  profile value if D1 has landed.
- **Done when:** a headless test pushes on a flat street for 60 s and reaches the cited
  speed ±10 %. A 5-minute free-ride session with the autopilot steering randomly never
  resets except off the map.

## Next (after a dependency)

### K2. Baker's trail map, lifts and lodges — needs K1
Twelve of Baker's 37 trail-map runs aren't found by name in OSM. Several are naming
splits (Upper and Lower Easy Money vs OSM's Easy Money, Honkers, Mitzi's Mother);
match those with an alias table. The rest (Bobcat, Roly Poly, 8 to 5, the cat tracks)
need lines: trace them from the trail map against the lidar's groomed surface, and mark
them as traced. Give Baker's lifts chairs on the haul rope at the published spacing.
Model the Heather Meadows and White Salmon lodges from the lidar and photos, not as
plain blocks.
- **Done when:** at least 33/37 trail-map runs are found, and each remaining miss is
  explained. Baker rides 38/38 (or more with the traced runs). The lodges pass
  `64_verify_models`-style ray checks against the lidar.

### K3. The Legendary Banked Slalom at Baker — needs K2, D1
Mt. Baker has held the Legendary Banked Slalom since 1985, a snowboard race down a
natural halfpipe gully. Build its course from published sources: location, length,
vertical and number of turns, with each figure cited. Cut the banked turns into the
gully. Score it the event's way, with the best of the timed runs. Snowboard by default
(D1); skis allowed.
- **Done when:** the course's length and vertical on the map match the cited figures
  within 5 %. The autopilot finishes it on the board and the skis, and best times keep
  per profile.

### S2. Grinds — needs S1, D1
Land on or ride into a `rail` or `ledge` aligned within 30° and you lock onto its line.
You slide with rail friction (cite a figure for a ski or board base on steel), lean to
stay balanced, and leave at the end with your speed. Losing balance means you fall off,
not crash.
- **Done when:** a headless test drops the rider onto a test rail at 8 m/s and it slides
  the length the friction predicts (±5 %). It grinds a real OSM rail from
  `street_spots.json` end to end, and at 45° off it misses the lock.

### S3. Air tricks, landings and crashes — needs D1
*Owner ideas: "Tony Hawk / skate style", "SSX Tricky".* Spins, flips and grabs on input
while airborne. A landing within about 30° of the travel direction and the slope normal
is clean. Outside that you crash, which adds the fall state the rider lacks today ("Nothing
makes it fall"), with a recovery. A wall hit over a speed threshold crashes too.
- **Done when:** headless tests land a 360 clean, land a 270 (sideways) as a crash, and
  crash a 20 m/s wall hit but not a 3 m/s one. Every ride test holds its count.

### S4. Score, combos and boost — needs S3 (S2 for grinds)
SSX-style. Each trick is named and scored, a chain lands as a combo multiplier, and the
boost meter fills from tricks and spends as extra tuck thrust. Add a **Trick** variant
of each run, scored instead of timed, with its best score kept next to the best time.
- **Done when:** a scripted trick sequence produces a fixed score, boost is spent and
  refilled as specified, and best scores persist like best times (`test_ride_mode`).

### S5. Wallrides and banks up buildings — needs S3
At speed, ride a facade or wall up to its height for a short time, then drop off or
transfer. Use `wall` spots and building collision with near-vertical normals.
- **Done when:** a headless test rides a test wall at 12 m/s for a predicted distance,
  then lands back on the ground clean.

### R3. Phone a heli — needs R2
*Owner idea: "phone a heli to elevate and fast travel".* From the map overlay, pick a
point and a helicopter takes you there: a short flight, then a drop onto the highest
safe collidable surface nearby (a hilltop, a roof, a run start or a ski area summit).
Shot as a scripted camera move, not a flight sim.
- **Done when:** a headless test heli-drops to each city run start, each ski area's top
  lift, and 50 random points. Every drop lands on a collidable surface, with nothing
  inside a mesh or under the terrain, and no drop higher than a cited safe cap.

### X1. Ghosts and rivals — needs S4 (shares `ride.gd`)
Record every run and race your best as a ghost. Then add rivals: autopilot riders on
racing lines faster than the autopilot's current limits (6 m/s² and 26 m/s), with an
SSX race finish order.
- **Done when:** a recorded run replays deterministically within 0.1 m at
  `--fixed-fps 60`, and three rivals finish each city run without a wall hit.

### R4. Tree runs in the city — needs P0
*Owner idea: "trees".* Add one or two runs through dense lidar forest: Discovery Park,
Seward Park, Schmitz Preserve or the Interlaken ravine. Fix the known limit that a skier
passes through a small conifer's low boughs: add bough colliders for conifers under
about 6 m, streamed like the trunks, in the city and at the ski areas.
- **Done when:** the autopilot finishes the new runs, `test_tree_collision` covers bough
  hits, and the frame-time cost of the streamed colliders is reported.

### D2. Splitboard and skinning uphill — needs D1, R2
Skin uphill at walking pace (cite a touring figure for a 20° slope), then a transition
that turns a splitboard into a board or puts skis back into ride mode. Useful in
free-ride and at the ski areas, from the bus stop up to runs no lift reaches.
- **Done when:** a headless test skins a 20° plane at the cited pace, and the transition
  switches profile without a speed jump.

## Needs a person

- **Blind recognition re-test.** The water tower needs testers who haven't seen round 2.
- **Ski area captures vs the trail maps.** The README says nobody has compared the
  rendered trail-map views with the resorts' maps and photos yet.
