# Backlog

Overnight tasks, each sized for one agent session ending in one PR. They come from
`OWNER-TODO-THOUGHTS.md`, the owner's answers, and the README's known limits. Small
fixes are left out. Reviewed against `main` at `7723d7d` (2026-10-22), which added the
owner's ideas that became G1, V1, M1, E1, C1 and D3. G1's [game loop](docs/GAME_LOOP.md) set
the order of Ready and Next and added L1 and J1.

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
5. Write the PR description in the sections of `.github/pull_request_template.md`.
   GitHub's web form fills them in; `gh pr create --body-file` doesn't, so copy them.
6. If `main` moves while your PR is open, merge `main` into your branch and push. Don't
   rebase: a rebase needs a force push, and the agents' bash-guard hook blocks them.
   Then run the checks in step 3 again, and update any numbers in the README and the
   PR description that the merge changed.
7. After you open your PR, and after each later push to it, start its T3 review guide:
   call `write_pull_request_guides` with the PR's URL. T3 writes the guide itself, in
   its own checkout, with the model chosen in T3, so don't hand it to a subagent. A push
   marks the old guide stale. If you're still working when the guide is written, read
   it with `read_pull_request_guide` and tell the owner about any stop that gets the
   change wrong.

Data and generated assets (`data/`, `.tools/`, `game/seattle.tscn`, `game/terrain_data/`,
`game/assets/*.glb`, `game/resorts/`) live only in the main checkout,
`~/.t3/projects/skiattle`. In a new worktree, run `tools/link_main_data.sh` first (about
2 s): it links `.tools` and clones the rest. Lidar from the
USGS Entwine tiles needs `s3-us-west-2.amazonaws.com` allowed in the sandbox.

## Lanes

| Lane | Owns | Order |
|---|---|---|
| Rider | `game/scripts/rider.gd` | T1 → S3 → D1 → S2 → D3 → S5 → D2 |
| Game mode | `game/scripts/ride.gd`, HUD, menu | L1 → B1 → X1 → R2 → S4 → M1 → C1 → R3 |
| City map | Seattle `pipeline/*`, `build_scene.gd` | S1 → J1 → R4 → E1 |
| Baker | `pipeline/r*.py`, `resort_spec.json`, `build_resort_scene.gd` | K1 → K2 → K3 |
| Research | `docs/` only | S6 |
| Design | `docs/GAME_LOOP.md`, the order of this file | (G1 done) |
| Look | `project.godot` rendering, `environment.tres`, `shaders/`, settings | V1 |

You can run one task per lane each night. T1 and S1 are under way. Suggested next night:
**L1, K1, S6, V1**, plus **S3** once T1 merges and **J1** once S1 merges.

## Done since the first draft

- Lincoln Park's pond skim over Colman Pool, the Fauntleroy ferry, and the High Point
  run onto its car deck (`4a3aa7b`, `0c4f3cd`). Skimming also works on Drumheller Fountain.
- Ten city runs, with eleven landmarks along them.
- Mt. Baker, Stevens Pass and Crystal Mountain as their own maps, with 252 runs from OSM,
  checks against what the resorts publish, and buses from Seattle (`5f35168`).
- P0, worktrees that can build and test: `environment.yml` rebuilt the main checkout's
  `.tools/env` (open3d from conda-forge, `5ae1a92`), `56_street_spots.py` wrote
  `street_spots.json`, and `tools/link_main_data.sh` gives a worktree the same
  environment and data (`0037564`).
- G1, the game loop: `docs/GAME_LOOP.md` puts a cross, a slopestyle, a big air and a freeride
  event on the map, measured by `pipeline/game_loop_courses.py`, and sets the order below.

---

## Ready

### T1. Traverse at low speed across steep slopes (Rider) — in review on `t3/47954d47`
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

### S1. Street spots in the game (City map) — `work-s1`
Put `street_spots.json` (942 rails, 807 stair sets, 358 ledges, 576 walls, 11 banks,
22 skateparks) into the scene as collidable features. Rails become thin colliders in a
`rail` group, ledges and walls become boxes in a `ledge` group, and banks become ramps.
Each one carries its spot ID and line as metadata. Watch the 3× relief: the new runs
route round the Blaine Street and West Mercer stairs because the ground there became a
cliff. Measure each spot's drop and pitch on the engine ground, not the true one, and
flag the spots the exaggeration made unrideable rather than placing them as found.
- **Touches:** `build_scene.gd`, new `scripts/spots.gd`, `56_street_spots.py` if fields
  are missing.
