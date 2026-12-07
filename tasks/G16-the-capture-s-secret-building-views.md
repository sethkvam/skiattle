# G16: The capture's secret-building views frame what they name

State: open
Status: ready-for-human
Lane: Tools
Needs: -
Branch: night/G16-the-capture-s-secret-building-views

## Task

Found in the display check of 2026-12-06 (E3), rendered with `capture_ride.gd -- library suzzallo underground web` on the
Windows desktop at 1920 × 1080 on `main` at `8bbcfb9`; all 78 frames are in `D:\dev\skiattle\game\captures\` on the
desktop, and the first below is on the orphan branch `scratch/captures-8bbcfb9` (`4c47cfc`). Several views don't show what
their names say, so a person checking them has nothing to judge:

- `ride_underground_from_the_air.png` doesn't show the street over the passage: the horizon is tilted and the right half
  is blank white. The 2026-11-23 frame is the same.
- `ride_suzzallo_entrance.png` points up at the ceiling, with the doorway only at the bottom edge (the same on 2026-11-23).
- `ride_suzzallo_ride_240m.png` has a green gate pole right in front of the camera, and `ride_underground_ramp_up.png` a
  tree's canopy filling the top-right corner close to it.

Aim each at what it names, and keep near geometry out of the frame the way W2 makes `_beside()` do, so a view that can't
be framed says so in the report rather than saving a frame of a wall.

## Touches

`game/tools/capture_ride.gd` (the `suzzallo` and `underground` views, perhaps a shared clear-frame check with W2), the
README's line on the capture tool.

## Done when

- [x] Headless, each of these views reports what it framed and whether the frame was clear, by the rule the PR states.
- [x] `tools/validate.sh quick` passes.
- [ ] A person looks at the `suzzallo` and `underground` views at 1920 × 1080 on a display: each shows what its name says.

## Comments

### 2026-12-06

Filed from E3's display check at the owner's call. Not a game bug: the capture tool's views only.

### 2026-12-07

Done headless; a person still to look. `capture_ride.gd`'s `suzzallo` and `underground` views are framed (`_framed()`,
the README's paragraph on the capture tool). The rule: each view names a point (a door, the line 12 m on, the street over
the Underground, the rider's chest), and its frame is clear when a ray to that point meets nothing more than 0.5 m short
of it, and what is in the way, anything but the named building or the ground nearer than half the way, fills at most 10 %
of the frame's middle half and 10 % of the whole, by 32 x 18 rays against the collision, the trees' crowns and the
course's markers. A view tries other eyes and is shot from the first clear one; a view of the ride waits up to 15 m past
its mark; a view with none isn't saved, and the run prints its frame's map. Headless on the Mac all 38 are clear:

- `ride_suzzallo_entrance`: the course measures its length flat, so 12 m on from 6 m was the Reading Room's floor, 7.6 m
  up the elevator's shaft; the eye looked 35° up into the lobby's ceiling. It now looks to the shaft's foot.
- `ride_underground_from_the_air`: from 70 m over the passage, 57 m to the south-east, a tower's roof (`bldg_tall_4_7`)
  filled 75 % of the frame's middle. It now looks down First Avenue at 60° from over its north end, the roof on 2 %.
- `ride_suzzallo_ride_240m`: at 240 m the START banner's south post stood down 18 % of the middle. The view waits to
  241.6 m. The post stands 0.47 m from the run's line where it leaves by the middle portal (234.5 m along), so a rider
  rides through it: a game matter for the owner, not this task's.
- `ride_underground_ramp_up`: clear on the Mac's trees, whose nearest crown, 5.2 m from the eye, stands over the frame;
  the desktop's trees differ (a newer OSM extract).
- `ride_underground_sidewalk_shut` swings 20° off the frontage, which filled 21 % of the frame.

For a person, at 1920 x 1080 on a display, on this branch: `capture_ride.gd -- suzzallo underground`. Check that each
`ride_suzzallo_*` and `ride_underground_*` frame shows what its name says, in particular the four above, and that the
run's last lines read `38 views framed, 38 clear` (any view not clear is named there, its map printed, and not saved).
