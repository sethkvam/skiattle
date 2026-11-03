# Street spot reference (S6)

What a city ski edit is filmed on, and how many of the Seattle spots `pipeline/56_street_spots.py`
finds. S6 wrote it for the task that fixes the finder's rules; S7 fixed the first three and re-ran the
table, and S8 added the kinds it had no rule for and moved plaza ledges onto full-density returns.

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
| Flat bar | 3 to 8 m, 0.5 to 0.9 m high, level | 10 to 20 km/h | `kind: flatbar`: `barrier=handrail` whose ground varies under 0.3 m along it. 5, and none shows as a level bar on the returns (What S8 measured) |
| Stair set (gap) | 5 to 20 stairs, no rail | 20 to 35 km/h | `kind: stairs` |
| Gap | A 3 to 10 m gap between two surfaces, or a road | 25 to 40 km/h | `kind: gap`: two walkways 3 to 10 m apart across a road, the far one at least 0.5 m lower, over a step, with the air clear on the returns. 8, a marker |
| Drop | 1 to 3 m off a ledge to flat | 15 to 30 km/h | Partly: a `ledge` (0.25 to 1.2 m) or `wall` is a height, not a landing. Roofs are `roof_drop`, below |
| Wallride | A wall of 2 m or more beside the line | 20 to 35 km/h | `kind: wallride`: a `wall` spot 2 m or more over a walkway along its foot for 6 m, read from that foot on the returns. 3, a marker along the run-in |
| Bank to wall | A bank of 18 to 40° ending at a wall or building | 15 to 30 km/h | `kind: bank_to_wall`: `banks()`' test up to a footprint or `wall` line, read on the returns. 1, a marker |
| Roof drop | A low roof, 2 to 5 m up | 15 to 25 km/h | `kind: roof_drop`: an edge of a roof 2 to 5 m over its foot, about flat, with a clear landing on a walkway or hard open ground. 637, a marker along the foot |
| Ledge | 0.3 to 0.9 m high, 4 m or more long | 10 to 20 km/h | `kind: ledge` from OSM `barrier=wall` and `retaining_wall`, and from full-density returns on plazas (`from: plaza`, S8) |

## Recall against `street_spots.json`

S8's re-run: 937 rails, 5 flat bars, 807 stair sets, 420 ledges, 559 walls, 11 banks, 21 skateparks, 8 gaps,
3 wallrides, 1 bank to a wall, 637 roof drops. (S7's: 942 rails, 807 stair sets, 438 ledges, 559 walls. S6 ran it
by hand on `main` at `c246955`: 358 ledges, 576 walls and 22 skateparks, the one outside the lidar
counted.) `56_street_spots.py` holds this table as `KNOWN` and writes each row's result to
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
| 13 | Westlake Plaza, granite ledges and manual pad | 47.61091, -122.33699 | 80 m | two `ledge`s `from: plaza` in Westlake Park: a line 5.5 m long and 0.93 m high, 23 m from the point, and the row beside the fountain, 14.2 m at 0.57 m. The returns show that row as separate blocks, not one ledge | found, in part (S6: missed; S7: a different line, which S8 loses) |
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
measured height, and row 13 on a short line and a row of blocks.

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

## What S8 measured

Each kind has a sample in `pipeline/57_verify_street_spots.py`, which draws it, renders a plan and sections of each
spot on full-density returns to `data/out/street_spot_samples/`, and scores the readings in
`pipeline/street_spot_labels.json`. An agent read each by eye, with no photographs, against what counts as real, which
is set out in that script and was fixed before the draw. The readings say whether the returns show the thing, not
whether it can be ridden.

| Kind | Found | Read | Real on the returns | What the rest are |
|---|---|---|---|---|
| Plaza ledges (`from: plaza`) | 48 | 23 | 18 | a row of blocks, a terrace's edge, half a line; 2 more arguable, counted false |
| Flat bars | 5 | all 5 | 0 | a ramp rail, a deck, a pad's edge, 2 under eaves |
| Gaps | 8 | all 8 | 7 | no lip: the ground falls 0.8 m over 5 m |
| Wallrides | 3 | all 3 | 2 | no clean 2 m face |
| Banks to walls | 1 | 1 | 1 | one spot: no precision |
| Roof drops | 637 | 23 | 23 | |