- **Done when:** a headless probe finds the Blaine Street Stairs rails at their exported
  line (±0.2 m) and in their collision group. Every placed spot's collider lies within
  0.3 m of its line, and the unrideable ones are counted in the README. The city's runs
  still ride 10/10, or any spot that blocks a run is reported and moved off it.

### L1. Events, heats and medals (Game mode)
*From G1 ([docs/GAME_LOOP.md](docs/GAME_LOOP.md)).* Turn runs into events. An event is a
course on the map plus a format:
- **Timed run:** today's runs.
- **Cross:** one timed qualification run seeds a knockout. Heats are 4 riders, the top 2
  go through, and it ends in a big and a small final (FIS ICR 5501.1.1, 5502.1, 5702.1).
- **Judged run:** best of 2 (ICR 3502.1).
- **Big air:** best 2 of 3 jumps, and the two counting jumps must be different tricks
  (ICR 3502.3.1).
- **Freeride:** one run down a face from a start gate to a finish, with no line to follow
  and no reset for leaving one.

Cross medals go by place in the big final. Judged medals go by score thresholds, as in SSX
Tricky's Showoff (Garibaldi's gold, silver and bronze: 55,000, 40,000 and 25,000 points).
A career file keeps medals and best results, like best times, and the run menu lists events
by venue.

