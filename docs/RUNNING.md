## Running it

Data and tools live outside git (`.tools/`, `data/`). Rebuilding from scratch
takes about 35 minutes, most of it the lidar stream.

A git worktree starts with none of them. From inside it, `tools/link_main_data.sh` symlinks
`.tools` to the main checkout's and clones `data/`, Godot's import cache and the generated game
files from it (about 2 s). APFS clones share their blocks until one side writes, so a worktree can
rebuild its data without touching the main checkout's and without using disk for the files it
leaves alone. Never commit `.tools` or `data`: a checkout that pulls a tracked `.tools` loses the
ignored environment it replaces.

The `Makefile` names the steps below and those under Running the ski areas; `make` alone lists
them. `make build` imports the assets and builds every scene from the data on disk (57 s on
2026-10-25: the import 29 s, Seattle's scene 22 s, the ski areas' 6 s). `make resorts` reruns the
ski areas' pipeline from their downloads and builds their scenes (52.5 min for all three, 48 min of
it `r20_lidar.py`: Baker's stream 24.1 min, Crystal from its flight lines on disk 17.6, Stevens'
stream 6.2; Baker alone took 17.2 min, its stream 15.7). `make city` does the same for the city,
and `make rebuild` runs both. `AREAS=crystal` (or `AREAS="baker stevens"`) limits the ski-area
steps to those areas, and `FROM=51` or `FROM=r48` starts `make city` or `make resorts` at that step
and runs every step after it (`tools/pipeline.sh` holds both lists; `--dry-run` prints them). `make quick` runs
`tools/validate.sh quick`, `make gate` runs `tools/gate.sh`, and `make runs
AREA=crystal RIDER=snowboard` rides one area's runs (`RUNS='"pickhandle ridge"'` rides only those,
with a trace each second). `tools/validate.sh --list` names the gate's steps; `--keep-going` runs on past a
failure and names each step that failed, `--from <step>` and `--only <step>` run part of it, and each
step's line gives the load average, to tell a real failure from a busy machine. A run with
`--from` or `--only` ends `validate: partial`.

`make check` (G21) chooses checks from the changes since the merge base with `origin/main`, including
local edits and untracked files. It falls back to local `main`. Set `BASE=` to name another ref.
`python3 -I tools/change_gate.py` prints the plan. Docs and task files alone need no game run.
Code takes `quick`, or `rides` (which includes quick) for rider, profile, terrain, run and baseline changes.
The selector flags a ride review and adds steps for edited tests, matching script names, direct resource
references and a few known callers. A sound test change takes all three sound steps in one run so the
comparison can read both traces. Check indirect callers yourself. A comment in code counts as a code
change to the selector, so use the comment-only exception in AGENTS.md when appropriate.

The GitHub pull request workflow runs the selector, its tests and the task tracker on Linux without
map data or Godot. It checks for reduced ski-area baselines, unregistered tests, tracked local data and
disagreement between the ride reviewer's settings and the queue. Run the game checks locally.

A PR runs `tools/validate.sh quick` and the steps for what it touched, `make rides` too when it can move a ride, and
the nightly gate runs on `main` when code or built data changes or a week has passed (AGENTS.md, "The gate").