- **Plaza ledges. The task's bar was 20 of 23, and this is 18 of 23: it isn't met.** Counting the 2 arguable ones,
  a thin line with a sparse stretch and a wedge with one real face, would make it 20, but the rule set before the
  draw counts them false. S7's rule read 27 of 66 real, 16 arguable and 23 false.
  - *The rule.* On a 0.5 m grid of last returns, cells 0.25 to 1.2 m over the local ground (the median cell within
    2.5 m, not the DEM, which dips 0.7 m along Westlake's fountain) make connected lines. A line at least 4 m long is
    a ledge if its returns hold one level band within 0.1 m along at least 80 % of its length, with no gap over 1 m, a
    face on both sides on at least 70 % of it, under 14 % of the returns around it halfway up those faces, and
    little else low within 4 m. Under 8 m it must also be six times as long as it is wide. That gives 43 lines, and a
    second pass finds 5 straight rows of thin blocks.
  - *How far to trust 18 of 23.* The rule's thresholds were tuned on earlier draws of these same lines, and at least
    18 of the final 23 had been in them. Of the 5 that hadn't, 3 are real. So this isn't a held-out figure, and it's
    more likely high than low. A sample of 23 from a pool of 48 can't avoid that.
  - *Westlake.* The row the rule finds, 14.2 m at 0.57 m, is what S7 saw as "about 15 m at a median of 0.53 m, likely
    the long granite ledges". Along it the returns show blocks about 0.7 m long every 2 m, with the plaza's ground
    between them, so it reads as a row of blocks, not one long ledge. It's the one line the sample holds at
    the fountain, and the sample counts it false. The other side of the fountain has fewer returns at ledge height and
    isn't found. S7's curved seat wall, 6.6 m at 0.79 m, is lost: the arc reads as 12.1 m with a level band on 72 % of
    it, under the 80 %. A photograph would settle what these are.
  - *What moved.* 11 of S7's 66 lines have an S8 line along at least half of them, and 36 of S8's 48 aren't along an S7
    line. At one stage of the rule, a look at the lines of S7's with no S8 line near them showed mostly blocks, discs
    and raised slabs, and also some thin walls that look real, so S8 misses some: its recall isn't measured.
  - *Rows are markers.* A box along a row's line would stand across its gaps, so `spots.gd` places no collider for
    `broken: true`. At least one of the 5 (13.8 m, 0.79 m) reads as one continuous wall, and it loses its collider too.
  - *Sidewalks stay out.* This precision on plazas doesn't support reading the 2,558 sidewalk lines as ledges, and
    nothing here tells a ledge from a garden curb. Not tried.
- **Flat bars: none of the 5 shows as a level bar.** OSM has 35 handrails, 27 of them 3 m or longer. A 5 cm bar
  catches about one return a metre at this density, so a missing bar isn't proof, but the five go wrong in ways the
  rule can't see from the DEM. Two run under eaves. One is a ramp rail: the surface beside it falls 0.8 m over its
  12.7 m on a structure the DEM reads flat. Two follow a pad and a deck over 1 m above the DEM, and the returns show
  the level surface but next to nothing at bar height over it. They were placed as rails before and still are, at
  0.9 m over the engine's ground, in the `rail` group, so nothing changes for a rider. A rule worth having would read
  the surface along the rail on the returns; with this few handrails in OSM it wouldn't find many.
- **Gaps: 7 of 8.** Readings every 3 m along every road but motorways, trunks and bridges. A lip is ground that climbs
  at least 0.5 m from the road in 2 m and then goes on level to within 0.25 m; a walkway within 1.5 m of it and of a
  landing 3 to 10 m from it, at least 0.5 m lower; no building between; and air clear of a corridor 1 m either side on
  the surface model and the returns. It takes two readings in a row, and readings within 15 m along a road are one
  gap. That merge and the check on the returns take 27 down to 8. All 8 are on residential streets, 8 to 10 m across,
  and none is within 500 m of a run. They are a sidewalk above the road's other side: this isn't the plaza-to-plaza
  gap a skater would name, and none of the sources names one of them.
- **Wallrides: 2 of 3, of 179 walls that could qualify.** A `wall` spot not on a deck and not flagged, at least 2 m
  high on the returns as read from a walkway along its foot, for at least 6 m of hard, clear ground at under 15°. Most
  walls have no OSM walkway on their foot, so this finds very few. It marks the stretch; the `wall` spot stays the
  collider, and `test_wall_rides.gd` still picks its sites from `wall` spots.
- **Banks to walls: 1.** Of 409 smooth hard patches of 20 m² or more across the city, 377 rise 1.5 m, 24 have their
  top within 2 m of a wall or footprint, and 19 have a surface 2 m over that top beyond it. On the returns 18 of the 19
  don't lie on a plane to within 0.12 m (median), which is planting, a crown or a roof's steps. The rule also wants a
  wall rising from the top with no level crest first, and a walkway near the foot. One is left: 29 m² at 24°, with
  12.8 m of wall over it, 28 m from the Pike Street run. The finder's docstring said as much already: near buildings
  the ground model's slopes are rarely banks.
- **Roof drops: 23 of 23.** `30_buildings.py` floors a height at 3 m, so the rule reads the surface model: every 2 m
  round each footprint under 7 m high, the roof 1.5 m in, 2 to 5 m over the ground 2 m out, level with the roof 3.5 m in
  to within 0.3 m, with the ground and the surface agreeing to 0.3 m at 2 and 6 m out and those two within 0.6 m. Then
  4 m of such edge on a walkway (85) or hard open ground (552). The median drop is 3.7 m and the median edge 4 m. OSM
  tags 469 of them plain `building=yes` and 89 houses, and this says nothing about whether a rider can get up there.

The new kinds are markers, so they can't move a ride. Plaza ledges can, and the city's ride check is in the README.

## Where the rules still miss

- **Plaza ledges (task S8).** 18 of 23 against a bar of 20, and rows that aren't ledges. The two kinds of miss left
  are terrace edges and rows. A person with photographs of Westlake and a few of the 48 could also say what the thin
  lines, about 0.4 m wide and high, really are.
- **Flat bars.** See above: the DEM can't say a handrail is level.
- **Gaps, wallrides and banks to walls** find very few, for lack of OSM walkways at the right places and of banks
  the ground model can tell from roofs.

## Limits

- The 23 spots come from a search and from OSM names, not from watching clips; the list is
  biased to the stairways OSM names and the skateparks OSM maps.
- Feature dimensions and speeds above are estimates, marked as such, and no check has run on
  them.
- Row 12's coordinate is the Square's centre, not the rail.
- 23 of 23 does not measure the finder's recall on rails, ledges and banks; the
  skateparks are in by construction. A fair recall figure needs spots chosen from clips.
- The plaza ledge labels, S8's samples and the wall sections were read by eye by the agent from lidar returns, with
  no photographs. `capture.gd -- --spots` renders each row's biggest placed spot, Westlake's ledge among them,
  for a person to check; Freeway Park's three walls aren't placed, so they have no view.