Place the doc's four events as data, from the stretches in
`data/out/game_loop_courses.json`:
- the Admiral Way cross (the run's first 1296 m);
- the Kinnear Park slopestyle (its first 696 m);
- the Lumen Field big air (J1 builds it);
- the Cowboy Cliffs freeride face at Stevens.

Until X1, a heat's other riders are the autopilot at three speed caps. Until S4, judged
events take their scores from a hook.
- **Touches:** `ride.gd` (events, the menu, the HUD's heat positions), new
  `scripts/events.gd`, new `game/events.json`.
- **Done when:** a headless test runs the Admiral Way cross end to end under the autopilot:
  - a qualification time, and a bracket seeded from it;
  - heats where the top 2 go through, then a big and a small final;
  - a medal saved to the career file and read back after a restart.

  Scripted score lists come out ranked by slopestyle's best-of-2 and big air's best 2 of 3
  different tricks. The Cowboy Cliffs event starts at its gate and finishes at its arch
  with no line reset. Every existing ride test holds its count.

### S3. Air tricks, landings and crashes (Rider, after T1)
*Owner ideas: "Tony Hawk / skate style", "SSX Tricky".* Spins, flips and grabs on input
while airborne. A landing within about 30° of the travel direction and the slope normal
is clean. Outside that you crash, which adds the fall state the rider lacks today ("Nothing
makes it fall"), with a recovery. A wall hit over a speed threshold crashes too. Every
judged event and freeride needs this, so it comes before D1, and D1 gives the board its own
tricks.

Measure each landing's equivalent fall height (EFH): v⊥²/2g, where v⊥ is the speed into
the landing surface (McNeil, Hubbard and Swedberg 2012). Up to 1.5 m is clean, and over 3 m
is a crash (`docs/GAME_LOOP.md`). The charged jump adds up to 7 m/s off the snow. Off J1's
big air kicker, that lands every speed at 5.4–7.6 m EFH, so cap the pop off a lip near the
1.2 m/s McNeil et al. measured.
- **Done when:** headless tests land a 360 clean, land a 270 (sideways) as a crash, and
  crash a 20 m/s wall hit but not a 3 m/s one. A drop onto flat snow from 1.5 m reads an
  EFH of 1.5 m (±0.1) and lands clean, and a drop from 4 m crashes. Every ride test holds
  its count.

### B1. Biathlon: ski and shoot (Game mode, after L1)
*Owner: "sniper rifles", as biathlon.* Add biathlon as an L1 event with its own format. Ski a loop, stop at a range,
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

### X1. Ghosts and rivals (Game mode, after B1; needs L1)
Record every run and race your best as a ghost. Then add rivals: autopilot riders on
racing lines faster than the autopilot's current limits (6 m/s² and 26 m/s), with an
SSX race finish order. Rivals take the plain autopilot's place in L1's cross heats of 4
(FIS ICR 5102.1.2.1). As in SSX Tricky, a rival you knock down rides harder against you in
later events.
- **Done when:** a recorded run replays deterministically within 0.1 m at
  `--fixed-fps 60`, and three rivals finish each city run without a wall hit. A 16-rider
  cross on Admiral Way runs from qualification to its final with rivals and no wall hit.

### R2. Free-ride and cross-country (Game mode, after X1)
*Owner idea: "cross country skiing / pushing off course".* A mode with no course: start
anywhere on the city or a ski area map, with no reset for leaving a line (falling off
the map still resets you to the nearest street or piste). Tune skating and poling on
the flat to real cross-country speeds; cite the figure. B1's heart rate should rise
with the effort. Add a map overlay with your position, run starts and bus stops. R3
reuses it. Free-ride is the loop's hub (`docs/GAME_LOOP.md`). The overlay also marks L1's
event gates, and riding into one starts its event.
- **Touches:** `ride.gd` (mode, overlay). Hand the skate tuning to the Rider lane as a
  profile value if D1 has landed.
- **Done when:** a headless test pushes on a flat street for 60 s and reaches the cited
  speed ±10 %. A 5-minute free-ride session with the autopilot steering randomly never
  resets except off the map.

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
- **Touches:** `docs/` only. Needs `street_spots.json`, or run `56_street_spots.py`
  into `$TMPDIR`.
- **Done when:** the recall table is filled in, and each miss names the detection rule
  in `56_street_spots.py` that would find it. Fixing those rules is a follow-up task.

### V1. Graphics settings and a look pass (Look)
*Owner idea: "better graphics / resolution".* The game renders Forward+ in a fixed
1920×1080 window with 4× MSAA, a procedural sky, distance fog and one sun whose shadows
reach 3 km, and it has no settings. Add a settings screen off the run picker: window
mode and resolution, render scale with Godot's upscalers, anti-aliasing (MSAA, TAA,
FXAA), shadow quality and distance, and Low/Medium/High/Ultra presets, saved in user
data like best times. Then a look pass, keeping each change only where it holds frame
time: ambient occlusion under eaves, trees and decks; shadow cascades that stay sharp
near the skier (3 km spreads them thin); a physical sky with the sun where it stands
over Seattle at a stated winter date and hour. Apply the sun and shadow settings at
runtime so the scene builders stay as they are. Measure the map side of "resolution"
too: the ground at its 1 m master spacing instead of the engine's 2 m (memory, load
time, frame time), and hand the switch to the City map lane if it fits. The skier is
built from capsules; a posed figure is a follow-up that S3 and C1 need.
- **Touches:** new `scripts/settings.gd` and its screen, `project.godot` (rendering),
  `assets/environment.tres`, `shaders/`, new `tools/bench.gd`, one entry in the run
  picker (coordinate with the Game mode lane).
- **Done when:** a headless test applies each preset, reloads it from disk and reads the
  viewport, environment and light values back. `bench.gd` flies a fixed camera path
  (downtown, the Kerry Park view, a ski area base) and writes frame-time p50 and p95 per
  preset; headless it checks only that the path runs. The owner runs it on a display and
  renders `capture.gd` views before and after. High holds 60 fps (p95 under 16.7 ms) at
  1080p on the owner's Mac, or the PR names the setting that misses.

## Next (after a dependency)

### J1. Built features: kickers, berms and the Lumen Field big air (City map, after S1)
*From G1.* Build the features the terrain doesn't give, as data: a `features.json` gives
each feature's type, frame and profile, and `build_scene.gd` builds them as collision.
- **The Lumen Field big air.** Build it to `docs/GAME_LOOP.md`'s design, on the field's
  north–south axis:
  - **In-run:** a 30° in-run with 22 m of vertical, starting 39 m over the field.
  - **Kicker:** an 8 m flat, then a 3 m kicker at 25°.
  - **Deck:** the lip stands 20 m over the field, with the knuckle 20 m out and 3 m down.
  - **Landing:** a constant-EFH landing (1.5 m) from 17.5° to 38°, then straight at 38° to
    the field.
  - **Finish:** a 30 m flat finish.
  - **Overall:** 131 m long and at least 20 m wide.

  Shape the landing with the game's air drag. `pipeline/game_loop_courses.py` has the
  method and the drag-free version.
- **Kinnear Park slopestyle.** FIS Level A asks for three jump sections and six judged
  hits. S1 gives the course one rail and one stair set, so build three kickers sized the
  same way for the speeds the course gives there, and one more jib.
- **Admiral Way cross.** Build berms, rollers and two jumps (ICR 5102.1.2.1). Measure the
  street's width against the 20 m track.
- **Touches:** `build_scene.gd`, new `pipeline/features.py` and `game/features.json`.
  `build_resort_scene.gd` comes later, for ski-area features.
- **Done when:**
  - A headless test sends the rider off the big air lip at 15, 16.5 and 18 m/s. It reads
    each touchdown's EFH from the contact normal and the velocity: all ≤ 1.8 m. It
    reports the EFH of a 13 m/s knuckle landing.
  - Every feature's built profile matches `features.json` within 0.1 m.
  - The autopilot rides the cross and slopestyle courses with no wall hit, and the city
    still rides 10/10.

### D1. Rider profiles: ski and snowboard (Rider, after S3)
*Owner idea: "snowboard / split ski".* Move the rider's constants (drag areas, μ, edge
grip, brake, stance, planing area) into a profile resource, with a ski profile and a
snowboard profile. The board rides sideways: heelside and toeside edges with different
grip, a single plank's drag and wetted area, and a sideways-stance model. Add a rider
picker to the run menu. Every later rider task builds on these profiles. Give S3's tricks
the board's set: frontside and backside spins, and switch.
- **Touches:** `rider.gd`, new `rider_profile.gd` + two `.tres`, a board model, the
  picker in `ride.gd`. Coordinate with the Game mode lane on the menu.
