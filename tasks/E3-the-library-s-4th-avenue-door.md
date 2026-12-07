# E3: The library's 4th Avenue door: snow to the ceiling

State: closed
Lane: City map
Needs: -
Branch: night/E3-the-library-s-4th-avenue-door

## Task

The first real-display render past the Central Library's 4th Avenue door (E1, #72, 1920 × 1080, Windows, `main` at 15f001e)
shows the snow rising almost to the ceiling just inside, with a patch of bare floor. The lobby, the spiral, the elevator and
the finish (2:37.82) all rode and read well, so the passage is the problem.

From the code on `main`, in `pipeline/secret_library.py`:

- Level 1's floor `y1` is the bare earth at `DOOR_4TH` plus 0.1 m (`Levels`, `:149`), and the passage runs from the lobby's
  `a1` (18.0) to `door_a − 0.1` (22.4), 6.4 m wide, `LIFT_H` tall (`build()`, `:523`).
- A ribbon of snow climbs from the street 1 m outside the door to `y1` at `door_a − 0.1` (`:529`), "so that a skier goes in on
  one surface".
- `terrain_holes()` (`:694`) cuts the terrain only at vertices with `va < DOOR_4TH[0] − keep_in`, `keep_in` 2.9 m (a 2 m cell's
  diagonal and a little), so the terrain is not cut between A 19.6 and the door at 22.4. Level 1 "stands under the hill", so
  wherever the ground there is over `y1`, the terrain's snow comes up through the passage's floor. That is a candidate, not a
  confirmed cause; the patch of bare floor is where a cut cell reaches.
- The view is the capture tool's own camera, not the game's: `capture_ride.gd`'s `_library()` (`:604`) puts it 6 m out from the
  door and 1 m over the door's height, looking in (`:621`). Confirm first that the snow is inside the passage and not ground
  between the eye and the door, by rays, before changing the pipeline.

Choose how: cut the passage's own cells (with the walls kept outside them), or lower the terrain to the floor there, and say
which and why. `test_secrets.gd`'s lobby check (`:290`, 7 × 7 rays onto Level 1's floor around the lift) passes today; it
doesn't look in the passage.

