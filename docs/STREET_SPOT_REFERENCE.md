# Street spot reference (S6)

What a city ski edit is filmed on, and how many of the Seattle spots `pipeline/56_street_spots.py`
finds. Written for the follow-up task that fixes the finder's rules; nothing in the game changes.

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
| Ledge | 0.3 to 0.9 m high, 4 m or more long | 10 to 20 km/h | `kind: ledge` from OSM `barrier=wall` and `retaining_wall` only |

## Recall against `street_spots.json`

`data/out/street_spots.json` as on `main` at `c246955`: 942 rails, 807 stair sets, 358 ledges,
576 walls, 11 banks, 22 skateparks. A spot is **found** when a spot of a plausible kind lies
within the radius and carries the right OSM name where the spot has one; **wrong dimensions**
when the best match's step count is more than 25 % off the tagged or published count, or its
height is not what the spot is; **missed** when no spot of the kind lies within the radius.
Coordinates are WGS84 from the OSM way. Skatepark rows are found trivially (the finder reads
OSM `sport=skateboard`), and say nothing about the rails and ledges inside a park, which the
data doesn't resolve.

| # | Spot | Lat, lon | Radius | Finder says | Result |
|---|---|---|---|---|---|
| 1 | Howe Street Stairs (Capitol Hill to Eastlake) | 47.63582, -122.32325 | 150 m | `stairs`, 2 flights, 257 steps (untagged: drop ÷ 0.17 m), drop 44.7 m, 121 m; published 388 | **wrong dimensions** |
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
| 13 | Westlake Plaza, granite ledges and manual pad | 47.61091, -122.33699 | 80 m | one 10 m `rail` of 1.0 m drop; no `ledge` or `wall` | **missed** |
| 14 | Seattle Center Skate Plaza | 47.62141, -122.34672 | 60 m | `skatepark`, 1,530 m² | found |
| 15 | Lower Woodland skatepark | 47.66779, -122.34223 | 60 m | `skatepark`, 1,547 m² | found |
| 16 | Ballard Bowl | 47.67046, -122.38566 | 60 m | `skatepark`, 503 m² | found |
| 17 | Delridge Skatepark | 47.56446, -122.36419 | 60 m | `skatepark`, 1,484 m² | found |
| 18 | Jefferson Park skatepark | 47.56922, -122.30909 | 60 m | `skatepark`, 1,268 m², unnamed | found |
| 19 | Roxhill Skatepark | 47.52064, -122.36948 | 60 m | `skatepark`, 937 m², unnamed | found |
| 20 | Judkins Park skatepark | 47.59166, -122.30409 | 60 m | `skatepark`, 934 m², unnamed | found |
| 21 | Marginal Way Skatepark | 47.57583, -122.33942 | 60 m | `skatepark`, 895 m² | found |
| 22 | Freeway Park | 47.60970, -122.33150 | 200 m | 4 `wall`, 1 `ledge`, 7 `rail`, 1 `stairs`; the biggest `wall` is 15.7 m high, 284 m long | **wrong dimensions** |
| 23 | International Fountain bowl | 47.62225, -122.35199 | 60 m | `bank`, 19.8°, 2.25 m high, 82 m² | found |

Also named in the sources but left out of the count: Gas Works Park's 2021 pop-up rails and
jumps (Seattle Met) were temporary, so no map holds them; 2 rails and 5 stair sets lie within
250 m of the park, none of them that.

**Tally: 20 found, 2 wrong dimensions, 1 missed, of 23.** Eleven of the twenty are stairways
and rails; eight are skateparks, so the only real test of the finder's rules is the first
13 rows plus Freeway Park and the fountain. Row 1 and row 22 are the first things to look at.

## Where the rules miss

Line numbers are `pipeline/56_street_spots.py` on `main`.

- **Plaza ledges (row 13, Westlake Plaza).** `walls()` (line 300) reads only OSM
  `barrier=wall` and `retaining_wall`, and a plaza's granite ledges are mapped as neither.
  A rule that would find it: in the walkway and plaza footprint `banks()` already builds
  (`paths`, line 359), take the lidar surface minus ground (`dsm_1m.tif` less `dem_1m.tif`) on
  hard ground (NAIP NDVI below `HARD_NDVI`, 2 m clear of building eaves), keep lines of
  `LEDGE_M` height (0.25 to 1.2 m) and `WALL_MIN_M` (4 m) length, and emit them as `ledge`.
- **Freeway Park's wall height (row 22).** A free-standing wall with no `height` tag takes the
  median of `dsm − dem` along it (line 328 to 330), which for a wall on or beside I-5's
  decks and the park's tree crowns reads 15.7 m. `on_structure` is already computed (line 338)
  but the height is not capped by it. A rule: for a `lidar`-sourced wall height above 3 m with
  no tag, take the 20th percentile along the wall instead of the median, and flag the spot
  `height_from: "lidar-unverified"` when the two differ by more than 1 m.
- **Howe's step count (row 1).** The spot has two flights and no `step_count`, so `steps` is
  the lidar drop divided by `mean(RISER)` = 0.17 m (line 262). Published 388 steps over a
  44.7 m drop is a 0.115 m riser, under the 0.15 m `RISER` minimum, so the published figure
  most likely counts landings or more flights than the chain holds. The rule to check is the
  chaining in `stairways()` (line 189): `LANDING` = 30 m is not exceeded by a street crossing,
  but a break in OSM's flights longer than that splits the stairway. Compare the chain's
  flights with OSM's `East Howe Street` ways before changing `LANDING`.
- **Flat bars, gaps, wallrides, bank to wall, roof drops.** None has a rule today. A flat bar
  needs `barrier=handrail` with a drop under about 0.3 m split off from stair rails in
  `handrails()` (line 274). A gap needs two walkable surfaces 3 to 10 m apart at a height
  step across a road: `banks()`' road mask (line 362) is where the roads already are. A
  wallride and a bank to wall need the eave exclusion at line 413 relaxed to wall lines only
  and a bank test that ends at a `walls()` or building line. A roof drop needs
  `building:part` roofs between 2 and 5 m with a walkway or open ground at the foot, from
  `30_buildings.py`'s heights.

## Limits

- The 23 spots come from a search and from OSM names, not from watching clips; the list is
  biased to the stairways OSM names and the skateparks OSM maps.
- Feature dimensions and speeds above are estimates, marked as such, and no check has run on
  them.
- Row 12's coordinate is the Square's centre, not the rail.
- One miss out of 23 does not measure the finder's recall on rails, ledges and banks; the
  skateparks are in by construction. A fair recall figure needs spots chosen from clips.
- Fixing the rules above is a follow-up task, not part of this one.
