# E3: The library's 4th Avenue door: snow to the ceiling

State: open
Status: ready-for-agent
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
- [ ] `secret_library.py --verify` and `make library` pass, a skier still rides in on one surface (the ride in through the
      door, as `test_secrets.gd` rides it, finishes), and `tools/validate.sh` passes.
- [ ] A person looks at `capture_ride.gd`'s library door frame at 1920 × 1080 on a display: the passage shows its floor and
      ceiling, with the snow stopping at the door.

## Comments

### 2026-11-06

Filed from #72's renders.
