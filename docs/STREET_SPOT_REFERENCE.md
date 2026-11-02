# Street spot reference (S6)

What a city ski edit is filmed on, and how many of the Seattle spots `pipeline/56_street_spots.py`
finds. S6 wrote it for the task that fixes the finder's rules; S7 fixed the first three and re-ran the
table. The rest are task S8.

## Sources and what they are worth

Agents can't watch video, and the Newschoolers forum and the skate databases are mostly
video pages. A search for Seattle urban ski edits on Newschoolers returned nothing usable, and
the skate spot database page `skatevideosite.com/locations/westlake-plaza-seattle` answered
HTTP 403. What this document stands on:

| Source | Used for |
|---|---|
| [Seattle Met, "Municipal Moguls" (2021-02)](https://www.seattlemet.com/travel-and-outdoors/2021/02/urban-skiing-and-snowboarding-is-our-new-favorite-sport-seattle-snow-2021) | Where Seattle skiers actually rode in the 2021 snow: Roy Street and Denny Hill, Thomas Street, Gas Works Park (a pop-up park with jumps and rails) |
| [Daily Hive, "People were skiing down Seattle streets"](https://dailyhive.com/seattle/ski-seattle-streets) | Pike Place Market, Queen Anne Avenue, 60th Street, Discovery Park: all streets, not rails |
| Search listings quoting Curbed Seattle and [the-house.com](https://www.the-house.com/portal/our-favorite-seattle-washington-skateparks/) | Westlake Plaza (long low granite ledges, a manual pad), UW Red Square (a six-stair handrail by the administration building), Lower Woodland (stair sets, ledges, a-frames, euro gaps, handrails), Jefferson Park (large rails), Delridge, Roxhill, Judkins, Ballard |
| OSM (`data/work/osm.gpkg`) | Coordinates and tagged `step_count` of every named stairway below |
| Seattle Parks, Wikipedia (step counts in `KNOWN`, `56_street_spots.py`) | Howe 388 steps, Blaine 293 |

Skate sources describe skateboard spots; a ski edit rides the same stairs, rails, ledges and
banks, but nobody has checked a single one of these against a ski clip. Treat the list as the
places a person in Seattle would think of first, not as a count of what has been filmed.

## Feature types

Dimensions below are **the author's working figures for park and street skiing, not cited
from a source**: no written source found for this task gives them. Check one against a clip or a
resort's terrain-park spec before a rule or a course depends on it. The right-hand column is
what the finder produces today.

| Feature | Typical size (estimate) | Speed it is hit at (estimate) | Finder today |
|---|---|---|---|
| Down rail | 3 to 15 stairs, 3 to 15 m long, 20 to 35° | 10 to 20 km/h: slow enough to turn onto it | `kind: rail`: OSM `highway=steps` with a handrail on half its length, or `barrier=handrail` alone. Drop, length, angle measured from lidar |
| Kinked rail | Down, flat, down: a stairway with landings, 20 to 50 m | as down rail | Flights chained across landings of up to `LANDING` = 30 m into one `rail` or `stairs` spot |
| Flat bar | 3 to 8 m, 0.5 to 0.9 m high, level | 10 to 20 km/h | Not found. `barrier=handrail` is read as a stair rail, and its drop is measured |
| Stair set (gap) | 5 to 20 stairs, no rail | 20 to 35 km/h | `kind: stairs` |
| Gap | A 3 to 10 m gap between two surfaces, or a road | 25 to 40 km/h | Not found |
| Drop | 1 to 3 m off a ledge to flat | 15 to 30 km/h | Partly: a `ledge` (0.25 to 1.2 m) or `wall` is a height, not a landing |
| Wallride | A wall of 2 m or more beside the line | 20 to 35 km/h | Free-standing walls are `wall`; nothing says one has a run-in beside it |
| Bank to wall | A bank of 18 to 40° ending at a wall or building | 15 to 30 km/h | Not found; the finder drops banks within 2 m of a building's eaves |
| Roof drop | A low roof, 2 to 5 m up | 15 to 25 km/h | Not found. A roof is a building height in `30_buildings.py` |
| Ledge | 0.3 to 0.9 m high, 4 m or more long | 10 to 20 km/h | `kind: ledge` from OSM `barrier=wall` and `retaining_wall`, and from the lidar on plazas (`from: plaza`, S7) |

## Recall against `street_spots.json`

S7's re-run: 942 rails, 807 stair sets, 438 ledges, 559 walls, 11 banks, 21 skateparks. (S6 ran it
by hand on `main` at `c246955`: 358 ledges, 576 walls and 22 skateparks, the one outside the lidar
counted.) `56_street_spots.py` now holds this table as `KNOWN` and writes each row's result to
`known_spots` in `street_spots.json`, so the next rule change re-runs it.
A spot is **found** when a spot of a plausible kind lies
within the radius and carries the right OSM name where the spot has one; **wrong dimensions**
when the best match's step count is more than 25 % off the tagged or published count, or its
height is not what the spot is; **missed** when no spot of the kind lies within the radius.
Coordinates are WGS84 from the OSM way. Skatepark rows are found trivially (the finder reads
OSM `sport=skateboard`), and say nothing about the rails and ledges inside a park, which the
data doesn't resolve.

| # | Spot | Lat, lon | Radius | Finder says | Result |
|---|---|---|---|---|---|
| 1 | Howe Street Stairs (Capitol Hill to Eastlake) | 47.63582, -122.32325 | 150 m | A `stairs` and a `rail`, one stairway across Lakeview Boulevard: 3 flights, 365 steps (untagged: drop ÷ 0.17 m), drop 65.1 m, 241 m; published 388 | found (6 % under; S6: wrong dimensions) |
| 2 | Blaine Street Stairs | 47.63493, -122.32181 | 150 m | `rail`, 3 flights, 255 steps (tagged), drop 53.0 m, 148 m; published 293 | found (13 % under) |
| 3 | Harbor Steps | 47.60675, -122.33859 | 60 m | 9 pieces; best `rail`, 3 flights, 16.3 m drop over 82 m including its landings across streets | found |
| 4 | Pike Street Hillclimb | 47.60825, -122.34152 | 60 m | `rail`, 3 flights, about 64 steps, 11.1 m drop, 61 m | found |
| 5 | Yesler Hillclimb | 47.59993, -122.31974 | 60 m | `rail`, 81 steps, 13.8 m, 15° | found |
| 6 | Galer Street stairs (Queen Anne) | 47.63231, -122.34838 | 60 m | `rail`, 3 flights, 177 steps, 31.2 m; the one flight at the point is tagged 118 | found |
| 7 | Crockett Street stairs (Queen Anne) | 47.63802, -122.34146 | 60 m | `rail`, 134 steps, 22.7 m, 17.5° | found |
| 8 | West Howe Street stairs (Queen Anne) | 47.63603, -122.37324 | 80 m | `stairs`, 2 flights, 142 steps, 24.1 m (no handrail tagged) | found |
| 9 | South Lane Street stairs | 47.59664, -122.29016 | 60 m | `rail`, 2 flights, 169 steps, 29.5 m | found |
| 10 | Day Street Hillclimb | 47.59034, -122.29336 | 60 m | `stairs`, 98 steps (tagged 98), 17.6 m | found |
| 11 | Randolph Avenue stairs | 47.60666, -122.28596 | 60 m | `rail`, 134 steps, 22.7 m | found |
| 12 | UW Red Square, six-stair rail by the administration building | 47.65603, -122.30944 (the Square's centre) | 120 m | 7 rails and 4 stair sets, mostly short ones of 1.7 to 2.2 m drop | found, unconfirmed: the building's exact side isn't known, so which rail it is can't be said |
| 13 | Westlake Plaza, granite ledges and manual pad | 47.61091, -122.33699 | 80 m | one `ledge`, `from: plaza`, in Westlake Park: 6.6 m, 0.79 m high, 19 m from the point. The long ledges beside the fountain aren't found | found, in part (S6: missed) |
| 14 | Seattle Center Skate Plaza | 47.62141, -122.34672 | 60 m | `skatepark`, 1,530 m² | found |
| 15 | Lower Woodland skatepark | 47.66779, -122.34223 | 60 m | `skatepark`, 1,547 m² | found |
| 16 | Ballard Bowl | 47.67046, -122.38566 | 60 m | `skatepark`, 503 m² | found |
| 17 | Delridge Skatepark | 47.56446, -122.36419 | 60 m | `skatepark`, 1,484 m² | found |
| 18 | Jefferson Park skatepark | 47.56922, -122.30909 | 60 m | `skatepark`, 1,268 m², unnamed | found |
| 19 | Roxhill Skatepark | 47.52064, -122.36948 | 60 m | `skatepark`, 937 m², unnamed | found |
| 20 | Judkins Park skatepark | 47.59166, -122.30409 | 60 m | `skatepark`, 934 m², unnamed | found |
| 21 | Marginal Way Skatepark | 47.57583, -122.33942 | 60 m | `skatepark`, 895 m² | found |
| 22 | Freeway Park | 47.60970, -122.33150 | 200 m | 4 `wall`, 1 `ledge`, 7 `rail`, 1 `stairs`; the three `wall`s over I-5 that read 13.0 to 15.7 m are 3 m and `height_from: "lidar-unverified"`, and stay out of the game | found (S6: wrong dimensions) |
| 23 | International Fountain bowl | 47.62225, -122.35199 | 60 m | `bank`, 19.8°, 2.25 m high, 82 m² | found |

Also named in the sources but left out of the count: Gas Works Park's 2021 pop-up rails and
jumps (Seattle Met) were temporary, so no map holds them; 2 rails and 5 stair sets lie within
250 m of the park, none of them that.

**Tally: 23 found, 0 wrong dimensions, 0 missed, of 23** (S6: 20, 2 and 1). Twelve of the
twenty-three are stairways and rails; eight are skateparks, so the only real test of the finder's
rules is the first 13 rows plus Freeway Park and the fountain. Row 22 passes on its flag, not on a
measured height, and row 13 on one ledge of several.

## What S7 measured

Full-density returns below are the King County 2021 flight on USGS's EPT copy (about 10 points per m²;
`dsm_1m.tif` is built from about one point per 4 m²), read for checking only: the finder doesn't need them.

- **Plaza ledges (row 13).** S6's rule, surface over ground on hard ground in the whole walkway and
  plaza footprint, gives 22,937 connected masks, nearly all on sidewalks. Three changes from it:
  - *Over the highest ground the cell can see.* The DSM takes the highest return within 1.41 m of a
    cell (PDAL's default radius, resolution × √2) and the DEM the ground at the cell, so a 10° slope
    reads as a 0.25 m ledge.
  - *Clear of OSM's own lines.* A cell within 2 m of any `barrier` or stair is out: those are rails, walls
    and stairs already, or fences and hedges. Roads, car parks and water are out with the mask `banks()`
    uses (`off_limits()`).
  - *Plazas only.* With every filter on, the walkways still give 2,558 lines against the plazas' 66. A
    look at 36 of them at random against full-density returns found garden curbs, low walls, hedges and
    a line of parked vehicles, read by eye and not counted. As `ledge` they would multiply the map's
    colliders 2.4 times for spots no source names, so the rule keeps to `highway=pedestrian` and
    `place=square` areas (344 areas, 27 ha).

  A line must also be at least `WALL_MIN_M` (4 m) long once the DSM's reach is off its ends, at most 4 m
  wide as a mask, and level to 0.4 m (10th to 90th percentile). That leaves 66, 4.0 to 20.6 m long and
  0.30 to 1.13 m high. **They are candidates, like the banks.** Each was read by eye against its
  full-density first returns: 27 follow a continuous low structure (planter edges, seat walls, a ring
  round a tree pit), 16 are arguable (thin, or part of the line), and 23 aren't ledges: rows of bollards
  or planters that the DSM's reach joins into a line, a line 2 m beside the structure, the middle of a
  raised slab. Heights hold up: the DSM's height less the top of the low returns along the line
  is −0.01 m (median; 10th to 90th percentile −0.16 to +0.05 m, 62 ledges).

  At Westlake the returns show more than the rule finds. It finds a curved seat wall (6.6 m, 0.79 m;
  0.78 m on the returns). The low returns beside the square fountain, over about 15 m at a median of 0.53 m
  and likely the long granite ledges the listings describe, stand within the DSM's reach of the fountain
  (up to 5 m on the returns) and under NAIP's summer crowns, so the DSM can't separate them. Testing each
  line on full-density returns helps but doesn't settle it: a share of low returns along the line of at
  least 0.25 keeps 25 of the 27 and 8 of the 23 false. It would also put a network read in a step that runs
  offline, so S8 takes it up.
- **Freeway Park's wall height (row 22).** OSM tags the three walls `layer=1`. Along them the DEM is
  I-5's roadway and the full-density returns are the park's lids and planting, 5 to 15 m above it, so
  the median never was a wall's height, and no percentile is either. The rule, on a free-standing wall
  with no `height` tag: above 3 m take the 20th percentile; and if the median and that differ by more than
  1 m, or the wall is under canopy (median NDVI at least `HARD_NDVI`), or OSM puts it on a bridge or deck at
  any height, flag it `height_from: "lidar-unverified"` and cap it at 3 m.

  | Free-standing walls and ledges, no `height` tag, placed in the game | S6 | S7 |
  |---|---|---|
  | Over 3 m | 206 | 38 |
  | Tallest | 101.0 m | 12.2 m |
  | Median / 90th percentile | 2.32 / 8.56 m | 1.98 / 3.00 m |
  | Against the 14 walls OSM gives a height: median absolute error | 0.54 m | 0.26 m |
  | The same: within 0.5 m, in the right class (ledge or wall) | 50 %, 71 % | 71 %, 79 % |

  14 walls become ledges. 152 placed walls and ledges carry the flag, and the 91 on decks stay out of the
  game as they were. The 38 left over 3 m aren't flagged: about ten of 15 sampled show a flat top with returns
  down the wall's face, one of them 6 m high. Three walls read bare ground on over a fifth of their
  length and drop out under `LEDGE_M`; two of them are the ship canal's 1917 seawalls at the Montlake Cut
  (`wall=seawall`), 591 and 764 m long, whose tops are about level with the path.
  The cap comes from S6's threshold and the tags: 13 of the 14 are 2 m or under. It clips a real tall wall
  whose top a crown hides, and the flag says so. The rule steps at 3 m: a wall reading 2.99 m keeps its median
  and one reading 3.01 m takes its percentile, so a rebuild with new OSM or lidar can move a wall near 3 m by
  metres. Read a flipped class there as the rule, not a regression.
- **Howe's step count (row 1).** OSM's `East Howe Street` holds three flights down the hill: 33 m and 77 m,
  which chain, then a 39 m gap, then 81 m. The gap is the crossing of Lakeview Boulevard, mapped as
  `East Howe Street` footways and a zebra crossing. So the chain stopped at `LANDING` (30 m), as S6
  suspected, and `LANDING` stays. The whole stairway drops 65.1 m, so 388 steps is a 0.168 m riser, inside
  `RISER`: S6's 0.115 m came from the split chain, and the published count stands. Flights of one
  OSM name up to `STREET_GAP` (45 m) apart now stay separate spots, and each carries the whole
  stairway's figures in `stairway`: 20 stairways, 43 spots, with Howe at 3 flights and 365 steps. They
  don't merge because a merged Howe would be under half handrail, a `stairs`, and lose its 81 m rail, and
  a merged `rail` would stand a bar across the road. No rail or stair set moved: both lists match S6's
  but for `id` and `stairway`.

## Where the rules still miss

- **Flat bars, gaps, wallrides, bank to wall, roof drops (task S8).** None has a rule today. A flat bar
  needs `barrier=handrail` with a drop under about 0.3 m split off from stair rails in
  `handrails()`. A gap needs two walkable surfaces 3 to 10 m apart at a height
  step across a road: `off_limits()`' road mask is where the roads already are. A
  wallride and a bank to wall need the eave exclusion in `banks()` relaxed to wall lines only
  and a bank test that ends at a `walls()` or building line. A roof drop needs
  `building:part` roofs between 2 and 5 m with a walkway or open ground at the foot, from
  `30_buildings.py`'s heights.

## Limits

- The 23 spots come from a search and from OSM names, not from watching clips; the list is
  biased to the stairways OSM names and the skateparks OSM maps.
- Feature dimensions and speeds above are estimates, marked as such, and no check has run on
  them.
- Row 12's coordinate is the Square's centre, not the rail.
- 23 of 23 does not measure the finder's recall on rails, ledges and banks; the
  skateparks are in by construction. A fair recall figure needs spots chosen from clips.
- The plaza ledge labels and the wall sections were read by eye by the agent from lidar returns, with no
  photographs. `capture.gd -- --spots` renders each row's biggest placed spot, Westlake's ledge among them,
  for a person to check; Freeway Park's three walls aren't placed, so they have no view.