The eight ride steps (`city_runs_ski`, `city_runs_snowboard` and the six `runs_<area>_<rider>`) ride side by side
(task G10). Each is a Godot of its own writing its own `ride_test_out*.json`, so the first one a run reaches starts
every ride step the run takes, `RIDE_JOBS` at once (default 4 on macOS, 8 elsewhere, 1 for serial), and
waits for them all before anything else runs. A ride starts as soon as another ends, the longest first. Each then reports in its place. On the same commit (`a570024`,
2026-11-11), `make rides`' eleven steps took 1,017 s one after another, the eight rides 873 s of it, at loads of
9 to 21; side by side they took 390 s, the rides about 250 s together (the slowest, the city's snowboard, 249 s), at
loads of 13 to 18. Each ride takes longer beside the others (the city's 146 s alone, 245 s together), and the
results are the same: in all eight `ride_test_out*.json` every field of every run matches, bar `wall_s`, the
seconds it took, and `tools/ride_trace.sh diff` reads the city's traces on both planks byte for byte the same,
ridden alone and beside the other seven. The whole gate on the same commit took 1,482 s, against 1,987 s for
the last whole gate before (on the audit's branch, merged as #114, 2026-11-10).

**The full gate side by side (G20).** `tools/gate.sh` runs every step of `validate.sh`, each in a `validate.sh` of its own,
as many at once as memory allows. Seattle is what holds a gate up: a Godot with Seattle loaded peaks at 3.6 to 3.8 GB
and one with a ski area at 0.5 to 0.7 GB (measured on the desktop, 2026-12-24). So the script knows each step's need,
and starts a step when that need is free by two counts: what the machine reads now, and what everyone else leaves the gate (the
least of the last minute), less what the running steps need at their peaks. On Windows it counts on the page file growing
by 4 GB at most, and never past the system drive's last 8 GB. It leaves 1.5 GB for everyone else. `GATE_JOBS` caps the steps at once
(default a third of the cores), the longest start first, and a step that reads another's files rides with it. The steps
that hold a cost to the wall clock or race in real time (`net`, `web`, `survival_budget`) ride at the end, one at a time
with nothing beside them. `--plan` prints the order and the needs, `--skip net` leaves out a step the machine can't hold,
and a step added to `validate.sh` is picked up by itself, as one that loads Seattle.

On the Windows desktop, without `net`, `main` at 54cbd2c took 2,809 to 3,025 s (median 2,904 of nine runs, 2026-12-24 and
25), in hand-made groups of two or three maps. This script took 2,176, 2,267 and 2,419 s, with the machine's other
programs holding 3 to 4 GB more than on the quietest run, and every ride on every map came out the same. The time left is
Seattle's: about 4,000 s of steps that load it, on the two lanes 24 GB holds. Known limits: with room for only one
Seattle it is slower than the old groups (3,530 s in one run of an earlier memory rule), it hasn't been timed on the Mac,
and there each step also takes one of the machine's Godot slots (below).

The gate's ride steps, `ride_trace.sh` and `ride_order.sh` use two workers (`tools/headless.sh`). Godot normally starts
one for every core. Jolt wakes them on every physics tick for one rider, so most of their time went to waiting on
each other. On 2026-12-24 all 560 rides on skis
and the board, city and ski areas, gave the same traces byte for byte on two workers as on Godot's own 12, three at a
time: 2,173 s of CPU on 12, 1,036 of them in the kernel, against 1,184 s on two at much the same load and 905 s on two
with less beside them. `RIDE_THREADS` sets another number, 0 for Godot's own. Only a project setting sizes the pool, so
`game/override.cfg` holds the cap for five seconds. A game started then in the same checkout can pick it up too.
The launcher leaves your own override alone. If a hard kill leaves its file behind, the next ride through the
launcher replaces it or clears it with `RIDE_THREADS=0`. Neither play nor `make runs` sets a cap.

`RIDE_JOBS`, `TRACE_JOBS` and `ORDER_JOBS` each cap one command. After the Mac ran short of memory during the
2026-12-16 ride review (AGENTS.md), `tools/ride_jobs.sh` limits each to four on macOS (G22). Lower settings
still apply, including the nightly gate's `ORDER_JOBS=1`. Each takes a positive decimal integer. Zero can
mean unlimited workers to `xargs`, so the launchers reject it. Across every worktree, the Godots these scripts start
share the machine's slots (`tools/headless.sh`, locks in `.git/godot-slots`): one for each 4.5 GB of memory, 4 on the
18 GB Mac, and the next waits for one. On 2026-12-22 four city rides beside two other workers' jobs had grown eight 1 GB
swapfiles. `GODOT_SLOTS` sets another number, 0 for none; Windows takes none unless it is set, and a sandbox
that hides the memory size gets one. Known limits: the `net` step's three Godots take one slot, a ski area's ride takes
a whole one though it needs less memory, and `tools/godot.sh`, the game and the captures take none.

`tools/board.py build` writes the tasks as a board (`$TMPDIR/skiattle-board/board.html`, one page): a
column for each place in the workflow, taken from the task files at `HEAD`, `tools/tracker.sh ready` and
`taken`, GitHub's PRs, and this machine's branches and worktrees; a roadmap of `queue.md`'s order and of
which open task waits on which; and a list of where those sources disagree (a ticked task still open, a
stale queue line, a worktree whose PR has merged). `tools/board.py verify` checks the board against the
files again, by its own reading: one card per task, the Ready column equal to `tracker.sh ready`, every
open PR placed, five cards field by field, and every task labelled bug or not. The labels are a reading
of each task, kept in `tools/board.py`, so a new task needs one, and `verify` names it until it has.
`tools/ride_trace.sh record <dir>` rides every run on all three profiles (`TRACE_RIDERS="ski"` picks
some) and writes a
full-precision trace (each tick's rider state in a SHA-256, each second's to 17 digits; 22 min at a load of 27)
and each ride's results. `tools/ride_trace.sh diff <a> <b>` compares two sets of traces, for a change that shouldn't
move a ride, and shows each differing run's first differing second, field by field. A trace keeps one row a second, so
two runs can differ in the hash alone. `tools/ride_trace.sh compare <a> <b>` (`tools/ride_compare.py`) lists what
moved run by run: pass or fail, time, falls, speed. It also lists the runs within 10 % of a limit in `<b>`, each margin
that shrank by more than half from `<a>`, and any limit that changed between them (task I11; the margins are under
Verification). `tools/ride_compare.py --margins <file or dir> ...` lists one ride's close runs, such as those in the
results files `make rides` leaves in `game/` and `game/resorts/*/`. `tools/ride_order.sh <dir>` rides three runs first in a new scene and after two others, on skis
and on the board, and fails if a run's tick hash parts in any order (What rode before a ride). `test_runs.gd`'s `--order` rides named runs
in the order named, and `--trace-every 1` writes a trace row each tick, to find the tick two rides part at. `tools/merge_check.sh` tries this branch against
origin's unmerged branches with `git merge-tree`, without touching a checkout; it asks git, not GitHub,
so an abandoned branch still shows.
`make data` in a worktree runs `tools/link_main_data.sh`, which ends with `tools/count_courses.py`:
each ski area's courses against its baseline, with a warning and the rebuild command if the data lags.
`make library` rebuilds the Central Library alone (Secret buildings). Every headless
Godot step goes through `tools/godot.sh`, which ends it after a time limit and fails on a script
error in its output, since a tool script that throws keeps Godot running. The import and the scene
builds get three tries, because a scene build now and then hangs at startup and passes when run
again.

Before its first ride the gate runs `tools/check_scenes.py` (0.05 s), because a test proves nothing
about a change when it rides a scene built from other files. J1 found Seattle's scene older than S1's spots, and K3,
S7 and Z1 lost time to a Baker older than K2. `build_scene.gd` and `build_resort_scene.gd` stamp each
scene's root with `built_from`: the build's date and the SHA-256 of what it read, which is its
manifest, its `features.json`, `street_spots.json` for the city, its builder, `built_from.gd`,
`features.gd`, `course.gd` (which `features.gd` loads), and `spots.gd` for the city. The check hashes
those files again. It compares hashes, not times, because a clone or a `git switch` says nothing about
a file's content by its time. It also counts runs, and its last line is always the one command to run:

| What it finds | The command | Time and disk at a load of 20 to 30, 2026-11-03 |
|---|---|---|
| A scene with no stamp, or none at all | `make build` | 150 s (import 75, Seattle 55, ski areas 18), 0.71 GB; 57 s on 2026-10-25 |
| An input of Seattle's scene moved, or its runs don't match | `make city-scene` | 55 s |
| An input of a ski area's scene moved, or its runs don't match | `make resort-scenes AREAS=baker` | 18 s for all three |
| A manifest with fewer runs than the area's baseline | `make resort-runs AREAS=baker` | 216 s, 0.11 GB, no download |

Seattle's scene has 21 runs against 18 in its manifest, since its three event courses come from
`game/features.json`. Comparing a scene with its manifest alone wouldn't have caught the Baker that K3,
S7 and Z1 met: its scene and manifest agreed at 38 runs, and its baseline was 44. So the check also
compares each baseline with its manifest, and that fix reruns the runs rather than rebuilding the
scene. `make resort-runs` reruns `r48_lodges.py`, `r40_runs.py`, `r41_banked_slalom.py` and
`r50_export.py` on the ground and trees on disk. On Baker it brought a manifest cut to 38 runs back to
45, each with the same points as before. It needs no network while `r48_lodges.py` finds its lodge
points on disk, as Baker's are today. It leaves out `r20_lidar.py`, `r30_trees.py` and
`r45_backdrop.py`, which K2 and K3 didn't change. The check can't tell what the PR changed, so if the
PR that raised the baseline changed one of those, use `make resorts AREAS=baker` instead.

**Rebuild the main checkout's scenes (`make build`) once after G2 merges, and again after any merge
that moves one of those inputs.** `tools/link_main_data.sh` clones what the main checkout holds, so
until then each worktree's first gate fails with the command above. A scene rebuilt from the same
files matches the old one: on 2026-11-03 all four `.tscn` files matched line for line apart from the
stamp, ids aside. Each checkout that rebuilds keeps its 0.71 GB, because a write ends an APFS clone.

`tools/tick.sh built` runs that check and also fails when `game/assets/central_library_interior.glb` is
missing, which the gate's secrets steps need. It prints one line, what is out of date and the one command
that fixes it, in 0.07 s on these four scenes at a load of 11. The overnight dispatcher runs it after each
pull, because a worker launched from a stale main checkout clones the stale files and fails its first gate:
on a failure the tick logs the line and launches nothing, and it never rebuilds (`docs/OVERNIGHT.md`, "A tick"
and "The merge step"). The command puts `make library` first because it rewrites `game/manifest.json`, an input
of Seattle's scene. On an unchanged map it took 70 s at a load of 11, and the manifest and the inside's glb
came out byte for byte the same, so the check passed after it.

Known limits. The check stops at the files it hashes, and the builders read more: `heights.exr` and
`color.png` (8 files, 599 MB, 0.37 s to hash) and each tile's tree buffer (1,062 `.bin` files, 89.9 MB,
0.28 s on a first read and 0.07 s after), measured on 2026-11-03 at a load of 4 to 8. Size isn't why they are
left out. Adding an input fails every checkout's stamp once, at the 150 s and 0.71 GB above, and the
manifest nearly always moves with them, through each tile's tree count and each run's heights. So new trees
with the same count on every tile leave a stale scene that passes, as `build_scene.gd` writes each tile's
`.res` from its `.bin` as it builds, and a new ground shows only through the run heights in the manifest.
Tiles left in `work/` from an old source (Running the ski areas) still pass, since the scene
matches the manifest they made. So does a merge that changes a pipeline step, `51_runs.py` say, with no
pipeline run, which is why a PR that moves a pipeline input names its rebuild in its description, as #73 does
(`docs/OVERNIGHT.md`, "The merge step"). `tools/tick.sh built` finds a missing library's inside, not an old
one. Any edit to a builder or a hashed script fails the check, a comment included, and `features.gd` and
`course.gd` also hold code that only runs in the game.

```sh
# one-time, in the main checkout: the conda-forge environment (PDAL, GDAL, WhiteboxTools, Open3D …)
micromamba create -y -p "$PWD/.tools/env" -f environment.yml
cd pipeline
../.tools/env/bin/python -I 05_sources.py        # OSM, the city limits, CUDEM, NGS marks (~8 min; keeps what it has)
../.tools/env/bin/python 10_lidar_tiles.py 8     # stream lidar -> 1 km DTM/DSM tiles (~25 min, resumable)
../.tools/env/bin/python 20_merge_dem.py         # + CUDEM -> data/out/dem_1m.tif, dsm_1m.tif
../.tools/env/bin/python 30_buildings.py         # OSM footprints + lidar heights + tiers
../.tools/env/bin/python 25_water_levels.py
../.tools/env/bin/python 35_trees.py             # NAIP red/NIR (~6 min) + lidar crowns -> trees.npz
../.tools/env/bin/python 36_tree_kinds.py        # SDOT + Parks tree inventories -> conifer / deciduous
../.tools/env/bin/python 40_courses.py
../.tools/env/bin/python 45_space_needle.py
../.tools/env/bin/python 47_backdrop.py 3 2      # USGS 1" DEM -> mountain backdrop (k, tower scale)
../.tools/env/bin/python 50_export_engine.py 3 2 # terrain, glb tiles, trees, manifest (k, tower scale)
../.tools/env/bin/python 51_runs.py             # fall lines and hand-picked runs -> manifest courses, data/out/run_lines.json
../.tools/env/bin/python 50_export_engine.py 3 2 # again: levels the ground across the runs' lines
# (a change to the buildings' colours, classes or IDs alone: 50_export_engine.py --buildings-only, 1 min, then make import city-scene)
../.tools/env/bin/python 51_runs.py             # again, on the levelled ground (clears the trees on the lines; lays the fall lines)
../.tools/env/bin/python 55_snow_textures.py
../.tools/env/bin/python 56_street_spots.py      # street spots -> data/out/street_spots.json (~10 min at load 30; fetches full-density returns once, about 5 min, s3-us-west-2.amazonaws.com allowed)
../.tools/env/bin/python features.py             # built features and event courses -> game/features.json (~20 s)
../.tools/env/bin/python free_ride_streets.py    # places on the streets for free-ride -> game/streets.json (~3 s)
../.tools/env/bin/python walk_stairs.py          # stairways for walking them -> game/stairs.json (0.2 s)
cd .. && godot --headless --path game --import
godot --headless --path game --script res://tools/build_scene.gd   # -> game/seattle.tscn, places the street spots
(cd pipeline && ../.tools/env/bin/python 57_street_sites.py)   # walls and roofs for street detail -> game/assets/street_sites/ (~2 min)
# verification
(cd pipeline && ../.tools/env/bin/python 65_checkpoints.py)
godot --headless --path game --script res://tools/verify_engine.gd
godot --headless --fixed-fps 60 --path game --script res://tools/test_rider_physics.gd   # once on each rider profile
godot --headless --fixed-fps 60 --path game --script res://tools/test_runs.gd       # the twelve runs, six fall lines and three event courses, ~9 min at a load of 30
godot --headless --fixed-fps 60 --path game --script res://tools/test_runs.gd -- --rider snowboard   # the same on the board
godot --headless --fixed-fps 60 --path game --script res://tools/test_wall_rides.gd  # wall rides on the city's walls and facades, under a minute
godot --headless --fixed-fps 60 --path game --script res://tools/test_web.gd        # webs in the city and the chase camera after them, about a minute; -- --search finds roof swings, ~5 min
godot --headless --fixed-fps 60 --path game --script res://tools/probe_chase_camera.gd -- res://resorts/baker/baker.tscn   # the chase camera down a map's three steepest runs: its moves over 1 m, its swaps, its place in a tuck and in the air, and a hash of the ride, ~10 s (20 s for res://seattle.tscn); `"First Hill to Smith Tower" 45 bomb` after it holds the tuck down James Street
godot --headless --fixed-fps 60 --path game --script res://tools/capture_ride.gd -- race web skins walk   # no pictures: rides those views and prints the eye each view from beside took, ~30 s
godot --headless --fixed-fps 60 --path game --script res://tools/capture_ride.gd -- suzzallo underground   # no pictures: frames the secret buildings' 38 views and prints each one's check, ~30 s
godot --headless --fixed-fps 60 --path game --script res://tools/test_features.gd   # built features on their profiles, the big air's landings, ~10 s
godot --headless --fixed-fps 60 --path game --script res://tools/test_ride_mode.gd  # menu, count, keys, pause, results, controls page, saved files, a Trick run's score, the boost meter, skins, the HUD's layout, the controls page's fold and trick keys (-- --layout, those two alone)
godot --headless --fixed-fps 60 --path game --script res://tools/test_events.gd    # scores and judges, the 16-rider Admiral Way cross, the big air, the slopestyle going back, the Cowboy Cliffs freeride, ~120 s
godot --headless --fixed-fps 60 --path game --script res://tools/test_rivals.gd    # a ghost replayed, ten races against rivals, a knock and its grudge, ~4 min
godot --headless --fixed-fps 60 --path game --script res://tools/test_resort_events.gd  # the crosses, the Exterminator and the Bear Pits freeride, 4-7 min under load
godot --headless --fixed-fps 60 --path game --script res://tools/test_biathlon.gd  # shots, the heart and sway, the Hiawatha biathlon ridden twice, a bout on the keys, ~70 s
godot --headless --fixed-fps 60 --path game --script res://tools/test_free_ride.gd  # the push, the map, resets, gates, skins, 5-minute wanders, the bus, ~2 min
godot --headless --fixed-fps 60 --path game --script res://tools/test_map_labels.gd  # the free-ride map's names on each map at three window sizes, ~20 s
python3 tools/tree_probe.py probe.json crystal   # or city, baker, stevens: the trunk, gap and small conifer to probe
godot --headless --fixed-fps 60 --path game --script res://tools/test_tree_collision.gd -- probe.json   # trunks and boughs, and the frame time with and without them, ~2 s
godot --headless --fixed-fps 60 --path game --script res://tools/test_walker.gd  # on foot: the pace, Blaine, walls, the switch, 5-minute walks, a ski area, ~3 min (names sections after --)
godot --headless --path game --script res://tools/test_settings.gd    # the sun, and the presets on disk and on the maps, ~15 s
godot --headless --fixed-fps 60 --path game --script res://tools/test_dev_chat.gd    # the notes to an agent, ~14 s
godot --headless --audio-driver Dummy --fixed-fps 60 --path game --script res://tools/test_sound.gd  # the sound layer's rules, signals and volumes, ~1 min
godot --headless --path game --script res://tools/bench.gd            # the bench's path runs (frame times need a display), ~25 s
godot --headless --path game --script res://tools/probe_spots.gd   # street spots on their lines, ~11 s
(cd pipeline && for s in 60_verify_alignment 62_verify_towers 64_verify_models 75_photo_match 82_verify_composition 85_capture_points 80_verify_report 70_overview_map; do ../.tools/env/bin/python $s.py; done)
(cd pipeline && ../.tools/env/bin/python 57_verify_street_spots.py)   # street spot samples on full-density returns -> data/out/street_spot_samples/, scored with street_spot_labels.json, ~30 s
(cd pipeline && ../.tools/env/bin/python 90_preview.py)   # CPU previews of the capture views -> data/out/preview/
(cd pipeline && ../.tools/env/bin/python 57_street_sites.py --rejects ../data/out/preview/street_sites_rejects.json && \
  ../.tools/env/bin/python 90_preview.py --sites 60,-780,150,james 1806,-2850,90,houses -460,-1685,130,junction 920,-2345,150,park)   # the street sites from above, taken and turned down
```

Screenshots need a display. They can't be rendered headless:

```sh
/Applications/Godot_mono.app/Contents/MacOS/Godot --path game --script res://tools/capture.gd
```

With `-- --spots` it renders the known street spots placed with a collider instead (`spot_<id>.png`: the
Blaine Street Stairs, Harbor Steps and Pike Street Hillclimb rails and the International Fountain's bowl).
Without it, it writes `game/captures/` with the Kerry Park view, a top-down capture of
Seattle Center, `blind_01…10.png` for the recognition test, and
`capture_report.json`. The report confirms that Terrain3D's height under each eye
matches the pipeline's to 0.5 m. The answers are in `data/out/blind_test_key.json`
and the CPU previews in `data/out/preview/`; keep both from testers. An answer
counts if it names the vantage point or the landmark the key lists (e.g.
"Kerry Park" or "the Needle and downtown from Queen Anne"). To play or fly around, see Playing.

### Notes to an agent from inside the game

While you play, F1 (or the ` key, which needs no fn on a Mac laptop) keeps a picture of the frame, holds the ride still
and opens a window over it. Drag on the picture to mark it, say what is wrong, and press Send to Claude (or Enter) or Send
to Codex: an agent starts on the note in a T3 thread and a worktree of its own, and the ride goes on. Shift+Enter starts a
new line, and Esc or F1 closes the window and keeps what you wrote. The agents' replies come up in the bottom right corner
for 10 s and stay in the window's list, which holds the last 12 notes. `scripts/dev_chat.gd` is the window, an autoload
that frees itself in an exported game, so players never have it.

A note is a folder in `game_chat/` in the repository's `.git` folder, which every worktree shares: `shot.jpg`,
`marked.jpg` when you drew on it, and `note.json` with the text and where the game was (the map, run or event, distance
and clock; the rider's place, velocity and heading; the camera as `tools/capture.gd` takes one; the graphics settings; the
checkout, branch and commit). The game hands the folder to `t3-feedback`, a program that the owner's apps share and that
lives outside this repository. It starts the agent with the model and effort set for that button, and writes what becomes of
the note to `Claude.json` or `Codex.json` in the folder, where the game looks four times a second. If no agent starts, the
window says why and keeps the note to send again. `docs/GAME_NOTES.md` has what the agent does with a note, and how to set a
computer up.

On the Mac at 1920 × 1080 the window opens in 43 ms and a note with a mark takes 28 ms to write (as PNGs it took
1.06 s).

Known limits: the buttons work on a Mac with T3 Code open and `t3-feedback` installed; elsewhere the window keeps the note
and says what is missing. An agent starts from the commit you play from, so it sees changes you haven't committed only by
looking in your checkout. The game shows the first paragraph of the agent's first reply, and the rest is in its thread. The game loads a changed script only when it starts, and the fix is in the agent's
worktree, so playing it means starting the game there. Replies show from the first F1 after the game starts. The picture is
one frame, so a flicker or a stutter needs saying in words. A multiplayer heat can't be held, so there F1 only keeps the
picture, and F1 after the heat opens the window on it.

### Windows

The game builds and runs on Windows 11 with the same commands, from Git Bash, and renders at a real display. These
figures are from 2026-11-03, on a Ryzen 7 5800X3D, an RTX 4070 SUPER (driver 621.01), 24 GB and a 1920 × 1080 monitor,
under Vulkan. Godot is the official `4.7-stable` standard build from `godotengine/godot-builds`, checked against its
`SHA512-SUMS.txt`. The project has no C#, so it doesn't need the Mac's mono build, and Terrain3D ships a Windows DLL.
`tools/sky_radiance.py` (which compares Godot's two skies, neither worn since V19) names `4.7-stable`, and L3 names 4.7.2 (`ed1daf0bf`) as the engine the game runs (Tricks, landings
and crashes); every figure here is from `4.7-stable` (`5b4e0cb0f`). 4.7.2's build, checked the same way, rides the one run
tried on it, the board's High Point, to the same tick (below).

**Keep everything on the checkout's drive.** Set `TMP`, `TEMP` and the caches to the checkout's drive, for your own
processes, and change no machine-wide or user-wide setting. `tools/windows_env.sh` writes `.tools/windows.env`, which
does that for Python, GDAL, PROJ, Matplotlib, pip, micromamba, Godot's `user://` and NVIDIA's shader cache
(`__GL_SHADER_DISK_CACHE_PATH`; the driver ignores `LOCALAPPDATA`). The Python shim, `godot.sh` and `validate.sh`
source it themselves; source it yourself before anything else that runs Godot. Micromamba, before this, wrote to
`%LOCALAPPDATA%\conda`, `~\.mamba` and `~\.conda\environments.txt` even with `-p` and `CONDA_PKGS_DIRS` set.

```sh
# once, from Git Bash. Godot and micromamba are single files; neither is installed.
tools/windows_env.sh /d/tools/Godot_v4.7-stable_win64.exe /d/tools/cache   # cache_dir defaults to .tools/cache
. .tools/windows.env                                                       # in each new shell
micromamba create -y -p "$PWD/.tools/env" -f environment.yml               # also installs make, on Windows only
make city library osm fetch-crystal resorts verify gate                    # as on a Mac; make verify writes captures.json
"$GODOT" --path game                                                       # play
SKIATTLE_WINDOW=fullscreen make captures bench                             # true 1080p (below)
tools/gate.sh --skip net                                                   # the full gate; net needs 10.8 GB (below)
```

| Step, from nothing | Time | The Mac's |
|---|---|---|
| Godot, micromamba, the environment (386 packages, 6.5 GB) | 0.4 min, 7.0 min | |
| `05_sources.py` (OSM extract, CUDEM, NGS marks, photo) | 8 min | not scripted |
| `10_lidar_tiles.py 8` (600 tiles, 1,517 M points, 0 failed) | 40.8 min | ~25 min |
| The rest of `make city` (NAIP 6.9 min, tree inventories 4.8) | 37.7 min | ~10 min |
| `make verify`'s city steps | 6.0 min | |
| `r10_osm.py` (Overpass answered 502 and 504 for most of it) | 35.0 min | |
| Baker's stream, Stevens' stream | 46.6 min, 16.5 min | 24.1 min, 6.2 min |
| Crystal's flight lines | 3 of 134 parts in 85.7 min, stopped | ~2.5 h |
| The rest of `make resorts` | 19.7 min | |
| `make build` | 88 s | 57 s |
| The rebuild #73 lists, on these grids and an empty returns cache (`56_street_spots.py` 26.4 min, 1,243 tiles) | 51.7 min | 23.4 min |

Frame p50 / p95 in ms, 1920 × 1080 borderless, vsync off, `bench.gd`'s 10 s a stop. GPU times are real here, unlike
under Metal, and set the frame: Medium downtown is 2.18 of its 2.57 ms. The two Medium passes drift at most 0.02 ms.

| Preset | Downtown | Kerry Park | Crystal's base | 300 zombies |
|---|---|---|---|---|
| Low | 1.76 / 2.22 | 1.85 / 2.24 | 1.89 / 2.26 | 1.99 / 2.39 |
| Medium | 2.57 / 3.09 | 2.71 / 3.10 | 2.39 / 2.78 | 2.75 / 3.10 |
| High | 2.97 / 3.44 | 3.12 / 3.54 | 2.75 / 3.15 | 3.22 / 3.55 |
| Ultra | 4.28 / 4.74 | 4.27 / 4.59 | 4.32 / 4.89 | 9.72 / 10.41 |

`game/tools/capture_ride.gd` renders what the other capture tools can't, each view with the ride set up and its files in
a scratch folder: a grind on S2's rail, the Legendary Banked Slalom, West Seattle's survival, the pause and controls
page, a clean and an assisted run with the picker after them, a ghost, a race, the map, a heli's flight, web swings, the
library's inside, skins and walking. West Seattle's survival, on the High preset, with up to 111 alive in 200 s: 3.53 ms,
p95 4.92, p99 5.14. A race against three rivals with a ghost: 3.20 ms, p99 5.31.

Its `suzzallo` and `underground` views are framed (task G16), since the display check of 2026-12-06 found four that
didn't show what they named. Each view names a point: a door, the line 12 m on (or the foot of an elevator's shaft
before it: a course measures its length flat, so a shaft has none, and the point past one is a floor up), the street
over the Underground, or the rider's chest. A grid of 32 × 18 rays through its 16:9 frame meets the world's collision
and what is drawn without any: the trees' crowns, each its mesh's outline turned round its axis, and the course's
banners and poles. The frame is clear when a ray to the named point meets nothing more than 0.5 m short of it, and what
is in the way, anything but the named building or the ground nearer than half the way, fills at most 10 % of the
frame's middle half and 10 % of the whole. A view tries other eyes (swung round its point, higher, moved along the line)
and is shot from the first clear one; a view of the ride waits up to 15 m past its mark for one. A view with none isn't
saved, and the run prints its frame's map instead. The views from beside a rider or a walker (task W2, "The views of a
swing") are framed the same way, with whatever stands nearer than the figure counted as in the way. Headless on the Mac, on
`main` at af25a67's data, all 38 are clear:

- Suzzallo's entrance looks along the hall to the elevator. It looked 35° up, at the Reading Room's floor 7.6 m over
  the lobby's, and the ray met the lobby's ceiling.
- The Underground from the air looks down First Avenue at 60° from over its north end, the first eye it tries, with a
  tower's roof on 2 % of the frame at its top. From 70 m over the passage and 57 m off it to the south-east, that roof
  filled 75 % of the middle.
- The ride's view at 240 m waits until 241.6 m. At 240 m the START banner's south post stood down 18 % of the middle:
  it stands 0.47 m from the line where the run leaves by the middle portal, 234.5 m along.
- The sidewalk's view of the north opening swings 20° out into the street. From the sidewalk the frontage filled 21 %
  of the frame.

Its limits:

- **Headless, the gates' poles aren't seen.** The renderer keeps no instances of a MultiMesh built at run time. The
  banners are meshes, and are seen.
- **A bare crown counts as solid** to its outline, except in front of a swing's web, which shows through the limbs.
- **Nothing past half the way is judged,** nor past the figure in a view from beside, so whether a frame looks right is
  still a person's call.
- **The desktop's trees differ from the Mac's** (a newer OSM extract), so its views may take other eyes. The canopy in
  its 2026-12-06 frame of the ramp up isn't in the Mac's: the nearest crown, 5.2 m from the eye, stands over the frame.

The rebuild agrees with the Mac's. `features.py` writes `game/features.json` with 4 of its values 0.001 m off the
tracked file; `make verify` gives the Verification table's figures: 63 NGS marks at RMSE 0.32 m, the Needle's apex 0.72 m
off at 226.24 m, towers at a median of 0.54 m and 15 of 15, OSM's buildings at 0.68 and 1.04 m, lidar against NAIP at
2.15 and 4.57 m, 38 of 38 cameras; and 29 of 32 capture eyes read the same terrain height as `game/captures-high`, the
others being `blind_02` (395.22 m against 392.73), `landmark_pioneer_square_pergola` (11.87 against 11.59) and
`landmark_smith_tower` (12.85 against 12.95). `tools/validate.sh --keep-going` on 2026-11-05, on `main` at e321134 and
this data, 41.4 min with nothing else running:

- Passes as on the Mac: the city's 15 runs on skis, High Point at 619.0 s (the Mac's 619.1); `test_wall_rides.gd`, with 3
  and 5 sites set aside on every profile; 183 of 203 grinds; webs, with all five landmarks reached from the ground at 130 m;
  events, the spot book, the career and its quit, the biathlon, survival (1.32 and 0.87 ms at the 99th percentile), the
  secret buildings, rivals, the riders, the free-ride, the walker, the bus, trees on all four maps, settings, sound, the
  banked slalom and the heli; each ski area at its baseline. West Seattle's 5 minutes under the random pilot, which rode
  0.2 km here before T4 against its 0.3 km, ride 0.9 km on skis with 12 falls.
- **The board sinks on High Point,** at 3,368 m and 396.6 s, where the Mac's sank in sequence before T4 (What rode before a
  ride). It is the same alone in a new scene, after Lumen Field's big air, after Red Square and 13th in the gate's set, and
  on 4.7.2. Before T4 this machine's board finished it in the set, at 648.6 s. It is on Colman Pool's water from 394 s at
  9.55 m/s by the trace's seconds, 6.53 at 396 s, and sinks at 396.6 s under its 5.3 m/s stall, short of the far side,
  where the Mac's board then met the water at 10.84 m/s and left at 5.94, 0.64 m/s to spare (What rode before a ride). This
  machine's data is the one thing left that differs from the Mac's (newer OSM, a rebuild), and the two haven't been told
  apart (task N1). Since T5 the Mac's board meets the water at 12.46 m/s and leaves at 8.43; this machine hasn't ridden it.
- **`tools/ride_order.sh` runs out of memory here,** at its default of 4 at once: each Godot commits about 3.2 GB loading
  the map, and the page file can't grow on a full system drive. `ORDER_JOBS=2` passes, every order the same, in 204 s.
- **`test_resort_events.gd` fails twice, both at Crystal.** The Exterminator rides 83.5 s against limits set for about
  95 s, and the 100 m off-line check reads 18 m. Crystal's ground here is partial (below) and its OSM newer; the two
  haven't been told apart.
- `test_check_scenes.py` and `test_returnkit.py`, as `main` has them, fail here: Windows can't start `tick.sh` as a
  program, and can't remove a tile `np.load` still holds. This branch runs the one through `sh` and closes the other.

Known limits:

- **Crystal is partial.** rockyweb answered 217 of 220 requests 429, so the fetch stopped at 3 of its 134 parts. The rest
  of the map is USGS's DEM and the canopy map, and it rides 139/139 on each rider, but it isn't the Mac's ground.
  `make fetch-crystal` resumes it; then move its tiles aside (Running the ski areas) and `make resorts AREAS=crystal`.
- `05_sources.py` was written back from what the steps read, because the first build's way of making those files wasn't
  kept. Its OSM is Geofabrik's 2026-11-01 extract, the oldest daily one left and 11 days past the first build: 282,119
  footprints against 276k, and 947 rails, 816 stair sets, 578 walls against 942, 807, 559.
- `SKIATTLE_WINDOW` sets the window for one run. Windowed, 1920 × 1080 is clamped to the screen's usable area, 1920 ×
  1032 on a 1080p monitor, so the frame loses height at the same horizontal field of view and can't be set beside
  `game/captures-high`.
- `test_survival.gd`'s budget passes with the machine quiet (p99 1.32 ms of 2) and failed once beside a disk scan (2.19).
- `pipeline/returnkit.py`'s fetch of the returns stopped twice on this link: PDAL's "Could not read" after 15 tiles, which
  S9's retries now cover, and a crash with no message after 100, which no retry inside the process can see. So
  `56_street_spots.py` and `57_verify_street_spots.py` set `returnkit.APART`: 25 tiles to a Python of their own, four at a
  time, and a process that dies goes round again with what it didn't write, 6 times in a row at most. A Python error stops
  the run, as in one process. `test_returnkit.py` checks it with a stand-in that dies and one that raises. Two real tiles
  fetched that way, into a scratch cache, hold the same points as this checkout's, in another order.
- A machine like this one, 24 GB and a page file of 5.4 GB on a full system drive, holds about two maps loading at once:
  `tools/gate.sh` counts the memory itself, and `ORDER_JOBS=2` does it for the `ride_order` step in `tools/validate.sh`. The `net` step loads three whatever is set, 10.8 GB in
  all: on 2026-12-22 it grew the page file until `C:` had 0.5 GB left, so leave it to the Mac (task G19).
- A slower link than the Mac's sets `R20_COPC_TILE_S`: Baker's biggest tile took 368 s here with nothing else running,
  against a limit of 300, so it failed its six tries until given 900.
- In a worktree `tools/link_main_data.sh` makes `.tools` and `data/` NTFS junctions, since `ln -s` makes a full copy
  without Developer Mode, and copies the generated game files, about 2 GB. A pipeline step there writes to the main
  checkout's `data/`. Before `git worktree remove --force`, `cmd /c rmdir` the two junctions, which it leaves behind.
- Python writes CRLF here, so a regenerated `game/features.json` reads as modified until `.gitattributes` normalizes it.
  `.gitattributes` also keeps tracked text LF, since Git for Windows' default breaks `tools/*.sh`. `text=auto` guesses by
  content, so pin a future text-like binary `-text` there. `python3` is the Store's stub on Windows, so `windows_env.sh`
  puts a shim of that name ahead of it, and `.tools/windows.env` gives you that as well. `make import` rewrites the
  `uid` lines of `snow_albedo.png.import`, `snow_normal.png.import` and `default_bus_layout.tres`; put them back. A rebuild
  here gives a `game/stairs.json` and `game/streets.json` of the newer OSM (1,053 more points); the gate above ran on the
  tracked ones. `uptime` isn't in Git Bash, so `validate.sh`'s lines carry no load average. `gh repo clone` leaves
  a checkout asking Git Credential Manager, whose prompt hangs a headless fetch:
  `git config --local credential.helper ""`, then `git config --local --add credential.helper "!gh auth git-credential"`.
- The V3 descents (`tools/v3_compare.py`, "Repeating both descents (V9)") are unrun here. Their Windows commands keep every
  output on `D:` through `.tools/windows.env`, and the measurement of V3's p95 below 16.7 ms on this machine is still open.
- The first `--import` of a checkout logs a script error from Terrain3D's editor plugin (`double_slider.gd:25`) and
  passes on its second try.
- With `.tools/windows.env` sourced, a 25-minute run of every capture and bench left nothing of its own on the system
  drive that a search of the profile could find, but two driver caches can't be moved for one process, since both
  ignore `LOCALAPPDATA`: Direct3D's `%LOCALAPPDATA%\D3DSCache\<hash>` and NVIDIA's `DXCache\*.nvph`, under 0.3 MB
  together, touched as Godot starts. Git's identity and `gh`'s login are still read from it, not written.