- **Done when:** `test_rider_physics` passes for both profiles, including the check
  against free speed and the T1 check. With each profile the city rides 10/10 and the
  ski areas hold T1's count.

### S4. Score, combos, boost and judging — needs S3, L1 (S2 for grinds)
SSX-style. Each trick is named and scored, a chain lands as a combo multiplier, and the
boost meter fills from tricks and spends as extra tuck thrust in races. Add a **Trick**
variant of each run, scored instead of timed, with its best score kept next to the best
time. This is SSX Tricky's Showoff, with gold, silver and bronze at score thresholds.

Then judge L1's events the way `docs/GAME_LOOP.md` sets out.
- **Slopestyle and big air.** Six simulated judges each give a 0–100 overall impression
  (FIS ICR 3403). Drop the high and low scores (3403.2). Judges weigh difficulty,
  execution (S3's landing angle and EFH), amplitude (height, and landing in the sweet
  spot), variety and progression equally. Big air counts the best 2 of 3 jumps, and those
  two must be different tricks (ICR 3502.3.1).
- **Freeride.** Score it the Freeride World Tour's way.
  - Start each judge at 50.
  - Judge line, control, technique (carve against skid), fluidity, and air & style.
  - Apply the FWT's deductions: −1 a second stopped or side-slipping, −1 to −3 for a hand
    drag, −15 to −20 for a crash.
- **Done when:** a scripted trick sequence produces a fixed score, boost is spent and
  refilled as specified, and best scores persist like best times (`test_ride_mode`). A
  scripted big air final scores the same every time from a seed, with the high and low
  judges dropped, and a repeated trick counts once. A scripted freeride run that stops for
  3 s loses 3 points.

### S2. Grinds — needs S1, D1
Land on or ride into a `rail` or `ledge` aligned within 30° and you lock onto its line.
You slide with rail friction (cite a figure for a ski or board base on steel), lean to
stay balanced, and leave at the end with your speed. Losing balance means you fall off,
not crash.
- **Done when:** a headless test drops the rider onto a test rail at 8 m/s and it slides
  the length the friction predicts (±5 %). It grinds a real OSM rail from
  `street_spots.json` end to end, and at 45° off it misses the lock.