Frames, on the Windows desktop (not reachable from the Mac):
`D:\dev\skiattle-tools\captures\merged-15f001e-1080\library\ride_library_door_open.png`; the same name under `merged-15f001e\`
at 3024 × 1898. That machine rebuilt its data on a newer OSM extract (#72); the library's inputs are the DEM and the
footprint, so check the Mac's build shows the same before changing it.

## Touches

`pipeline/secret_library.py` (`build`, `terrain_holes`, `verify`), `tools/test_secrets.gd`, the README's library section if
a figure moves. A rebuild of the library (`make library`), not the city.

## Done when

- [x] Headless, `test_secrets.gd` casts rays down on a grid at most 1 m apart over the passage (A 18.0 to 22.4, B ±3.2 about
      the door) and each meets Level 1's floor within 0.02 m, or the snow ribbon where it lies; and rays up from 0.1 m over
      that meet the ceiling at `y1 + LIFT_H` within 0.05 m. The PR gives the smallest floor-to-ceiling clearance read.
- [x] The check fails on the Mac's `main` data as it stands, or the PR says it passes there and the Windows build differs.
- [x] `secret_library.py --verify` and `make library` pass, a skier still rides in on one surface (the ride in through the
      door, as `test_secrets.gd` rides it, finishes), and `tools/validate.sh` passes.
- [x] Headless, `test_secrets.gd` checks that each building's cut reaches the drawn terrain and not only the collision:
      cutting it again, Terrain3D sends each map it changes to the GPU for each region it changes it in
      (`height_maps_changed`, `control_maps_changed`). The check fails on `main`'s `secrets.gd`.
- [x] A person looks at `capture_ride.gd`'s library door frame at 1920 × 1080 on a display: the passage shows its floor and
      ceiling, with the snow stopping at the door.

## Comments

### 2026-11-06

Filed from #72's renders.

### 2026-11-10

Taken on `night/E3-the-library-s-4th-avenue-door` (a01c529, 1916b4b). On the Mac's `main` data the snow is inside the
passage, as the task suspected. Of 294 rays from `capture_ride.gd`'s door camera through the door's opening, 16 met the
terrain inside it, at A 20.5 to 22.4 and up to 0.24 m over the floor, all on its Spring Street side (B 4 to 6). The rest
met the floor, the walls and the lobby. The terrain stood at most 0.25 m over the floor where the test's rays read it,
not near the ceiling, so either the Windows frame shows that sheet at a grazing angle, or its terrain stands higher
there. Either way the fix reads the live terrain. The 5th Avenue passage is clear: the terrain stays under Level 3's
floor all through it.

Lowered, not cut. A hole at a vertex takes every cell touching it from the collision, a 4 m square turned 32 degrees to
the passage, so it reaches 2.76 m either way of the vertex across the passage. Only vertices 2.76 m in from the door and
within 0.44 m of the centre line keep their cells inside the walls, which is what `terrain_holes` already cuts, and any
hole nearer the door opens the street outside the glass wall. `terrain_lowered` lists every corner of a 2 m cell that
reaches into the passage (27). `secrets.gd` holds each of them no higher than the bare earth at the door, the floor less
0.1 m, when the map loads, and 14 go down. One of those stands in the doorway under the step of snow (0.14 m), and two
stand outside the wall on the door's Spring Street side and go down 0.35 and 0.18 m (README, known limits).

Checks: `test_secrets.gd`'s new passage check casts 48 rays down, 0.89 m apart and 0.1 m in from the walls, and 48 up.
On `main`'s terrain (this branch's `secrets.json` with `lowered` emptied), 39 meet the floor (worst 0.250 m) and 42 the
ceiling. With the fix all 48 meet each, worst 0.000 m, and the smallest floor-to-ceiling clearance read is 3.600 m.
`make library` and `--verify` pass, with 48,123 of 48,123 vertices inside the shell and the shell's ray check passing.
The ride in finishes on skis in 157.8 s and on the board in 158.3 s, the same as on `main`'s terrain, with no wall hit
and no fall. `tools/validate.sh --only <the 46 steps gate_steps.py names>` passed in 2152 s.

For a person, at a display: run `capture_ride.gd`'s library view at 1920 × 1080 and look at
`ride_library_door_open.png`. The passage should show its brown floor from wall to wall and its ceiling, with the snow
stopping at the step in front of the door. A rough CPU ray-cast of that view on the Mac's data showed the sheet of snow
on the passage's left side before the fix and a clear floor after.

### 2026-11-23

The display check fails. Rendered on the Windows desktop at 1920 × 1080, fullscreen, the High preset, on `main` at `0df0f55` with its data rebuilt for that commit (`make city-scene resort-scenes`, `suzzallo`, `underground`, `needle`, `library`); `capture_ride.gd` (all views) exit 0, `capture_ride: PASS`, and `capture.gd -- --riders` exit 0, no SCRIPT ERROR in either log. The deciding frames are on the orphan branch `scratch/captures-0df0f55` (`f087764`), named by task; all 231 are in `D:\dev\skiattle\game\captures\` on the desktop; the library's inside was rebuilt first, since the desktop's
dated from 2026-11-03, before this task's fix. `E3_ride_library_door_open.png`: the ceiling and its light show, but snow
covers the passage's left half and rises at the back almost to the ceiling; brown floor shows only in a patch at the right
front. So the snow doesn't stop at the door, and the box stays open.

The owner reopened this for an agent; `Branch:` is cleared so the dispatcher can launch it again (the first branch was
`night/E3-the-library-s-4th-avenue-door`). Before changing anything, find which of these it is:

- The desktop's data. It rebuilt on a newer OSM extract than the Mac's, and on that run `make underground` rewrote
  `game/secrets.json` (the Underground's outside probes, 40 points to 39). The closing note's CPU ray-cast on the Mac's
  data showed a clear floor. Check that `secrets.json`'s `lowered` points survive `make underground` and `make library`
  in either order.
- The lowering itself. The fix lowers terrain vertices when the map loads; check that `capture_ride.gd`'s library view
  loads the map through that path, and read the heights under the passage in that view by rays, as `test_secrets.gd`'s
  passage check does.
- The eye. The capture's camera stands 6 m out; confirm by rays that the snow is inside the passage.

`tools/tick.sh built` checks that the library's inside exists, not that it is current, so the Mac's main checkout may
hold a stale one too.

### 2026-12-04

Taken again on `night/E3-the-library-s-4th-avenue-door` (edf6ec9). Of the three candidates it is the second, and wider
than the lowering: none of the cut reached the drawn terrain, the holes included. The rays read the collision, which
`secrets.gd` rebuilds from Terrain3D's maps itself; a display draws Terrain3D's copies of those maps on the GPU. Terrain3D
1.0.2 builds those texture arrays when its data loads (`load_directory`, `update_maps(TYPE_MAX, true)`), before
`seattle.gd` attaches the secrets, and `update_maps(type, false, false)` then sends only the regions marked `edited`.
`set_pixel`, under `set_height` and `set_control_hole`, marks a region `modified`, not `edited`
(`src/terrain_3d_data.cpp` at `v1.0.2-stable`). On the Mac's data, cutting each building again with Terrain3D's
`height_maps_changed` and `control_maps_changed` connected fired neither, for the library (200 holes and 27 lowered
vertices in region (-1, -1)), Suzzallo (81, region (0, -4)) or the Underground (397, region (-1, -1)).

- The data: replaying `make underground` then `make library`, and the other order, through `secretkit.write_building` on a
  scratch copy of `secrets.json` leaves the library's 200 holes and 27 lowered points as they were; each build writes only
  its own entry. `make library` here (48 s) leaves `secrets.json` and `manifest.json` identical to `main`'s, so the main
  checkout's inside is current.
- The eye: `capture_ride.gd`'s library view loads the city through `seattle.gd`, as the test does. A CPU ray-cast of its
  door view from the same eye (6 m out, 1 m over the door's mark, 70° across) against the terrain as its region file holds
  it draws the 2026-11-23 frame: snow over the passage's Spring Street half, the lobby's slope rising behind it almost to
  the passage's ceiling, and the floor's patch at the right front in the same outline. 8,999 of its rays through the
  door's opening meet terrain over the floor. Against the cut terrain none do, and the floor, walls and ceiling fill the
  opening. So the snow is inside, and it is the uncut hill.

Fixed in `secrets.gd`, not the pipeline: `_cut_terrain` marks each region it changes as edited for its `update_maps` calls
and clears the mark after (one region a building, 2.0–2.2 ms headless). Neither cutting nor lowering needs to change: the
collision was right all along, and the earlier choice to lower rather than cut stands. `test_secrets.gd`'s
`_outside_whole` now counts those two signals while it cuts each building again, and checks each map a building changes is
sent for each region it changes it in. On `main`'s `secrets.gd` it fails ("its height map sent for 0 of 1 regions, its
control map for 0 of 1"), with the passage's 48 rays down passing in the same run; with the fix, 1 of 1 for each.

Checks: `make library` and `--verify` pass (48,123 of 48,123 vertices inside the shell; the shell's ray check 2,346 hits,
median 0.126 m, pass). `tools/validate.sh quick` ok in 88 s; `--only library_built,suzzallo_built,underground_built,
needle_built,secrets,secrets_restart,progression,progression_restart` passed in 62 s. The passage's 48 rays down and 48 up
still meet floor and ceiling within 0.000 m, the least clearance 3.600 m, and the ride in finishes on skis in 157.8 s and
on the board in 158.3 s, as before.

For a person, at a display: run `capture_ride.gd -- library` at 1920 × 1080 on a checkout with this merged (no data
rebuild: the change is a script) and look at `ride_library_door_open.png`. The passage should show its brown floor from
wall to wall, its ceiling and the lobby's grey wall beyond, with the snow stopping at the step in front of the door. The
same fix should show in `capture_ride.gd -- suzzallo` and `-- underground`, whose held-down terrain was never drawn either.

### 2026-12-06

The display check passes, rendered on the Windows desktop at 1920 × 1080, fullscreen, the High preset, on `main` at `8bbcfb9` with the library's inside rebuilt for that commit (`make library`, byte for byte the same) and `game/secrets.json` as tracked; `capture_ride.gd -- library suzzallo underground web` exit 0 in 297 s, `capture_ride: PASS`, no SCRIPT ERROR, nothing failed in `ride_report.json`. The deciding frames are on the orphan branch `scratch/captures-8bbcfb9` (`4c47cfc`), named by task; judged by the desktop's agent and by the owner's agent on the Mac, at the owner's request. `E3_ride_library_door_open.png`: the brown floor from wall to wall, the
ceiling and its light and the lobby's grey wall beyond, a pale step in front of the door and no snow in the passage; on
`0df0f55` snow covered its left half. The held-down terrain is drawn in the other two buildings as well:
`E3_ride_suzzallo_portal_open.png` has a clear floor, and the Underground's openings and ramp
(`E3_ride_underground_opening_north.png`, `_south.png`, `_ramp_down.png`) show the ramp's brown floor between brick walls
with the snow stopping at its edges. So 2026-11-23's failure was the terrain cut not being drawn, which #152 fixed, not
the desktop's data. The capture tool's other views of these buildings frame poorly; that is G16. All boxes ticked, so
this closes.