### D3. Snowskate with skate tricks — needs D1, S3
*Owner idea: "snow skate with skate tricks".* A snowskate is a skateboard-sized deck on a
ski base, ridden without bindings; a bi-deck stands the deck on a short ski. Add it as a
third D1 profile, sized from the makers' published specs: one short plank, little edge
grip, pushed like a skateboard. Then skate tricks on top of S3's air: ollie, kickflip,
heelflip, pop shove-it, 360 flip and manuals, and grinds through S2 if it has landed.
With no bindings the deck turns under the rider: a landing is clean when the deck has
come round base down within about 20° and under the feet, and otherwise the rider lands
off it and S3's crash follows.
- **Touches:** a snowskate profile `.tres` and deck model; `rider.gd` (the deck's
  rotation apart from the rider's, the catch); S3's trick list, and S4's names if it has
  landed.
- **Done when:** `test_rider_physics` passes for the snowskate. Headless tests land a
  kickflip clean (one turn about the deck's long axis, caught base down), count a
  kickflip that hasn't come round as a bail, and turn the deck 180° under a pop shove-it
  while the rider's heading holds. The autopilot rides the city's runs on it; report the
  count and the pitches it slides out on.

### S5. Wallrides and banks up buildings — needs S3
At speed, ride a facade or wall up to its height for a short time, then drop off or
transfer. Use `wall` spots and building collision with near-vertical normals.
- **Done when:** a headless test rides a test wall at 12 m/s for a predicted distance,
  then lands back on the ground clean.

### M1. Multiplayer: race a cross heat together — needs X1
*Owner idea: "multiplayer".* First slice: a heat of two to six riders on L1's Admiral Way
cross course (FIS snowboard cross runs heats of 4 or 6), on a LAN or by IP address,
with Godot's high-level multiplayer over ENet. The host owns the course, the countdown,
the checkpoints and the finish order. Each player simulates their own rider and sends
its state at 20 Hz, and the others draw it about 100 ms behind, interpolated like X1's
ghosts. Riders pass through each other, as ghosts do. A lobby screen hosts or joins by
address, with a name and a rider profile (D1). Internet play through NAT (a relay or
Steam), rider collisions and the other modes follow as tasks of their own.
- **Touches:** new `scripts/net.gd` and the lobby; `ride.gd` (shared start, results);
  X1's snapshot format.
- **Done when:** a headless test runs a host and two clients under the autopilot on the
  Admiral Way cross, as three processes on 127.0.0.1, or as three `MultiplayerAPI` branches in
  one process if the sandbox blocks local UDP. Each client draws every remote rider
  within 0.5 m of where that rider was 100 ms earlier. All three agree on the finish
  order and times to the frame. A client that quits mid-run leaves the others racing.
  Report the bandwidth per rider.

### C1. Off the skis: walk and climb buildings — needs R2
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
- **Touches:** new `scripts/walker.gd`; `ride.gd` (switching between rider and walker,
  the camera); facade style read from the building meshes; a hand-off in `rider.gd`
  (coordinate with the Rider lane).
- **Done when:** a headless test steps out at the foot of the Blaine Street Stairs and
  walks up them in the time the cited stair rate gives (±10 %). It climbs a
  punched-window facade to the roof, is refused by a curtain wall, then clicks in on the
  roof and rides off from a standstill with no speed jump at the switch. A 5-minute
  random walk never leaves the walker inside a mesh or under the ground.

### R3. Phone a heli — needs R2
*Owner idea: "phone a heli to elevate and fast travel".* From the map overlay, pick a
point and a helicopter takes you there: a short flight, then a drop onto the highest
safe collidable surface nearby (a hilltop, a roof, a run start or a ski area summit).
Shot as a scripted camera move, not a flight sim. It is the reward for meeting the city's
goal in `docs/GAME_LOOP.md`.
- **Done when:** a headless test heli-drops to each city run start, each ski area's top
  lift, and 50 random points. Every drop lands on a collidable surface, with nothing
  inside a mesh or under the terrain, and no drop higher than a cited safe cap.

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

### R4. Tree runs in the city
*Owner idea: "trees".* Add one or two runs through dense lidar forest: Discovery Park,
Seward Park, Schmitz Preserve or the Interlaken ravine. Fix the known limit that a skier
passes through a small conifer's low boughs: add bough colliders for conifers under
about 6 m, streamed like the trunks, in the city and at the ski areas.
- **Done when:** the autopilot finishes the new runs, `test_tree_collision` covers bough
  hits, and the frame-time cost of the streamed colliders is reported.

### E1. Secret buildings, the Central Library first — after S1, J1, R4 (City map lane)
*Owner idea: "ability to enter some secret buildings".* Every building is solid, and the
lidar sees only roofs. Make a few enterable, with their doorways unmarked until a skier
finds them. Start with the Central Library: in from Fourth Avenue and down the Books
Spiral, the sloping ramp that carries the nonfiction shelves up four floors. Build the
interior from published plans, sections and photographs with each dimension cited, and
say how the skier reaches the top of the Spiral. The tower stretch
(`config.structure_scale`) makes the library taller in the engine than in life: keep the
floors at true height and say where the extra goes, or stretch them and report the
Spiral's pitch. A found building is saved like best times and becomes a run start. Each
further building is a night of its own: Suzzallo's reading room, the Seattle Underground
under Pioneer Square, and the Space Needle's elevator to the top house.
- **Touches:** `pipeline/downtown.py` (the doorway and interior), `build_scene.gd`, new
  `scripts/secrets.gd`, one entry in the run picker (coordinate with the Game mode lane).
- **Done when:** the floor heights and the Spiral's length and pitch match their cited
  figures within 5 %, or the stretch's effect is reported. A headless test rides the
  autopilot in the door, down the Spiral and out with no wall hit. A find is saved and
  survives a restart. The library's outside still passes the `64_verify_models` ray
  checks, and the city rides 10/10.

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
- **V1's frame times and before/after views.** `bench.gd` and `capture.gd` need a display.
