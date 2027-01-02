## Ski areas: Mt. Baker, Stevens Pass, Crystal Mountain

Each ski area is its own map, at true scale (no exaggeration), with every named run in OSM as a
course and a bus from Seattle (see Buses). The pipeline is the `r*.py` scripts; each takes
`baker`, `stevens`, `crystal` or none for all three, and writes `data/resorts/<key>/` and
`game/resorts/<key>/` (all generated).

Before any map was built, `pipeline/resort_spec.json` wrote down what each resort publishes about
itself: summit and base elevations, vertical, the lift table and every named run on the official
trail map (transcribed by hand from Baker's 2025-26 map, Stevens' 2024/2025 guide and Crystal's
VistaMap map), each figure with its source. `r60_verify.py` checks the maps against it.

| Layer | Source | How |
|---|---|---|
| Area | OSM ski-area boundary, downhill pistes and lifts (Overpass, `r10_osm.py`) | Their extent plus 1.5 km, out to whole kilometres: Baker 7 × 6 km, Stevens 7 × 6 km, Crystal 8 × 11 km |
| Ground, Stevens | USGS 3DEP WA_CentralWildfire 2022, streamed from the Entwine point tiles like Seattle's; USGS 1 m DEMs of King County 2021 and Eastern Cascades 2019 past that flight's edge | IDW of class-2 returns per 1 km tile. 97.8 % of the map is lidar ground: 49.3 % returns, 48.3 % the other two flights' DEMs, 0.3 % the flight's own 1 m DEM under the densest canopy. The returns match that DEM, put back on its frame, to a median −0.004 m (MAD 0.07 m, best shift (−0.05, −0.05) m; see Stevens' ground and its DEM) |
| Ground, Baker | USGS 3DEP WA Western North 2016 QL1 (flown 2016-08-19), all 44 of the flight's tiles over the map, streamed as COPC from Microsoft Planetary Computer (see Baker's point cloud); USGS's 1 m DEM of the same flight where no ground return reached; the 1/3″ DEM past the flight | IDW of class-2 returns per 1 km tile, as at Stevens. 84.6 % of the map is ground from returns (every run: 25.8 km), 0.6 % the flight's 1 m DEM (its lakes, and a hole in one tile's returns), 1.1 % filled from the edges, 13.7 % the 1/3″ DEM (ridges to the north and east, past the flight); the ground matches USGS's own 1 m DEM of the flight to a median −0.002 m (MAD 0.07 m, p95 0.73 m over 35.5 M cells) |
| Ground, Crystal | Pierce County's lidar, flown 2010-10-19..21: its raw flight lines from USGS rockyweb (see Crystal's point cloud); USGS's 1 m DEM of Eastern Cascades 2019 south of that flight; the 1/3″ DEM past both | Ground classified from the returns (SMRF), then IDW per 1 km tile as at Stevens and Baker. 82.3 % of the map is lidar ground: 61.7 % returns (57.5 of the runs' 58.5 km), 20.6 % the 2019 DEM. The returns match USGS's 1/9″ DEM of the same flight, read back by its measured offset, to a median 0.030 m (MAD 0.13 m) |
| Trees | First returns (CHM). Where the flights' returns stop (Stevens west of the county line, Baker's ridges past its flight, Crystal south of its flight lines): the Meta/WRI 1 m global canopy height map (heights from Maxar imagery, trained on aircraft lidar), not lidar | Watershed crowns as Seattle's, all conifers; masked under buildings and 4 m either side of every lift, and at Baker the tops on rock faces taken out (`r30_trees.py`): 202k, 212k and 565k trees. Baker's and Crystal's against the canopy map they replace: see their point clouds, and Rock faces among Baker's trees |
| Runs | OSM `piste:type=downhill`, by name (`piste:name`, else `name`) | Ways merged and chained top to bottom; checked against the ground (below) and become courses with their trail-map rating (`r40_runs.py`): 44, 75 and 139 runs, six of Baker's named or traced from its trail map (see Baker's trail map) |
| Lifts | OSM `aerialway` ways and `aerialway=pylon` nodes | A tower at every OSM pylon (all 28 lifts have them), haul ropes, and an overhead terminal housing on two posts at each end; towers and posts collide (`r50_export.py`). Baker's chairs hang on the rope (see Baker's lifts) |
| Lodges | OSM buildings | Blocks with snow roofs: the first returns' height at Stevens and Baker, else 9 m (over 500 m²) or 5 m; `building=roof` shelters are slabs on posts. Baker's Heather Meadows and White Salmon day lodges are modelled from their returns (see Baker's lodges) |
| Mountains | USGS 3DEP 1″ DEM, 60 km round each map | Seattle's backdrop method at 40 m and true scale (`r45_backdrop.py`): Mount Baker 3281 m and Shuksan 2762 m from Baker, Glacier Peak and the Stuart Range from Stevens, Rainier 4380 m from Crystal |

The runs are checked against the ground because OSM runs are drawn by hand over imagery:

- **Lane.** The mean distance from a run's line to the nearest open cell (canopy under 2 m). Over 10 m
  the line is snapped onto the least-cost path through a 60 m corridor where forest costs 25 times open
  snow; glades are kept as drawn. Every line sits a median 0.1 m from its lane, on the lidar's canopy at
  all three; one needed snapping (Crystal's Lower Employee Housing, 11.4 m off, moved 31 m).
- **Rideable.** A line through a building, a lift tower or a terminal post (OSM's own positions, 2 m
  clear) or over ground steeper than 50° (the rider's floor limit is 55°) goes round it through the same
  corridor: on a fresh least-cost path from top to bottom, or, where that path would climb over 5 m more,
  with only the stretches that cross one (40 m either side) replaced and the rest as drawn. The path
  counts each metre a step climbs steeper than 10° as 50 m of open snow, and ten times that on ground
  steeper than 25° by its slope over 5 m. A path that ignored height had taken Crystal's I-405 down a
  hollow and 46 m up 32° pitches to get round a few cells of road bank. `test_contracts.gd` rides each
  number on made-up planes, on skis, the board and the snowskate (I9; I16 answered what it found):
  - *10°, free.* The rider skates such a step rather than stepping up it. Its 2 m/s² push, less the
    glide and air drag, holds speed up 9.4–9.6° from 0.5 m/s under `skate_max` (the rule's first reason,
    asin(2/9.81) = 11.8° less the glide's 2°, left out the drag, 0.08 m/s² on the board at 5.5 m/s). Up
    10° it loses 0.065–0.104 m/s², so after 10 s it still skates at 2.6–4.5 m/s, and it would skate 14 m
    of height (the snowskate), 24 m (the board) or 30 m (skis) before slowing to the step-up's 1 m/s. The
    longest unbroken free climb on a ski area's line is 4.3 m (Crystal's pickhandle ridge), and on the
    city's 5.7 m (Queen Anne's fall line, on its 3× ground). The test holds the grade the push holds
    within 1° of the free grade. The 1° is a choice, not a bound: 1° more could cost the push up to
    0.17 m/s², 0.83 m/s on skis and the board from 5.5 m/s up 4.3 m, but 1.6 m/s on the snowskate from
    3.4 m/s, and more up the city's 5.7 m. The push as ridden loses 0.065–0.104 m/s², which skates up both. The free step
    counts on the speed a rider carries into a climb: from a standstill the push holds 9.7°, and up 10°
    the rider steps up at 1 m/s, 0.17 m of height a second, which 50 m a metre would price as open snow
    at 8.7 m/s; up the 4.3 m that is 25 s. Lowering the free grade to 9°, under the 9.4–9.6° the push
    holds, was tried and dropped (9.5° wasn't tried): the cost goes from nothing to 50 m a metre at the
    threshold, so a 9.5° step, where the push loses at most 0.033 m/s², was priced as stepped up. That moved 14 of Baker's 44 lines,
    13 of Stevens' 75, 19 of Crystal's 139 and four of the city's six fall lines, mostly by a metre or two,
    and laid Highland Park's fall line round the 6 m drop at 0.57 km through a 200 m circle instead of
    50 m, over a 7.8 m drop at 602 m, where the skis fell into a tree at 8.9 m/s and hit the ground at
    8.06 m/s, over the ride test's 8; that `make rides` stopped there, before the board and the ski areas
    rode.
  - *50 m a metre.* Steeper, the rider steps up the whole rise at 1 m/s, gaining at most 0.4 m of height
    a second (`rider.gd`): 0.30 m/s up 17.5° and 0.40 up 33.4°, so a metre at 50 m stands for open snow
    ridden at 15–20 m/s, paces the autopilot rides (`skate_max` to its `v_cap` of 26). The autopilot
    made 0.18 m/s up I-405's 32° pitch, and rides at about 10 m/s.
  - *Ten times that past 25°.* The factor stands for a stall, not a pace, and is chosen. Up a face
    steeper than asin(0.4/0.6) = 41.8° the step-up makes good under 0.6 m/s, the speed under which the
    ride test counts a ride stuck, and after a second the autopilot hops and the hop throws the rider
    back down the slope (all three planks slide off a 45.9° plane). Below 41.8° a plane shows no stall,
    but a path climbs ground rougher than its slope over 5 m says. On each area's engine ground
    (Terrain3D's triangles on the 2 m grid, either diagonal), by the slope over 5 m on the 1 m DEM as
    `r40_runs.py` reads it, the share of 2 m quads with a triangle past 41.8° under either diagonal, so
    an upper bound on the faces (measured 2026-11-12, with I16's scripts, which weren't kept in the repo,
    like those behind this section's free-climb heights):

    | Slope over 5 m | under 25° | 25–30° | 30–35° | 35–41.8° | 41.8–50° |
    |---|---|---|---|---|---|
    | Baker | 0.2 % | 2.2 % | 9.2 % | 38.0 % | 90.9 % |
    | Stevens | 0.1 % | 1.3 % | 5.7 % | 28.7 % | 92.8 % |
    | Crystal | 0.2 % | 2.4 % | 7.7 % | 29.4 % | 91.4 % |

    A climb straight up crosses a new face every metre or two. Ridden from a standstill on made-up planes
    (the ride review's probe on `test_contracts.gd`'s ground, 2026-11-13), one 2 m face of 45° in a
    27.5–32° plane gets skis and the board past it after 18–28 s, against 6 s up the plane alone, after a
    hop or two that leaves them 4.6–5.5 m off the line; two in a row (4 m) take the skis 57 s and four
    hops, and the board isn't past them in 60 s; one 2 m face of 50° stops all three; and one hop throws
    the snowskate 96–112 m off. With the hop held off, the 4 m of 45° would count 5 s stuck in the ride
    test. On real ground the snowboard couldn't climb I-405's 32° pitch at all, and the rider stalled on
    Cowboy Cliffs' 31° bank (below). A climbing traverse shows no stall: skis and the board climb across
    45° at 5–22° within 1.4 m of the line, where T3 had seen the board slide 18 m off an earlier I-405
    line. No plane binds the factor or the 25°: the test checks the stall they stand for and that 25° is
    under its grade.
  - *A step under 10° is free on any ground,* so a path could gain height across a steep face just
    under it. Skis and the board ride a 5° climb across 45.9° within 0.59 m of the line at their push's
    speed. The snowskate's edges hold 19.3° (`edge_hold` 0.35): it keeps within 0.17 m of a 5° climb
    across 19.3°, and slides 5.3–7.1 m off one across 25°, 10–12 m across 30° and 21.7 m across 37.5°,
    slowing from 3.4 to 0.7 m/s. It gets no cost of its own: the lines are laid once for every plank,
    the gate rides no ski area run on the snowskate, and a plank without steel edges sliding off a steep
    traverse is the snowskate's limit (I17 plans its turns at 0.8 of its hold). Along the lines as built (their points every
    metre on the 1 m DEM smoothed over 3 m), the most any gains on such steps across ground over 25° is
    22 m on Crystal's I-5, in pieces along its 2.6 km, then 13 m on pickhandle ridge and 11 m on I-405;
    at Stevens 6 m (Cowboy Cliffs) and at Baker 5 m (the Legendary Banked Slalom). Across ground over the
    snowskate's 19.3° it is 29 m on I-5 and 16 m on pickhandle ridge, so P's autopilot (`ride.gd`), which
    drives whatever plank the player is on, slides a snowskate off those lines.

  A course the path search built keeps the end the line was drawn with, so where its final climb rises
  over 2 m with a pitch steeper than 25° over 4 m, it ends at the bottom of that climb. Only Cowboy
  Cliffs does: its way round dips 11 m below its end, outside its area, and the rider stalled on the 31°
  bank back up, so it ends 60 m early. 14, 20 and 49 runs, typically moved 4–30 m, all on a fresh path;
  the reroutes climb at most 39 m (I-5), and Cowboy Cliffs 18 m and I-405 12 m (82 m and 69 m before).
  One line has no way round and stays as drawn (Baker's Gunners Bowl).
- **Start.** A course starts where its line first falls down the slope: 0.6 m in the next 6 m, 1 m in
  20 m, within 50° of the fall line, on ground of 6° or more, at most 60 m in. The rule dates from when the rider
  couldn't push off from a standstill across a side slope; it can now, but a skier skates that bit off the unload ramp anyway.
- **Slope.** Steepness over 30 m against the trail-map rating: a green should have under 10 % of its
  length over 25°, a double black a pitch over 35°. Seven runs miss (`runs.json` lists them); they stay.
  Baker's one, Inside Cliff Boundary Run (a double black whose steepest 30 m is 31.6°), came with its
  lidar ground.

### Baker's trail map

Twelve of the 37 runs on Baker's 2025-26 trail map (the PDF's 4200 × 2805 painting, by James Niehues) had no OSM run
by that name. Each was read off the map against OSM's ways and the lane the lidar shows, on 1 m plans of the hillshade,
canopy and 10 m contours. All twelve are on the map now; `verify_report.json` says how each got there, and
`resort_spec.json` gives the reason for each.

| Trail map | On the map as | How |
|---|---|---|
| Mitzi's | Mitzi's Mother | alias |
| Upper Easy Money | Easy Money | alias: the course is OSM's upper way |
| Upper White Salmon | White Salmon | alias: OSM's White Salmon chains the map's Upper White Salmon and White Salmon |
| Blueberry Cat Track | Blueberry | alias; the map's black mark replaces OSM's `intermediate` |
| Honkers Cat Track | Cat Track | alias: the map's only cat track there, though it paints less of it than OSM's 914 m |
| Lower Honkers | Honkers | alias: OSM's way, 140 m beside Chair 4 into its bottom terminal |
| Lower Easy Money | Lower Easy Money | OSM's second Easy Money way, which starts 212 m past the first's end, too far to chain |
| 8 to 5 | 8 to 5 | unnamed OSM way 1150066230, from the top of Chair 8 |
| Bobcat | Bobcat | the first 430 m of OSM's Expresso, to where it crosses under Chair 7; Expresso stays whole as well |
| Holiday | Holiday | traced: top of Chair 4 to the foot of The Canyon, on an open lane no OSM way follows |
| Upper Honkers | Upper Honkers | traced: beside Chair 4 from Holiday to the top of Honkers, the stretch of OSM's Gold Mine the map names |
| Roly Poly | Roly Poly | traced: from the top of Chair 2 to its bottom, on the open lane south of it |

The six that are new become courses marked `traced` in `runs.json`, through the same lane and rideable checks as OSM's
runs. A traced line is the least-cost path within 20 m of the tracing, costing more within 5 m of the canopy so it holds
the lane's middle; the paths sit 4.6 to 9.4 m from the tracings on average and all three are in the open (lane offset 0.0
to 0.2 m). They climb at most 3.3 m. Baker's other 38 lines didn't move, and the new runs add no falls: 44/44 on skis
with 5 falls on 4 runs, and 44/44 on the board with 5 on 3, the same falls as before K2.

### Baker's lifts

Chairs hang from both haul ropes, 2.6 m below, with no collision, as the ropes have none. The resort publishes no chair
spacing, and neither does any source found, so it is worked out: speed × 3600 × 4 seats ÷ capacity per hour. These
figures are the weakest in this section: OSM's tags come from mappers, not from the resort.

| Lift | Capacity (per h) | Speed (m/s) | Spacing (m) | Chairs | Lowest chair over the snow (m) |
|---|---|---|---|---|---|
| Chair 1 | 1200 | 2.17 | 26.0 | 80 | 1.9 |
| Chair 2 | 1500 | 2.29 | 22.0 | 58 | 3.6 |
| Chair 3 | 1400 | 2.0 | 20.6 | 29 | 4.5 |
| Chair 4 | 2000 | 2.0 | 14.4 | 89 | 3.6 |
| Chair 5 | 2000 | 2.41 | 17.4 | 111 | 0.2 |
| Chair 6 | 1800 | 2.34 | 18.7 | 124 | 0.6 |
| Chair 7 | 2010 | 2.0 | 14.3 | 96 | 2.9 |
| Chair 8 | 1800 | 2.16 | 17.3 | 153 | 3.1 |

Capacities are OSM's `aerialway:capacity` ([lift-world.info](https://www.lift-world.info/en/lifts/852/datas.htm) also has
Chair 2's 1500); Chair 4 has none, so it takes [skiresort.com](https://www.skiresort.com/en/ski-resort/mt-baker/ski-lifts/)'s
2000. Speeds are OSM's way length over its `aerialway:duration`. Chair 4 has no duration, and Chair 3's and Chair 7's give
0.7 and 1.1 m/s, which don't fit a fixed-grip quad, so those three take the 2 m/s
[skiresort.com lists for Chair 8](https://www.skiresort.com/en/ski-resort/mt-baker/ski-lifts/l90285/). skiresort.com's own
lengths and capacities disagree with OSM's and the lidar's for several lifts (Chair 3 at 926 m against 295 m), so it is used
only for those gaps. The ropes run straight between tower heads with no sag, and the chairs don't move. Where the ground
bulges mid-span, a chair all but touches the snow (0.2 m on Chair 5, 0.6 m on Chair 6); it has no collider, so no ride meets it.

### Baker's lodges

`r48_lodges.py` models the Heather Meadows and White Salmon day lodges from the flight's first returns, about 17 per m²
on their roofs. The shape is measured; the materials and windows are not.

- **Outline.** Cells 2 m over the ground, in the part that overlaps OSM's footprint, with few split returns. OSM's
  footprints only pick the part: they sit 1.7 and 2.6 m off the roofs the lidar saw (IoU 0.84 and 0.81), so the rideable check
  now keeps runs clear of these outlines too. No line moved.
- **Roof.** Planes by RANSAC: 7 at Heather Meadows (pitches 9.5–62°) and 14 at White Salmon (14–27°), with a median fit
  of 0.04 and 0.05 m. Each corner of a 0.5 m grid takes the plane round it nearest the returns, so the seams stay on their
  lines. A dormer too small for a plane keeps the returns' own height.
- **Walls.** Set 0.6 m in from the eaves and carried up to the roof, so the gables come from the planes.
- **From the photos.** The [White Salmon](https://www.mtbaker.us/the-mountain/day-lodges-food/white-salmon-day-lodge) page's
  photo gives cedar shingle and golden board walls, a stone base, grey metal roofs and green window frames; the
  [Heather Meadows](https://www.mtbaker.us/the-mountain/day-lodges-food/heather-meadows-day-lodge) page's gives taupe walls,
  a darker lower storey, brown shingle roofs and teal trim. Snow lies in patches, more on the shallower pitches, by eye.

`r62_verify_lodges.py` is `64_verify_models.py`'s check on the resort's frame, with its pass of a median |dz| ≤ 0.5 m and
85 % of hits within 2 m. As there, the 1 m grid's failure sends a model on to the full-density returns: the grid takes a cell's
highest return from a window wider than the cell, which reads high on a pitched roof. Both lodges fail the grid and pass on
the returns:

| 4,000 rays | Heather Meadows | White Salmon |
|---|---|---|
| Against the highest first return within 0.35 m: median \|dz\|, within 2 m, p95 | 0.043 m, 97.9 %, 0.38 m ✅ | 0.064 m, 95.2 %, 1.93 m ✅ |
| Against the 1 m surface, 3×3 median | 0.70 m, 90.6 %, 2.19 m (fails on the median) | 0.61 m, 86.7 %, 2.93 m (fails on the median) |
| The block it replaced, against the same returns | 8.30 m, 0 % | 5.56 m, 2 % |

The check runs against the returns the roof was fitted to, so it shows the mesh holds what the lidar saw, not that the
fit would predict new points. Known limits: the flight is from August 2016, so anything added since isn't there; windows
are spaced evenly, as nothing here places them, and the porches' log trusses and stone piers in the White Salmon photo
aren't modelled.

**Dressed (V19).** `lodges.gd` keeps these walls and roofs and lays the winter on them. The roof's grid of 0.5 m left a saw's edge along each eave: its corners move at most 0.42 m to lie in line, with a snow lip,
a board and a soffit. Faces steeper than 56° shed their snow and show the resort's own roofing, by the colour of the board under them. The windows are glazed, and the walls are the city's scanned siding.

### The Legendary Banked Slalom

Mt. Baker has held its snowboard race since 1985, down a natural halfpipe from the top of Chair 5. It is an event in the
picker (`events.json`) with its own course, built by `pipeline/r41_banked_slalom.py` from `resort_spec.json`'s
`banked_slalom` block, which holds each figure below with its source. Sources were read on 2026-11-01.

| Figure | Published | Source | On the map |
|---|---|---|---|
| Where | The Natural Halfpipe; the start is "near the unloading terminal of Chair 5" | [the race's site](https://lbs.mtbaker.us/2274-2/), [Cascadia Daily News](https://www.cascadiadaily.com/2025/feb/04/mt-baker-ski-area-prepares-for-world-famous-snowboard-race/) | Starts 24.9 m from the terminal, where OSM's Natural Halfpipe starts |
| Turns | 23 on the 31st race's course; 15 gates in 1985. The course is set anew each year | [The Snowboarder's Journal](https://www.thesnowboardersjournal.com/exclusive/31st-mt-baker-banked-slalom/), as a search result quoted it: the page answered 429 to every fetch; [Wikipedia](https://en.wikipedia.org/wiki/Mt._Baker_Legendary_Banked_Slalom) | 23, a gate at each |
| Length | "500-foot" (152 m) | Wikipedia, of 1985; the [Seattle Times in 2024](https://www.spokesman.com/stories/2024/feb/05/36th-legendary-mt-baker-snowboarding-competition-c/) | **616 m, 4.0 times it: no match** |
| Vertical | None found | | 153.7 m, 0.9 % over the 500 ft read as the fall |
| Finish | None found; "continue down east side of course" | the race's site | On the open fan below the gully's walls, set by that fall |
| Runs | "Finalists take 2 runs. The FASTEST time of the two runs is used to determine final placing." | [the race's rules](https://lbs.mtbaker.us/racers/race-rules/), and the same in the [2025 press](https://www.cascadiadaily.com/2025/feb/09/riders-young-and-old-shine-at-mt-bakers-world-famous-snowboard-race/) | The same |
| Gates | "Missing any gate" is a disqualification | the race's rules | The same, within 5 m of the line either side, the banks' own width (a game value) |
| A run's time | 1:09.19 and 1:14.41, the 2025 Pro winners; "around 90 seconds" | [the race's results](https://lbs.mtbaker.us/results), the Seattle Times | 1:05.40 on the board and 1:04.87 on skis, under the autopilot |

**The 500 feet.** It is the only length published, and it can't be the course's. 152 m in the winner's 69.19 s is 2.2 m/s,
walking pace, on ground falling 14°. On the lidar, the gully's walls alone run some 340 m, and OSM's Natural Halfpipe, which
stops above the fan, is 436 m long and falls 137 m. So the figure is read as the course's fall. That is a reading, not a
published figure, and it fixes the finish, so the fall can't check itself: only a published length or finish could, and
none was found. The first of the task's boxes stays open for the owner. The ground only allows the finish: the walls stop
about 130 m above it along the floor, and the fan stays open to a steeper pitch just below it. Sources disagree on the
place too: the race's own pages and the 2025 press say Chair 5 and the
Natural Halfpipe, the [Mount Baker Experience](https://www.mountbakerexperience.com/stories/30-years-of-the-legendary-banked-slalom,339)
says the gully on the White Salmon run, and legendarybankedslalom.com, which isn't the organiser's, gives other rules ("Two
runs to qualify, one run to win"). The course follows the organiser.

**The course.**
- **Axis.** The gully's floor on the 1 m ground, by least-cost path: 533 m from the start to where the ground has fallen
  152.4 m. OSM's line runs along the west side of the trough, up to some 20 m from its floor.
- **Line.** 23 apexes, 22 m apart along the axis, swing to alternate sides by 4 to 7 m: 7 m unless the ground rises 3.5 m
  first. The line is 616 m long and its turns have a median radius of 17.0 m (the tightest 9.2 m). It falls 14.0° on average.
- **Bed.** Lidar flown in August sees the gully bare, with rock and a creek in it, so the race rides a bed of snow over the
  ground: always falling, smoothed, and a median 0.37 m over it (95th percentile 2.56 m, most 3.77 m). These are design
  values. No source gives the snow's depth in the gully.
- **Banks.** tan(bank) = v²/gR, as the Built features' berms, for 8.9 m/s, this line's mean in the winner's time, up to 35°:
  they reach 34.9°. One ribbon 10 m wide carries all 23, swept by `scripts/features.gd` as `res://resorts/baker/features.scn`.
  The line rides 1.5 m up the bank from where it meets the bed.
- **Only for the race.** The banks are dug for race week, so they stand only while the course is ridden
  (`Features.set_course`). Every other run rides the map as before. Five trees within 5 m of the line are gone for all runs.

**The event.** The menu has a button for the snowboard, the default, and one for skis, and the career file keeps each one's
best time and medal apart. Either way the picker's rider comes back when the event ends. A run that misses a gate shows it
on the HUD and doesn't count, there or as a timed run. Medals go by the real race's times: gold 1:09.19, silver 1:14.41,
bronze 1:30.

| Rider | Time | Mean speed | Top speed | Off the line | Hits | Falls | Hardest landing |
|---|---|---|---|---|---|---|---|
| Snowboard | 65.47 s | 9.4 m/s | 13.4 m/s | 2.6 m | 0 | 0 | 0.4 m EFH |
| Skis | 64.52 s | 9.6 m/s | 13.3 m/s | 2.5 m | 0 | 0 | 0.4 m EFH |

Baker's other 44 runs ride exactly as before on each rider, by time, top speed, offset, hits and falls, with the race's
trees gone (`test_runs.gd`, before and after). `game/tools/test_banked_slalom.gd` (in `tools/validate.sh`, about 20 s) checks the
gates, the fall, the banks going up and down, both riders' events end to end with their bests read back after a restart, and
a missed gate.

Known limits:

- **The course's length has no published figure that fits,** and its fall and finish rest on the reading above. A measured
  figure from the resort would settle both.
- **Under the winner's time.** The autopilot's 64.9–65.4 s beats the 2025 winner's 69 s, so it takes gold. A likely part of why:
  this rider's edges hold on any slope (Built features: berms are shape, not grip), so a bank doesn't help a turn here and
  nothing is lost to it. The times are the real race's, not balanced for the game.
- **Banks to 35°.** Real ones run steeper: [one report](http://snowboardsecrets.com/Articles/mtbaker.htm) has turns
  "chiseled by shovels and sidecuts into near vertical waves of snow".
- **Finals only.** The real race qualifies about the top quarter of each category on Friday and Saturday, and runs a field.
  Here one rider rides the finals' two runs, with no places.
- **One course.** The real one is set anew each year; this is one layout, spaced evenly.
- **No frame has been seen.** Nobody has looked at the banks, the gates or the board in the gully: pictures need a display.
  Ride it from Baker's menu.

### Events at Stevens and Crystal

`docs/GAME_LOOP.md` gives each ski area its events (Ten hours), and these four are in the picker (`events.json`). All the
figures are on the ground the game rides now, from `pipeline/game_loop_courses.py --events`; GAME_LOOP's were measured before
K4 and K5 moved it.

| Event | Course | Length | Drop | Mean | Steepest 100 m | Climb | GAME_LOOP's figures |
|---|---|---|---|---|---|---|---|
| Brennan's Trail cross | The whole run | 1183 m | 224.8 m | 10.8° | 18.7° | 1.2 m | 1179 m, 225 m, 10.8° |
| Queens cross | Its first 1296 m of 1851 m | 1296 m | 227.7 m | 10.0° | 18.5° | 4.2 m | 1296 m, 228 m, 10.0° |
| The Exterminator | The whole run | 1093 m | 552.1 m | 26.8° | 37.4° | 0.4 m | 1098 m, 553 m |

**The crosses.** Both sit inside FIS Level A (ICR 5102.1.1: 800–1300 m, 100–250 m, 7–11°) and ride Admiral Way's format, with
medals by place in the big final (Events, heats and medals). A ski area's Terrain3D gives a heat its ground as Seattle's does:
253 heightmaps under Brennan's Trail and 261 under Queens' stretch. At Stevens, by 385 rays within 40 m of the rider, the strip
lies 0.000 m from Terrain3D's own collision, and by rays every 100 m along the line, past the camera's reach, 0.000 m from the
terrain's heights. The field is X1's 15 rivals (Ghosts and rivals), and the test's rider is `test_events.gd`'s: the autopilot on the best line at the most a rival can reach, on seed 1, since a plain autopilot goes out in its quarterfinal. With no wall hit and no fall in any stage of the rider's:

| Course, rider | Its qualification | The field's | The bracket |
|---|---|---|---|
| Brennan's Trail, skis | 65.4 s | 68.1–79.1 s | Seeded 1st; 1st in its quarterfinal, semifinal and big final: gold |
| Queens, skis | 64.2 s | 66.3–77.1 s | Seeded 1st; 1st in its quarterfinal, semifinal and big final: gold |
| Queens, board | 72.1 s | 65.6–77.1 s | Seeded 10th; 3rd in its quarterfinal and out: 10th, no medal |

Measured on I20's branch (2026-12-21). From I18, whose lips the rivals read too, to I20, Brennan's was 65.8 s in a field of 68.7–79.8 s, with
the same bracket; Queens on skis 64.6 s, knocked down to 3rd in its semifinal and 1st in the small final, 5th and no medal;
and on the board 72.2 s, with the same bracket, both in a field of 66.6–77.6 s. Before I18, on `main` with I21
(2026-12-14), Brennan's was 67.0 s in a field of 69.3–80.0 s, with the same bracket; Queens on skis 64.7 s, 1st in each
round and gold, and on the board 72.3 s, seeded and placed 9th, in a field of 66.9–78.2 s, with no fall. Before I21 Queens' qualifications were 65.1 s on skis and 72.6 s on the board,
in a field of 67.3–78.5 s, with the same brackets; Brennan's is the same to the tenth. The table's earlier figures, from
2026-11-03 (Brennan's 70.5 s and silver, Queens on skis knocked down to 5th), no longer ride on `main`.

**The Exterminator.** Format `timed`: one run against the clock, with the poles, checkpoints and resets of any run. Its medal
limits are the autopilot's on skis, as the biathlon's are: it rode this in 94.9 s when they were set, and the limits are that time
at the biathlon's ratios of limit to clean run (395, 430 and 480 s on 380 s), to the second: gold 99 s, silver 107 s, bronze
120 s. Since I20 put the air's drag in its plan it rides 92.9 s on skis and 93.6 s on the board, both
gold, and the limits stand 2.5 % over the skis' (96.3 and 97.1 s since I18 read its lips only where the rider leaves the snow, 95.7 and 96.3 s since I21 read no turn past a line's end, 95.8 and 96.4 s since I14 planned its cap at every step,
and 95.7 s on skis before that). If the skis' time moves more than 3 % from the limits, `test_resort_events.gd` fails and prints the
times to set. The career file keeps one best and one medal, whichever rider rode it, and an event's time doesn't count as the
timed run's best.

**The freeride.** GAME_LOOP's rule is the steeper face on lidar ground: "Crystal Peak's face once its ground is lidar, Bear Pits
until then". The face is the 1 m ground within 100 m of each run's line:

| Face | Area | Vertical | Median slope | 90th percentile | Over 45° | Over 50° | Ground |
|---|---|---|---|---|---|---|---|
| Crystal peak face | 12.2 ha | 448 m | 35.4° | 45.9° | 11 % | 7 % | 92 % the 1/3″ DEM, 8 % filled from the edges, no lidar |
| Bear Pits | 9.7 ha | 351 m | 34.4° | 47.4° | 14 % | 7 % | All lidar |

K4 put Crystal on its point cloud, but not this face: all of its line lies on the 1/3″ DEM, past both flights (Crystal's point
cloud), so the rule still takes Bear Pits. The start gate stands at the top of the line and the finish arch at its lowest point,
480 m along it and 312 m lower, 3 m before its end, where a run would finish. Under the autopilot it goes through the arch in
41.9 s on skis and 42.0 s on the board, with no fall, since I20 (43.2 s on both since I18; 47.7 and 47.8 s before it, and 47.9 and 48.0 s before I21, each
falling once on a lip at 157 m, about 4.3 m EFH). R4's clearing took out the
conifer behind the fall both used to take at 97 m. Neither is put back on a line, and neither strays over 2.0 m from it (3.5 m before I18). It medals on the judges' scale, as Cowboy Cliffs does: 80, 65 and 50, where the autopilot, which does no tricks, scores 72.75 and 72.50, silver (45.50 and 45.25 before it, with its fall), by a panel the test doesn't seed. Moved 100 m across the face, the rider rides on, 88 m
from the line 3 s later.

`game/tools/test_resort_events.gd` (in `tools/validate.sh`) rides all of this in 83 s at a load of 5.

Known limits:

- **Rivals ride skis, and this cross is ridden on them.** The test pins skis on Brennan's Trail, where the board has no result to hold anything to, since X1's rivals ride skis whatever the rider picked. On Queens the board goes out in its quarterfinal.
- **These crosses are all the riding rivals have had at a ski area.** Each is one bracket on one seed.
- **No built features.** Both crosses are the runs' own snow, with none of the berms, rollers or jumps J1 built on Admiral Way, and
  neither run's width has been measured against FIS's 20 m track.
- **The others ride through trees,** as on Admiral Way (Events, heats and medals): trunks stream round the rider only.
- **Crystal Peak's face stays out** until a flight that covers it is read. `game_loop_courses.py --events` then picks it by the same rule.
- **No frame has been seen.** Nobody has looked at the arch or the gate on Bear Pits, or at a heat on either run: pictures need a
  display. Ride them from each map's menu.

### Baker's point cloud

Baker is built from the Western North 2016 QL1 flight's own returns, as Stevens is from its flight's.
Where a copy could be downloaded, tried on 2026-10-23 (UTC):

| Source | Request | Answer |
|---|---|---|
| USGS Entwine bucket `usgs-lidar-public` (S3) | `USGS_LPC_WA_Western_North_2016_LAS_2018/ept.json`, 22:09 | HTTP 404. The project is an Entwine 2.0 subset build that stopped partway: 87 subset files up to `ept-113.json` of 1024, never merged into an `ept.json`. Baker's AOI is subsets 899–911, whose `ept-<n>.json` and hierarchy roots are HTTP 404 too (22:16) |
| | `USGS_LPC_WA_MtBaker_2015_LAS_2017/ept.json`, 22:09 | HTTP 200, 23.8 G points, and `readers.ept` finds none in Baker's AOI (22:17): that flight is the volcano, to the south |
| | the bounds of all 38 WA projects in the bucket, 22:19 | only WA_CentralWildfire_1_D22's box reaches Baker, with no points there |
| OpenTopography (no API key) | `portal.opentopography.org/API/otCatalog?productFormat=PointCloud` over the ski area, 22:24 | HTTP 200: only the Mt Baker 2015 flight above |
| USGS staged products on S3 (`prd-tnm`) | `StagedProducts/Elevation/LPC/Projects/WA_Western_WA_QL1_LiDAR_2016_B16/WA_Western_North_2016/`, 22:19 | the flight's tile index (`WA_Western_North_2016.vpc`: 7,147 tiles, 44 over Baker's AOI) and its download list; the LAZ files themselves are HTTP 404 there |
| USGS rockyweb | the same path under `rockyweb.usgs.gov/vdelivery/Datasets/Staged/Elevation/LPC/Projects/`, 22:21 | HEAD 200. GET HTTP 429, "a temporary error due to queuing requirements … please re-try your request"; asked again 20 s later, 200. Each connection gets 90–106 KiB/s, and most new requests are answered 429 once or twice first |
| Microsoft Planetary Computer | `3dep-lidar-copc` STAC search, 22:26 | the same 44 tiles as COPC, which could be streamed like EPT; the blobs answer HTTP 409 (public access not permitted) without a SAS token from its token service |
| | with the owner's approval, its anonymous token service (`/api/sas/v1/token/3dep-lidar-copc`, no account), 2026-10-24 05:44 | HTTP 200, a token valid for 45 minutes; with it every blob answers 200: 44 tiles, 1.37 G points, 8.90 GB. Used |
| WA DNR lidar portal | `lidarportal.dnr.wa.gov`, 22:37 | HTTP 200 (403 when the maps were first built); not needed |

The first build downloaded the tiles from rockyweb, four connections at a time, waiting out the 429s,
resuming cut-off transfers with a Range request and logging every attempt (`work/laz_fetch.jsonl`): the
35 tiles within 600 m of a run or lift, 1.03 G points, 6.13 GB, in 5 h (77 requests: 34 answered 429, 8
transfers were cut short and resumed). Past them the ground was USGS's 1 m DEM of the flight and the
trees the canopy map.

Now `r20_lidar.py` streams all 44 from Planetary Computer: a STAC search lists them
(`raw/copc_index.json`), a token from the token service signs each read (fetched at run time, refreshed
before it expires, kept in memory and in the tile subprocesses' environment, never written down), and
each 1 km tile reads only the octree nodes inside its box (`readers.copc` over HTTPS, eight requests at
a time, three tiles at once; no local copy). A connection to the blobs gets about 4.4 MB/s, 16 together
24 MB/s. From an empty `raw/`, `r20_lidar.py baker` took 24.9 min (2026-10-24, 05:44–06:09 UTC): 22.9
min to stream and grid 664 M returns, then 2 min to check and fill. Two of the 42 tiles hung on
connections the network had closed and were read again after the per-tile limit (600 s then, 300 s
now). With `--rockyweb`, or when Planetary Computer doesn't answer, it downloads the 35 LAZ tiles from
rockyweb as before; that path grids a tile bit for bit as the first build did.

Every tile was flown on 2016-08-19, snow-free; the classes are 1, 2, 7 (low noise), 9 (water), 10
(ground near breaklines) and, in one tile, 17 (a bridge deck). Each 1 km tile is gridded from every
return in the tiles it overlaps, with Stevens' writers.

The COPC files are USGS's 2018 re-delivery of the same returns (`USGS_LPC_WA_Western_North_2016_LAS_2018`),
in NAD83 / UTM 10N and NAVD88 metres where the LAZ tiles are NAD83(HARN) / Washington South and NAVD88
in US survey feet. `r20_copc_check.py` matched four tiles return by return, by pulse (GPS time, return
number and count, scan channel, flight line), with the LAZ points converted as `r20` converts them
(`work/copc_vs_laz.json`):

| Tile | LAZ returns | COPC returns | Matched | Furthest apart (x, y, z) | Only in the LAZ |
|---|---|---|---|---|---|
| G5116 | 15,482,218 | 15,482,218 | 15,482,216 | 3.0, 3.1, 2.7 mm | 2 (two COPC returns share one pulse's key) |
| G6208 | 31,880,181 | 31,787,116 | 31,787,116 | 2.3, 2.5, 1.8 mm | 93,065 |
| G6201 | 33,834,366 | 33,798,791 | 33,798,789 | 2.3, 2.2, 2.0 mm | 35,577 |
| G6202 | 39,896,199 | 39,851,282 | 39,851,280 | 2.4, 2.5, 2.4 mm | 44,919 |

Every matched return has the same class, intensity and flags (withheld, overlap). The COPC headers'
bounds are the LAZ points' converted, to the centimetre (G5116 and G6208; G6208's southern edge lies
1.06 m further north in the COPC, where its missing returns are). The COPC's label says NAD83
(EPSG:26910), but its numbers are the LAZ points converted on their own NAD83(HARN) to 3 mm, so `r20`
takes them as they are: reprojected from their label to EPSG:3740, every point would move 1.11 m east
and 0.63 m south (PROJ's NAD83 → NAD83(HARN) grid). Four of the 44 COPC tiles lack 0.1–0.3 % of
their returns (G5101, G6201, G6202, G6208: 49k, 36k, 45k and 93k, by the STAC point counts and the
matching). They are whole pulses, mostly single returns, in runs of up to 1,152 consecutive returns, and
their ground returns lie on the ground the others give (median 0.0–3 mm from it): good returns the 2018
delivery left out. In G6208 they leave a 4,151 m² hole in the ground returns at the tile's southern
edge, which USGS's 1 m DEM of the flight fills.

Gridded from the COPC copies of the first build's 35 tiles, the ground matches the rockyweb grids within
1 cm in 98.6 % of 30.7 M cells (median 0.1 mm, p99 1.4 cm) and the surface in 99.3 %. The cells with
ground on one side only (6,968) lie 99.4 % inside the boxes that hold the missing pulses, as do 2,252 of
the 3,057 ground cells that differ by over 1 m. The rest come from the millimetres: a return within 3 mm
of a cell edge changes cells, which can move a cell's highest return or the returns inside the IDW's
radius. Rounding the LAZ points to 1 cm changes 0.7 % of one tile's ground cells by over 1 cm (up to
2.3 m) and 0.5 % of its surface (up to 26 m); the COPC changes 1.0 % and 0.6 % of the same tile. The ground
cells that move over 10 cm lie on slopes over 50° five times as often as the map's cells do (36 % against
7.6 %), where the IDW's neighbours are metres apart in height.

The datum matters. PROJ's NAD83(HARN) → WGS 84 path goes through the HARN grid and moves the points
1.11 m west and 0.63 m north, which put the first test tile 1.3 m north-west of USGS's DEM of the same
flight (MAD 0.75 m on Shuksan's west face). On their own datum the points sit on that DEM: best shift
(0, 0) in a ±1.5 m search. The DEM is NAD83 read as WGS 84, as the rest of the map is (`config.py`), so
Baker's frame hasn't moved and the OSM runs and lifts sit where they did.

With all 44 tiles, ground from returns covers 84.6 % of the map (73.1 % from the first build's 35) and
99.62 % of the flight's footprint. Of the 133,849 cells in the footprint without a ground return, 95,006
are lakes in OSM (water returns nothing) and the rest lie in 1,374 small gaps, the largest G6208's hole;
USGS's 1 m DEM of the flight fills them (0.6 % of the map). Over the 35.5 M cells where both have
ground, the ground matches that DEM to a median −0.002 m, MAD 0.07 m and p95 0.73 m (first build: −0.002,
0.06 and 0.72 m over 30.7 M).

The trees, over the 35.5 km² with first returns, against the trees the same detector finds in the canopy
map they replace (`trees_check.json`; the lidar's after the rock faces are taken out, see below):

| | Lidar (CHM) | Canopy map |
|---|---|---|
| Trees | 192,349 | 61,044 |
| Height, median / p95 | 24.0 / 48.8 m | 19.9 / 38.4 m |
| Cover over 2 m | 63.1 % | 47.7 % |
| At the lidar's tree tops: the map's tallest within 3 m | | a median 6.9 m lower; under 2 m at 8.8 % |

The map's smoother canopy merges neighbouring crowns, so it finds under a third as many trees and only
7.1 % of the lidar's tops have one of its tops within 3 m. The first build's 30.7 km² gave 161,599
against 46,634, medians 19.1 and 17.9 m and 14.3 % under 2 m; the 4.9 km² the nine tiles add hold 39k
trees, median 35.0 m, on ground a median 1,140 m high: the forested slopes round the ski area. The whole
map now has 202k trees (211k before the rock faces came out, 186k with 35 tiles, 71k from the canopy map
before that), median 23.3 m. Their heights fall with the ground: a median 31.2 m (p95 52.7 m) between
700 and 1000 m, 26.8 m at 1000–1300 m, 13.2 m at 1300–1600 m and 10.3 m above 1600 m, valley old growth
giving way to subalpine parkland.

### Rock faces among Baker's trees

Neither flight has a vegetation class, so on a cliff the returns off the rock stay unclassified (class
1) and the detector finds "trees" where the rock stands over the ground gridded from the class-2 returns.
On the 44-tile build, 8.7 % of Baker's trees stood on ground steeper than 55° (5 m slope), which is
4.1 % of its map. `r31_rock_faces.py` measured what tells them apart on a sample labelled by eye, and
`r30_trees.py` now takes out the tops the best measure calls rock.

NAIP came from Planetary Computer's `naip` collection, through the same token service: its STAC search
over Baker's AOI (2026-10-24, 06:45 UTC) lists 32 quarter-quads, 2011–2017 at 1 m and 2019 (two of
them) and 2023 at 0.6 m; the 2023 mosaic over the AOI is 331 MB and took 83 s. The crops of other years
are read from the blobs as they are drawn.

**The sample.** 180 tree tops drawn at random from the lidar trees on ground over 50° and 50 on ground
under 30° as a control, shuffled together (seed 20261024), each labelled tree, rock or unsure from its
NAIP crops: 2023 (21 September, 0.6 m) in natural colour and colour infrared and 2013 (31 August and 10
September, 1 m) in colour infrared, 40 m across with the top ringed at 3 m, each stretched to its own
1st–99th percentile so a north face's shadow shows (`work/rock_crops/`, 20 sheets). In a stretched
infrared crop, shaded vegetation reads dark red and shaded rock dark teal; a top in shadow that shows
neither is unsure. NAIP lines up with the lidar canopy: the best shift of its NDVI is 1 m west and 1 m
north (correlation 0.421, 0.419 unshifted). Steep: 105 trees, 46 rock, 29 unsure (151 labelled); gentle:
49 trees, 1 unsure. The locations, labels and measurements are in `data/resorts/baker/work/rock_sample.json`,
the labels as written in `rock_labels.txt`.

**The ideas, measured at the 151 labelled steep tops** (`work/rock_eval.json`): each one's median at
trees and at rock, and the rule that takes out the most rock with 90 % of what it takes out rock, with
5-fold cross-validated precision and recall of choosing that threshold.

| Measure | Trees | Rock | Best rule at 90 % precision (cross-validated) |
|---|---|---|---|
| First returns within 2 m with more returns behind them | 0.61 | 0.12 | under 0.21: precision 0.93, recall 0.85 (0.93, 0.85) |
| Returns per first return within 3 m | 1.90 | 1.12 | under 1.22: 0.91, 0.87 (0.88, 0.80) |
| NAIP 2023 NDVI, highest within 3 m | 0.38 | 0.08 | under 0.13: 0.97, 0.65 (0.91, 0.63) |
| NAIP NDVI, mean within 1.5 m | 0.27 | 0.02 | under 0.04: 0.91, 0.70 (0.86, 0.52) |
| First returns within 3 m: spread off their best plane | 0.90 m | 0.57 m | under 0.40 m: 0.90, 0.20 (0.77, 0.22) |
| The canopy map's tallest within 3 m | 10 m | 0 m | none reaches 90 % |
| The surface at the top over the highest 2–4 m away | −2.0 m | −4.6 m | none |
| The top over a plane through the first returns 2–5 m away | 10.5 m | 4.9 m | none |
| Ground returns within 3 m | 37 | 74 | none |
| The lowest return within 1.5 m, over the ground | −0.01 m | −0.31 m | none |
| First-return intensity within 1.5 m | 23,108 | 20,065 | none |

Rock stops the pulse; a crown lets part of it through to the branches and ground under it. That is the
measure, and it needs nothing but the flight. The ground under the rock tops is not missing: they have
twice the ground returns within 3 m that trees have, and half their returns within 2 m of the ground.
Their false heights (median 8.8 m, on slopes of median 64°) fit faces steeper than a 1 m cell holds: a
cell at a face's upper edge takes its highest return off the rock and its ground from the returns at the
face's foot and top. A ground that followed those faces would raise them by that much under the riders,
so the fix is on the trees.

**The rule** (`r30_trees.py`): a top is rock where under 0.2 of the first returns within 2 m of it have
more returns behind them (at least 10 first returns; the 1 m counts are `out/first_returns_1m.tif`). On
the labelled sample it takes out 39 steep tops, 36 of them rock: **92 % of what it removes is rock, and it
removes 78 % of the rock** (36 of 46). It takes out none of the 49 trees on gentle ground, and 12 of the
29 unsure tops. Over the whole map it takes out 8,396 of 210,802 tops:

| Ground under the top | Trees before | After | Removed |
|---|---|---|---|
| Under 40° | 155,871 | 154,920 | 0.61 % |
| 40–50° | 28,595 | 27,918 | 2.4 % |
| 50–55° | 8,001 | 7,109 | 11 % |
| Over 55° | 18,335 | 12,459 | 32 % |

**Baker's share of trees on ground over 55° goes from 8.7 % to 6.2 %, against 4.1 % of its map.** Where
it took tops out, the canopy map has nothing over 2 m within 3 m at 83–87 % of them (at 6–23 % of the
trees kept, by slope) and NAIP's NDVI is a median 0.11–0.18 (0.34–0.45 at the trees kept), on gentle
ground as on steep. 48 of the tops it took out, drawn at random and looked at the same way (not blind:
every crop was a removed top; `work/rock_audit.json`), are 35 rock, 2 trees and 11 unsure.

At Stevens the same share is not rock. Its 2022 flight's returns would lose 1,358 of 212,096 trees, 1,200
of them on ground under 40°, and 48 of the 1,356 it took out of K6's first build (212,092 trees), drawn
at random, are 11 rock (talus, roads, roofs), 35 vegetation (mostly dense leafy canopy, which stops the
pulse as rock does) and 2 unsure (NAIP 2015, 6 July and 7 August; four of Stevens' six 2023 quarter-quads
were flown on 29 October, under snow). So the rule is on for Baker only (`ROCK_SHARE`), and Stevens'
trees are as they were: 1.4 % of them on the 1.1 % of its map over 55°.

### Stevens' ground and its DEM

Stevens' streamed returns sat 1.15 m east and 0.60 m south of USGS's 1 m DEM of the same flight in every one of
the 24 tiles of 1 km where both have ground (best shift in a ±2 m search in 0.05 m steps; MAD 0.17–0.56 m as it
was, 0.04–0.09 m shifted). The DEM had moved, not the returns. Checked on 2026-10-24 (UTC):

| Check | Answer |
|---|---|
| The Entwine build: each source tile's record in `WA_CentralWildfire_1_D22/ept-sources/` | its pipeline is `readers.las`, then `filters.reprojection` to EPSG:3857 from the tiles' own CRS, NAD83(HARN) / Washington North (ftUS) with `TOWGS84[0,0,0,0,0,0,0]`. The recorded EPSG:3857 bounds of tile 58402610 match its box carried with no datum shift to 0.00 m; NAD83(HARN) → WGS 84 by EPSG:1901 would put them 1.10 m off. The returns are on the flight's own NAD83(HARN) |
| The vendor's DEM that the 1 m DEM was made from (USGS OPR, `WA_CentralWildfire_1_D22.vrt`, EPSG:2926 with NAVD88 ftUS), carried to UTM 10N on its own datum, on three tiles | the returns sit on it: best shift (−0.05…0, +0.05…+0.10) m, MAD 0.04–0.10 m. The 1 m DEM sits at (−1.10, +0.60) m from it and matches it to a MAD of 0.011–0.015 m once shifted: a resampled copy, displaced |
| The neighbouring flights' 1 m DEMs, where they overlap | the returns sit on King County 2021's at (−0.15, +0.05) m and on Eastern Cascades 2019's at (+0.05, +0.05) m, and those two on each other at (−0.05, 0) m. Eastern Cascades 2019's sits at (+1.10, −0.65) m from the D22 DEM |
| PROJ 9.9 from EPSG:2926 to the 1 m DEMs' NAD83 / UTM 10N (EPSG:26910), without NOAA's NADCON5 HARN grid | its default operation goes through WGS 84: NAD83(HARN) → WGS 84 by EPSG:1901 ("NAD83(HARN) to WGS 84 (3)", a 7-parameter Helmert), then WGS 84 → NAD83 as a null (EPSG:1188). At Stevens that moves a point 1.115 m west and 0.620 m north: the displacement measured |

So USGS's 1 m DEM of this flight carries EPSG:1901. `r20_lidar.py` reads its tiles back through the inverse:
their coordinates are taken as WGS 84 and carried to NAD83(HARN) by the inverse of EPSG:1901 (`UNDO_EPSG1901`, a
PROJ pipeline, which returns a point PROJ moved to within 0.1 mm). Moving the returns onto the DEM instead would
have put them 1.27 m off the King County 2021 and Eastern Cascades 2019 DEMs, which give 48 % of the map's ground,
and off the frame Baker and Seattle use. Over the 20.6 M cells where the returns and the flight's DEM both have
ground, and on three tiles of 1 km:

| | DEM as published | DEM on its frame |
|---|---|---|
| Best shift, whole overlap | (+1.15, −0.60) m | (−0.05, −0.05) m |
| Median / MAD / p95 of the difference | 0.049 / 0.423 / 1.196 m | −0.004 / 0.074 / 0.476 m |
| Tile 643000 5289000: best shift; median, MAD | (+1.15, −0.60); −0.346, 0.262 m | (−0.05, +0.05); −0.001, 0.044 m |
| Tile 645000 5290000 | (+1.15, −0.60); 0.288, 0.212 m | (−0.10, −0.10); −0.004, 0.052 m |
| Tile 646000 5288000 | (+1.15, −0.60); −0.549, 0.318 m | (+0.10, +0.10); −0.006, 0.103 m |

Where the ground switches from returns to a DEM (gaps under the densest canopy, and the flight's edge at the
county line), the returns' cells are IDW reaching up to 4 m from the nearest ground return, and their own error
outweighs the frame. At the 15,464 cells along the switch the step to the DEM was a median 0.150 m, MAD 0.99 m
and p95 3.87 m, and stays so with the DEM on its frame alone; 7–12 m inside the returns the difference falls from
a MAD of 0.21 m to 0.08 m with it (on ground over 25°, from 0.70 m to 0.23 m). So the returns' ground now blends
into the DEM over the 5 m next to a gap (`FEATHER_M`), and the step along the switch is a median 0.015 m, MAD
0.10 m, p95 0.39 m. `lidar.json` reports the best shift and both steps for every map built from returns.

The map's ground changed on 0.22 % of its cells (median 0.25 m, p95 2.1 m). The trees stand on the first returns
over that ground, now on one frame: 212,096 (212,092 before), median 24.7 m, p95 41.3 m. Every Stevens run rode,
75/75, with 3 falls on 2 runs (with K4's fill and reroute, below, none).

On the first build's 35 tiles Baker's ground needed no frame change (best shift (0, 0) m against its
flight's 1 m DEM), but the blend applies to every map built from returns. Along the 36,859 cells where
Baker's ground switches to that DEM, the step goes from a MAD of 1.92 m to 0.19 m. Its ground changed on
0.70 % of its cells (median 0.40 m, p95 3.0 m), it had 186,094 trees (186,036 before), and it rode 38/38
with 6 falls on 4 runs (7 before). On all 44 tiles the step goes from a MAD of 1.89 m to 0.19 m along
29,625 cells.

Seattle's ground isn't affected. King County 2021's tiles are NAD83(2011) / Washington North (ftUS), which needs
no datum step, and its Entwine build carried them with no shift (bounds to 0.00 m). The city's streamed ground sits
on USGS's 1 m DEM of that flight: on four tiles of 1 km (Wallingford, Capitol Hill, Beacon Hill, Lake City) the
best shift is within 0.15 m of (0, 0) and the MAD at (0, 0) 0.023–0.032 m. OSM's buildings sit a median 0.68 m
from the lidar's (Verification), a smaller offset of another kind.

### Crystal's point cloud

Crystal is built from Pierce County's flight of 2010-10-19..21, the newest snow-free one over the ski area that
downloads. Where a copy could be downloaded, tried on 2026-10-24 (UTC):

| Source | Request | Answer |
|---|---|---|
| WA DNR lidar portal | `lidarportal.dnr.wa.gov`, 04:46 | HTTP 200, and its project list (`project`, 347 projects) and area query (`query`, a POSTed polygon) answer 200 |
| | `query` over the AOI and over the runs, 04:46–04:47 | five point clouds: Pierce County 2026 (158 files, 21.7 GB over the AOI), White Watershed WALI 2022 (238 files, 18.7 GB), Rainier WALI 2022 (140 files, 12.7 GB), East Cascades South 2020 (32 files, 5.5 GB) and Pierce 2011 (58 files, 2.2 GB). At four spots in the ski area: Pierce 2011, White Watershed WALI 2022 and Pierce County 2026; East Cascades South 2020 at the south-west one only |
| | `download?ids=1685` and the area form `download?geojson=…&ids=…`, 04:47–04:48 | HTTP 403 with an empty body from its AWS load balancer, for a 6 MB metadata file as for the rest. The portal's ArcGIS services are hillshade map images, not heights |
| USGS TNM Access API | `api/v1/products`, dataset "Lidar Point Cloud (LPC)", the runs' box, 04:48 | HTTP 200, 107 items: `legacy/ARRA_WA_PIERCECO_2010` (50), `legacy/WA_MOUNTRANIER_2007_2008` (32), `WA_EasternCascades_5_2019` (25) |
| USGS staged products on S3 (`prd-tnm`) | `LPC/Projects/legacy/ARRA_WA_PIERCECO_2010/ARRA_WA_PIERCECO_2010.vpc`, 04:52 | the project's 1,123 files with their boxes: the 45 over the runs are flight lines of 2010-10-19..21, each about 1.4 × 25 km north–south and 25–39 M points. The LAZ files are HTTP 404 there |
| USGS rockyweb | the same files under `rockyweb.usgs.gov/vdelivery/Datasets/Staged/Elevation/LPC/Projects/legacy/`, 04:53 | HTTP 206 to Range requests, most small ones answered 429 once or twice first. Each line is one LAZ (LAS 1.2, point format 1, NAD83 / UTM 10N with NAVD88 metres, Leica's post-processor 2010), every return class 1: the returns as flown, before Watershed Sciences classified ground. The 45 are 8.0 GB (TNM lists 21.8 GB) |
| USGS Entwine bucket `usgs-lidar-public` | the bounds of all 38 WA projects, 06:08 | two boxes reach the runs: `WA_EasternCascades_5_2019` (the valley at the map's east and south edges, as its DEM) and `WA_CentralWildfire_2_D22`, which has no points at six spots in the ski area and no 1 m DEM tiles there |
| OpenTopography (no API key) | `otCatalog?productFormat=PointCloud` over the runs, 04:51 | HTTP 200: WA EasternCascades 5 2019 only |
| NOAA Digital Coast | Data Access Viewer `api/v1/search/missions` over the runs, 04:52 | HTTP 200: 2019–2020 USGS Lidar: Eastern Cascades only, 10.9 km² of the runs' 36 km² box |
| Microsoft Planetary Computer | `3dep-lidar-copc` STAC search, 2026-10-24 04:40 | nothing over Crystal |

The two newer flights over the ski area, White Watershed WALI 2022 and Pierce County 2026, are only on the DNR
portal, whose downloads answer 403. Pierce County's flight is on USGS's server as raw flight lines. Its metadata
(`metadata/legacy/ARRA-WA_PIERCECO_2010/`) has Watershed Sciences flying the county in October–November 2010 and
July–September 2011; the lines over Crystal are from 2010-10-19..21. It was snow-free then: NRCS SNOTEL Corral
Pass (1771 m, 10 km north-east), Morse Lake (1646 m) and Cayuse Pass (1603 m) read 0 snow depth on each of those
days, with daily means of 43–55 °F, and the first snow came on the 24th–25th.

USGS's copy (`legacy/ARRA_WA_PIERCECO_2010`) keeps those lines raw: one LAZ per flight line, each about 1.4 × 25 km
north–south and 120–230 MB, every return class 1. `lazrange.py` downloads only the part of each line over the map.
A line's points are in the order they were flown, compressed in chunks of 50,000 that each decode on their own, and
the chunk table at the end of the file gives their sizes; the first point of each chunk is stored uncompressed. So
it reads a line's header and chunk table by HTTP Range, finds the chunks over a stretch of y by an interpolation
search on those first points (a few 8-byte reads, since rockyweb answers most small requests 429 once or twice
first), downloads that run of chunks as one resumable Range request, and writes it out as a valid LAZ with a new
chunk table. Each line's stretch within 600 m of a run or lift came first (44 stretches, 1.71 GB, 79 min, 05:10–06:29
UTC), then its stretches over the rest of the map (90 stretches, 1.20 GB, 62 min, 06:33–07:35): 66 lines, 522 M
returns, 2.91 GB of the 11.9 GB the whole lines take. rockyweb answered 175 requests 429 and cut 51 replies short,
all resumed; every one is in `work/laz_fetch.jsonl`. The lines run from the flight's southern end, 2.2 km inside the
map, to its northern edge, and across its whole width.

`r20_lidar.py` grids each 1 km tile from the lines over it (623 M returns read, with their 60 m margins, on 88
tiles: 15 min on three workers, 18 min in all). The returns are as flown, so it classifies them itself, with PDAL:
low outliers by the extended local minimum filter, ground by SMRF (slope 0.3 for mountain ground; slopes 0.15–1.0
gave the same median within 3 cm on a test tile, and the cloth filter cut more off steep ground), and anything over
100 m above the ground as noise. SMRF keeps the crowns of dense subalpine clumps as ground on steep slopes (in
Silver Basin 3–5 m above the vendor's ground, under 4–10 m of canopy), so ground returns more than 1.5 m + 2 m ×
tan(slope) above USGS's DEMs of the flights go back to unclassified (on that tile, canopy cells over 2 m above the
vendor's ground fell from 3.0 % to 1.2 %; the open ground didn't change). Then, as for Stevens and Baker: IDW of the
ground (window 4) and the highest first return. The lines weren't adjusted to each other: on one tile the ground
from each of eight lines alone sits 0.1–0.3 m from its neighbours', mostly along track, with the sign of the flying
direction, and their mean on the Eastern Cascades 2019 DEM.

The frame. The lines are NAD83 / UTM 10N with NAVD88 metres (their GeoTIFF keys), the map's frame with no
transformation, and their ground sits on USGS's 1 m DEM of Eastern Cascades 2019, which sits on Stevens' returns and
on King County 2021 (see Stevens' ground and its DEM). USGS's 1/9″ DEM of the same Pierce County project doesn't: it
sits 1.03 m east and 0.82 m south of the Eastern Cascades 2019 DEM (median of 16 blocks of 1 km where both cover; sd
0.10 and 0.07 m), and as far from the returns. Its metadata has USGS making it in 2012, with ArcGIS, from Pierce
County's 3 ft State Plane grids (NAD83(HARN)). No transformation reproduces the offset: the inverse of EPSG:1901 is
1.12 m east and 0.62 m south; ITRF to NAD83 at any epoch from 1997 to 2012 is 1.12–1.36 m east and 0.39–0.61 m
south; NOAA's Washington HPGN grid between NAD83(1986) and NAD83(HARN) is 0.32 m. One cell of the 3 ft grid, 0.91 m
each way, comes nearest. So `r20_lidar.py` reads the 1/9″ tiles back by the measured offset (`DEM_SHIFT`), where
they check and fill the returns. USGS's 1/3″ seamless DEM here is made from the 1/9″ (it sits 0.15 m west and 0.10
m north of it) and carries the same offset; it only fills what no lidar covers, and stays as published.

Over the 44.3 M cells where the returns and the 1/9″ DEM both have ground, and on three tiles of 1 km:

| | 1/9″ DEM as published | 1/9″ DEM read back | Eastern Cascades 2019 1 m DEM (14.4 M cells) |
|---|---|---|---|
| Best shift | (−0.95, +0.70) m | (+0.05, −0.15) m | (+0.15, −0.10) m |
| Median / MAD / p95 of the difference | 0.089 / 0.395 / 1.299 m | 0.030 / 0.131 / 0.905 m | 0.210 / 0.121 / 0.815 m |
| Tile 614000 5198000: best shift; median, MAD | (−0.80, +0.80); −0.357, 0.273 m | (+0.25, +0.05); 0.078, 0.091 m | |
| Tile 615000 5200000 | (−1.10, +0.80); −0.360, 0.271 m | (+0.05, +0.15); 0.029, 0.141 m | |
| Tile 616000 5197000 | (−1.00, +0.60); 0.228, 0.476 m | (+0.05, −0.20); −0.015, 0.128 m | |

The guide only touches returns 1.5 m or more off, so the median and MAD stand as a check. The returns sit 0.21 m
above the Eastern Cascades 2019 ground: 0.06 m of it is the geoid each flight's heights came from (GEOID09 here is
0.055 m above GEOID18 and 0.067 m above GEOID12B), the rest nine years of forest floor and two classifications.

82.3 % of the map is lidar ground: 61.7 % from the returns (57.5 of the runs' 58.5 km), 20.6 % the Eastern Cascades
2019 DEM south of the flight, 0.1 % the 1/9″ DEM; 0.8 % is filled from the edges and 16.9 % is the 1/3″ DEM, past
both flights. Where the ground switches from returns to a DEM (45,150 cells) the step is a median −0.009 m, MAD
0.19 m and p95 0.50 m, after the 5 m blend; before it, the returns' IDW edge gave −0.094, 1.91 and 5.0 m.

The trees, over the 54.3 km² with first returns, against the trees the same detector finds in the canopy map they
replace (`trees_check.json`):

| | Lidar (CHM) | Canopy map |
|---|---|---|
| Trees | 469,299 | 148,436 |
| Height, median / p95 | 18.8 / 39.9 m | 14.3 / 27.9 m |
| Cover over 2 m | 68.7 % | 49.9 % |
| At the lidar's tree tops: the map's tallest within 3 m | | a median 7.0 m lower; under 2 m at 13.5 % |

As at Baker, the map's smoother canopy merges neighbouring crowns, so it finds a third as many trees and only 16.3 %
of the lidar's tops have one of its tops within 3 m (those a median 6.2 m lower). The whole map now has 565k trees
(244k from the canopy map before), median 18.9 m, p95 38.6 m.

Every Crystal run rides, 139/139: on skis with 3 falls on 3 runs, on the board with 3 on 3 (Falls the autopilot
still takes). On the first build three didn't: couloir stopped against a 4–5 m wall that GDAL's edge fill had left
where the flight lines end, and I-405 and pickhandle ridge stalled on climbs of 25–31 m that the reroute round a
few cells of road bank and rock had taken them up (see Rideable). Against the trail map, as before: 6 of 7
published elevations within 10 m (The Throne is the map's own label), the vertical +0.6 %, and the lift verticals
10/10 (0.4–15.6 m).

The fill and the reroute are shared. Past the edge of a flight's returns GDAL's edge fill had carried the edge
cells out flat for 50 m and then stepped to the 1/3″ DEM; now it blends into that DEM over the 50 m. Where that
moved Baker's ground (its first build's 35 tiles) and Stevens' by over 10 m (154,587 and 31,797 cells, a median 37
and 43 m from the returns), the old fill sat a median 34.0 m and 17.6 m (p95 81.7 m and 26.0 m) off USGS's 1″ DEM,
the new one 8.7 m and 2.4 m (p95 24.8 m and 6.3 m). The reroute that now counts climbs (Rideable) moves 10 of
Baker's lines (on those 35 tiles), 18 of Stevens' and 26 of Crystal's from K4's first version of it, which had
taken The Canyon, Parachute 2 and Out of Bounds Woods by their stretches only. On the 35 tiles Baker rode 38/38
with 6 falls on 4 runs on skis (8 with that first reroute, 6 before it); on all 44 it rides with 4 on 3 (Falls
the autopilot still takes). Stevens rides 75/75 with 1, Tye Cliffs/Chutes' (Cowboy Cliffs' from I12 until the test's start moved; none from K4 to I12; 1, and 3 before). Every reroute is now a fresh path, picked whenever
it climbs no more than 5 m above the stretches-only one, and four ride slower than the drawn lines they replaced:
13-F 104 → 140 s, Out of Bounds Woods 78 → 88 s, Parachute 2 39 → 45 s and I-5 220 → 257 s, on skis.

### Checks against what the resorts publish

| Check | Baker | Stevens | Crystal | Pass? |
|---|---|---|---|---|
| Published elevations, measured at the OSM feature each names, within 10 m | 4/4 (0.1–8.9 m) | 3/4 | 6/7 (2 unanchored) | ✅ but two, see below |
| Vertical: summit minus base vs published, within 3 % | −1.6 % | −1.7 % | +0.6 % | ✅ |
| Lift verticals on the map vs the resorts' lift tables, within 10 m or 5 % | (no table) | 10/10 (0.8–5.9 m) | 10/10 (0.4–15.6 m) | ✅ |
| Trail-map runs on the map | 37/37 (25 by OSM's name, 6 by an alias, 6 named or traced from the map) | 49/58 | 63/76 | listed below |
| The autopilot rides every run under the game's physics (`test_runs.gd`) | 45/45, with the Legendary Banked Slalom | 75/75 | 139/139 | ✅ 259/259 |
| Of those, runs with a fall the rider gets up from (see Falls the autopilot still takes) | 2 runs, 2 falls (3 runs, 4 falls before I18) | none (1 run, 1 fall) | 1 run, 1 fall (4 runs, 4 falls) | reported |
| Of those, the first 50 m, on skis and the snowboard: falls, and landings over 1.5 m EFH (below) | Gunners Bowl, 2.32 m (the board 2.33 m; 1.33 and 1.71 m before I18) | none, at most 0.61 m (Big Chief Bowl's 2.92 m, the board 2.91 m, before I18) | none, at most 1.23 m on the board (Brain Damage's 2.84 m, the board 2.91 m, before I18) | reported |
| The same on the snowboard (`--rider snowboard`) | 45/45, 3 runs with 3 falls (3 runs, 6 falls before I18) | 75/75, none | 139/139, 1 run with 1 fall (2 runs, 2 falls) | ✅ 259/259 |
| Runs within 10 % of a limit, on skis and the snowboard (`tools/ride_compare.py --margins`, task I11) | Lower Canuck's since I20, its landing at 195 m 2.92 m EFH of 3.0, the board 2.99 m (2.44 m, and a fall on the board, before) | none since I18 (Big Chief Bowl's landing at 35 m, 2.92 m EFH of 3.0, the board 2.91 m) | none since I18 (Brain Damage's landing at 49 m, 2.84 m, the board 2.91 m, and Snake Pit's at 166 m, 2.74 m, the board 2.94 m) | reported |
| The bus: Seattle stop, board with B, ski area loads with its runs and a bus back, ride, bus home (`test_bus.gd`) | | | | ✅ |

The two elevations that miss are the trail maps' own labels. Stevens prints "Top Elevation Big Chief
Mtn. 5,600′"; Big Chief's summit is 1786 m (5,860 ft) on the lidar and in OSM's `ele`, and 5,600 ft is
the top of the Double Diamond chair, 2.3 m off on the map. Crystal's map labels The Throne 6,600′; the
lidar and OSM's `ele` both put it at 2091–2094 m (6,870 ft).

**The first 50 m.** `test_runs.gd` fails a city course that falls or lands over 1.5 m EFH in its first 50 m
(Verification), since a person picks each city start. A ski area's run starts where its OSM way does, so the test only
reports its first 50 m. No ski area run falls there, on skis or the board. Two land over 1.5 m there on skis and three on
the board, all under the 3 m of a crash: Stevens' Big Chief Bowl, a black, Crystal's Brain Damage, a double black, and on the
board Baker's Gunners Bowl (1.71 m). On the snowskate, ridden before the start moved, Crystal's Paradise Trees, another double
black, landed 2.69 m at 38 m. Each hard landing comes 35–49 m down its run, not at the start, where the test starts its rider 0.15 m over the snow as the game does (until
2026-11-23 it dropped it from 1.15 m, a landing of up to 1.14 m). So the
ground is the run's own, and no task follows from them.

Trail-map runs not found by name in OSM: Stevens' Walls St., Hog Wild, Barrier
Bowl, Midway, Upper and Lower Mavericks (terrain parks), Lower Diamond, Lower Rock Garden, Little
Tree; Crystal's Upper and Lower Chappelle's, Sheppard, Sluiceway, Right, Left, Gun Tower Ridge,
Northway, Powder Bowl, Southback, Ivor's Trees, Left and Right Angle Trees. `verify_report.json` gives
each the closest OSM name. The runs OSM has and the trail maps don't (108, mostly glades and named
lines through the bowls) are courses too.

**Every run rides, 259/259.** After "Keep turns from adding speed to the skier" (`55b1229`) twelve
failed: on a line that climbs or traverses across a steep slope (Crystal's I-5, I-405 and Kelley's Gap
Road, Stevens' Skid Road, cliff lines such as Cowboy Cliffs and Tye Cliffs/Chutes) the rider slowed to a
stop and slid off down the fall line. Two faults in the rider caused it:

- The edges took out sideways speed at a fixed rate (10/s), so the slope's pull across the skis always
  left a sideslip of g sin θ over that rate, 0.5 m/s at 30°. A stopped rider slid down the fall line, and one
  slowing on a rise slid back down it. A set edge now holds that pull, and pushing steps up a rise.
- Godot's `floor_stop_on_slope` was off. Each slide then pushes the body off a slope by the safe margin
  and the floor snap puts it back straight down, a creep down the fall line of about 0.6 m/s at 30°
  whatever the rider's velocity: a rider stepping up a 30° slope at 0.6 m/s stayed where it was. With
  it on, the body moves at the rider's velocity on any slope.

The edge hold also means a traverse no longer turns part of the slope's sideways pull into speed, so the
West Seattle run reached Colman Pool about 1 m/s slower and met its west edge a few tenths of a metre
further along. There the step-up came down on the deck's edge, too steep to stand on, and the skier
scraped along the wall and sank. A step met at a glancing angle now carries on into the ledge by the
body's radius, and the run skims the pool and steps out as before.

Some lines still climb, which a skier would skate or step up: I-5 climbs 10.9 m between 1,331 and 1,444 m
with 4 m pitches of up to 16°, and Skid Road 5.3 m at up to 20°. Before the reroute counted climbs (Rideable),
I-405 climbed 25 m at up to 25° and Cowboy Cliffs at up to 37°; the rider stepped up them at 0.66 m/s or more,
above the ride test's 0.6 m/s stall limit. Now I-405 climbs 2.4 m at most and Cowboy Cliffs not at all.

### Buses

The routes are in `resort_spec.json` with their sources; `r50_export.py` writes `game/resorts/buses.json`
with each Seattle stop placed at its OSM building. The Maps autoload (`scripts/maps.gd`) puts a sign
at each stop, and the run menu lists the buses. A rider, or the free camera over the run menu, within 15 m of a stop
boards with B, or within 15 m of the sign a free-ride adds on the street outside (Free-ride and cross-country, above). The ski area loads behind a screen that shows the trip, and the map starts at the bus
stop by the base lodge, with a bus back.

B boards only from the run menu and a free-ride, on foot too, the owner's call of 2026-11-06: not in a count, a timed or Trick
run, at a run's finish, in an event (one ridden into at a free-ride's gate included), on a biathlon's mat, from the free camera
over a ride (Tab), or with the map or the heli up. The prompt shows only where it would board, as a line of the ride's HUD
(The HUD, above). `ride.gd`'s `can_take_bus()` says where, and the menu's own bus
buttons stay. Boarding holds the ride (`hold_for_bus()`): the rider or the walker stands still, the clock stops, and the keys
are the bus's, so Esc can't pause the tree, and the load with it, under the screen. A map that doesn't load says the bus broke
down, and Enter or Esc sends it away: the ride goes on as it was, where it was. Mt. Baker's and Stevens Pass's buses leave
from the same hotel, so there the prompt names both and B opens a chooser on the bus screen, with the ride held under it: B or
up and down pick, Enter boards, and Esc backs out to the ride. `test_bus.gd` checks each of these with stops put under the
rider and maps that don't exist.

| To | Leaves from | Times | Operator |
|---|---|---|---|
| Crystal Mountain | Grand Hyatt Seattle, 721 Pine Street | 6:30, at Crystal 9:00; back 3:30 pm | Seattle Ski Shuttle (its schedule page carries no season date) |
| Stevens Pass | Executive Hotel Pacific, 400 Spring Street | 6:30, at Stevens 9:00; back 3:30 pm | Seattle Ski Shuttle |
| Mt. Baker | Executive Hotel Pacific | none | No bus runs from Seattle to Baker; the game's is made up and says so |

### The winter pass (V16)

On Medium, High and Ultra the ski areas wear Seattle's winter: the snow's surface (V10), the tracks and powder (V11) and the streamed
winter crowns (V13, on V12's cells), each from the one script Seattle uses. `scripts/resort.gd` attaches them as the map loads and
`ride_setup.gd` adds the tracks to every map's `Ride` node. Low goes without, and a change of preset switches
it live, with every material as it was. V19 lit the areas from a photographed mountain sky and dressed their roads, lodges, lifts and far mountains (below). Everything goes on at run time, so `build_resort_scene.gd` and the scene files are as they were.

| Layer | What it reads at a ski area | What it leaves as built |
|---|---|---|
| Snow's surface | The terrain's colour map. `SNOW` and `GROOMED` take it, at 1 on `pr_snow_mask()` | `ROCK`, `ROAD` and `CANOPY`, at 0, which V19 draws as stone, ploughed road and forest floor |
| Tracks and powder | The rider and the plane it stands on, for all six profiles | The ride: it writes nothing back |
| Winter crowns | The area's own tiles, `game/resorts/<key>/trees/t_<i>_<j>.bin`, from `TreeCollision`'s `origin_xz`. The trees are all conifers | Every foot, height, width and yaw, the tiles' `MultiMesh`es, `TreeCollision`, and the trees past 180 m (108 m at Crystal) |

**What stays local.** Each area keeps its own mountain day, sky and sun in every light, with the glints and powder of `day`. Every lift,
run marker and lodge stands where it did, and the treeline is the lidar's: no tree is added or moved. Seattle's facades,
street kits and `street_sites` stay in Seattle.

**On each area's own data.** `game/tools/test_resort_winter.gd` (the `resort_winter` step, about 40 s) goes by bus from Seattle to Baker, Stevens,
Crystal and Seattle again. Halfway down a run through the trees on High, headless, 2026-12-13:

| | Baker, Nosedive | Stevens, Outerlimits | Crystal, I-5 |
|---|---:|---:|---:|
| Ground that is snow, then canopy, rock and road (% of points 8 m apart) | 41.3; 51.1, 7.3, 0.3 | 26.2; 70.7, 2.5, 0.6 | 28.7; 68.6, 2.3, 0.4 |
| Trees within 300 m, and with crowns | 1,117, 729 | 2,251, 1,520 | 1,959, 508 |
| Trees not drawn exactly once | 0 | 0 | 0 |
| Cells, batches and triangles before any culling | 44, 244, 5.15 M | 44, 264, 10.73 M | 19, 112, 3.59 M |
| 1 km down it at 40 m/s: the nearest a cell still to come got, and where the crowns hand over | 265 m, 180 m | 237 m, 180 m | 172 m, 108 m |
| Cells held at most, of 160 | 62 | 68 | 38 |
| Grooves' floors over the snow's collision, six profiles | −0.001 to 0.031 m | 0.003 to 0.027 m | 0.003 to 0.027 m |

A cell here holds up to 79 trees against Seattle's 51, and the fullest tile 12,395 against 4,519, so the crowns weigh more than in the
city. V12's budgets hold them with none turned away. After each leg the last map, its layers, materials, grooves and crown meshes are freed, and
Seattle comes back with the same node count and the same listeners to Settings.

**Crystal's crowns reach 60 % as far.** Its woods stand about twice as thick along its runs as Seattle's thickest, and at Seattle's
distances I-5 took 15.2 ms a frame on High, over the rollout's 14 ms. `resort.gd`'s `CROWN_REACH` shortens every distance of
"Winter trees" together for that area: detailed crowns to 48–60 m, middle ones to 90–108 m, cells from 124 m. Shortening one of the two bands alone, at
half or 0.6 of its length, left I-5 at 14.3 to 14.5 ms, and 0.72 of both at 14.1. Baker and Stevens keep the full reach.

**What V19 dressed.** Where OpenStreetMap has a building and nothing more, `r50_export.py` draws a box of one brown. `lodges.gd` reads the boxes back out of the model and draws boarded walls with windows and a door
in their place, a gable where the plan is a rectangle and half a metre of snow on top, and a shell of painted metal and glass for each lift's terminal. The boxes' collision stays. The areas' roads are painted on squares of
2 m, a saw's edge along any that runs askew: the snow's shader takes the road's share of the 9 m round each pixel and cuts it at the half, which is a line again, with the plough's banks beside it and packed snow worn through to the asphalt.

**The ride is the same with it.** `tools/ride_trace.sh` recorded every run of the three areas at `c6579dd`, the rollout's base, and with the winter pass, on
High: 45, 75 and 139 runs on skis and again on the board, and all six traces are the same byte for byte. So are the city's two, of 21 runs each.
The first try wasn't. V10 put its shader on a copy of the terrain's material, and Terrain3D drops its
collision body and builds another when it is handed a different material. With that the Legendary Banked Slalom parted by a millimetre at tick 3180, on skis and on the
board, and nothing else did. It is the one ride that touches the ground and a built feature in one tick (What rode before a ride), so the likely reason is
the new body's place in Jolt's order; the order itself wasn't read. Since T8 a feature comes after the ground whichever is newer. The snow now goes on the material the terrain already wears,
which keeps the body, in Seattle too. The 36 stills of Baker and Stevens drawn both ways are the same, but for one pixel in each of four. `resort_winter_same`
compares six 12 s rides with the pass on and off whenever the gate runs.

**Frame times,** before V19. M3 Pro, 1920 × 1080 in a window, vertical sync off, 45 s of each run on skis by the autopilot in real time, 2026-12-13, with no other Godot
running (`capture_resorts.gd -- --time`). The rollout aims at a 14 ms median and a 95th percentile below 16.7 ms on High.

| Run | Medium: median, 95th percentile, worst 10 s's 95th (ms) | High: the same (ms) | High: frames over 16.7 ms |
|---|---|---|---:|
| Baker, Nosedive (trees) | 8.3, 10.9, 11.1 | 11.2, 14.0, 14.1 | 2 of 3,953 |
| Baker, White Salmon (open) | 7.7, 10.8, 11.2 | 10.3, 13.4, 13.6 | 2 of 4,283 |
| Baker, Cat Track (the thickest trees) | 6.4, 8.8, 8.9 | 11.1, 14.2, 14.5 | 1 of 3,991 |
| Stevens, Outerlimits (trees) | 6.0, 8.6, 9.6 | 10.7, 13.7, 14.0 | 2 of 4,087 |
| Stevens, Skyline (open) | 8.1, 11.1, 11.5 | 10.5, 13.4, 14.0 | 3 of 4,302 |
| Stevens, Out of Bounds Woods (the thickest trees) | 6.4, 9.1, 9.6 | 11.9, 14.8, 15.2 | 2 of 3,725 |
| Crystal, I-5 (trees) | 9.6, 12.6, 12.7 | 13.7, 16.2, 17.1 | 111 of 3,287 |
| Crystal, Green Valley (open) | 7.9, 11.2, 11.6 | 11.0, 13.8, 14.5 | 3 of 4,177 |
| Crystal, 13-F (the thickest trees) | 7.9, 10.8, 11.8 | 12.5, 15.3, 15.7 | 7 of 3,591 |

| | Baker | Stevens | Crystal |
|---|---:|---:|---:|
| Static memory, Medium and High | 323, 333 MB | 325, 335 MB | 539, 549 MB |
| Video memory, Medium and High | 715, 804 MB | 712, 802 MB | 900, 989 MB |
| Loading, Medium and High | 1.3, 0.9 s | 1.2, 0.8 s | 1.5, 1.2 s |

High costs 2.4 to 5.6 ms over Medium, which takes in its shadows and other settings as well as this pass. I-5 is the one run close to the
limit: its worst ten seconds go over 16.7 ms. The longest single frame of a run is 17 to 74 ms, on both presets; what those frames do hasn't been traced. Memory is
the most held during the rides.

**Stills.** `capture_resorts.gd -- --winter` draws each area on High and then Medium from the same frame: the chase view down a run through the trees
and one over open snow, on skis and on the board, with 4, 9.5 and 15 s on the run's clock, and the walk up to a lift. They were looked at on 2026-12-13. Towers, ropes,
the red and blue run markers and the finish gates read against the snow and the crowns in all of them, and rock and road keep their colour.

Known limits:

- **Windows isn't timed.** `your-desktop` is still to do, with the `--time` command under "Running the ski areas".
- **The owner hasn't judged it.** An agent read the stills and the numbers; nobody has ridden it with a controller. V8's look is still to be approved too.
- **At Crystal a tree's shadow changes at 99 m, all at once.** The crowns and cones share a tree's pixels across 90 to 108 m, but the shadow passes
  from the middle crown's to the cone's half way through, with no dither (`IN_SHADOW_PASS` in `tree_crown.gdshader` and `tree_tile.gdshader`). Elsewhere
  that is at 165 m. Nobody has looked for it in motion.

### Running the ski areas

`make resorts` runs the build below, from `r20_lidar.py` to the scenes. `make osm` fetches the OSM
again and `make fetch-crystal` Crystal's flight lines; the rock-face study, the COPC check and the
captures run as written here.

```sh
cd pipeline
../.tools/env/bin/python r10_osm.py        # Overpass -> data/resorts/<key>/raw/osm.json, work/osm.gpkg, aoi.json
../.tools/env/bin/python -I r20_lidar.py   # ground and surface, 1 m (Stevens streams ~5 min; Baker streams 44 COPC
                                           #   tiles from Planetary Computer ~25 min, or with --rockyweb downloads
                                           #   35 LAZ tiles instead, 6.1 GB, ~5 h, resumable; Crystal below)
../.tools/env/bin/python -I r20_copc_check.py baker G5116 G6208   # COPC vs rockyweb LAZ, point by point (~2 min a tile)
../.tools/env/bin/python -I r20_lidar.py --fetch crystal   # Crystal's flight lines -> raw/laz_index.json
../.tools/env/bin/python -I lazrange.py crystal            # their stretches over the map, 2.9 GB, ~2.5 h, resumable (lazrs-python)
../.tools/env/bin/python -I r20_lidar.py crystal           # classifies and grids them, ~18 min
../.tools/env/bin/python r30_trees.py      # canopy -> trees, Baker's rock faces out (~40 s each; Crystal ~80 s)
../.tools/env/bin/python -I r31_rock_faces.py naip baker   # the rock-face study: NAIP (331 MB, ~1.5 min), then register,
                                           #   draw, sheets, label, measure (~16 min), evaluate, apply, audit
../.tools/env/bin/python -I r48_lodges.py baker   # Baker's two day lodges from their first returns (~25 s, then cached)
../.tools/env/bin/python r40_runs.py       # OSM runs, Baker's aliases and traced runs -> checked courses, runs.json (~10-25 s each)
../.tools/env/bin/python r41_banked_slalom.py baker   # the Legendary Banked Slalom's line, gates and banks (~3 s); after every r40
../.tools/env/bin/python r45_backdrop.py   # the mountains round each map (~20 s each)
../.tools/env/bin/python r50_export.py     # terrain, lifts, lodges, trees and their colliders, manifest; game/resorts/buses.json
cd .. && godot --headless --path game --import
godot --headless --path game --script res://tools/build_resort_scene.gd          # -> game/resorts/<key>/<key>.tscn
for k in baker stevens crystal; do
  godot --headless --fixed-fps 60 --path game --script res://tools/test_runs.gd -- --scene res://resorts/$k/$k.tscn
done                                                                              # ~45, 95 and 100 s
godot --headless --fixed-fps 60 --path game --script res://tools/test_bus.gd     # needs seattle.tscn, ~20 s
(cd pipeline && ../.tools/env/bin/python r60_verify.py)    # -> data/resorts/verify_report.json
(cd pipeline && ../.tools/env/bin/python -I r62_verify_lodges.py baker)   # the lodges against their returns, ~10 s
(cd pipeline && ../.tools/env/bin/python r65_preview.py)   # CPU previews of the capture views -> data/resorts/<key>/preview/
G=/Applications/Godot_mono.app/Contents/MacOS/Godot        # the rest need a display
$G --path game --script res://tools/capture_resorts.gd
$G --fixed-fps 60 --path game --script res://tools/capture_resorts.gd -- --winter   # the winter pass, High and Medium: 5 min, 54 stills
$G --path game --script res://tools/capture_resorts.gd -- --time   # three runs an area in real time, Medium and High: 14 min, nothing else running
```

The capture views are each trail map's painted view (from the north over Baker and Stevens, from the
east over Crystal) and the view from the top lift toward Shuksan, Glacier Peak and Rainier. The
summit eye stands 1.8 m over the snow, 15 m past the top terminal toward the peak, and further out,
a metre at a time, until it is 1 m outside every tree crown taller than it (`summit_out` in
`r50_export.py`). At 15 m, Stevens' eye stood under a 10.9 m tree's crown and the top 40 % of its
picture was the crown's underside; it now stands 23 m out. Baker's and Crystal's stay at 15 m. The views
are meant to sit beside the trail maps and photographs for a person to compare; that comparison hasn't
been made yet.

Known limits:

- Crystal is built from Pierce County's 2010 flight lines as flown: its ground is SMRF's, guided by
  USGS's DEMs, not the vendor's classification, and the lines weren't adjusted to each other (0.1–0.3 m
  apart). The newer flights over the ski area, White Watershed WALI 2022 and Pierce County 2026, are on
  the WA DNR portal only, whose downloads answer 403. Its 1/9″ DEM is read back by a measured offset,
  with no transformation found that gives it.
- The trees of Crystal's south 2.2 km (south of its flight lines), Stevens' west of the county line and
  Baker's on the ridges past its flight come from the canopy map, not lidar.
- Baker's lidar is streamed from Planetary Computer at every rebuild of `r20_lidar.py`, so the build
  needs its token service and blobs; without them it falls back to rockyweb's five-hour download of 35
  tiles (`--rockyweb`, or the first build's `raw/laz/` where it is kept). A COPC read now and then
  hangs on connections the network has closed; each tile has 300 s and six tries.
- Planetary Computer's copy, USGS's 2018 re-delivery, lacks 0.1–0.3 % of the returns of four tiles, which
  leaves a 4,151 m² hole in G6208's ground returns, filled from USGS's 1 m DEM of the same flight.
- Baker's rock-face rule (see Rock faces among Baker's trees) leaves 22 % of the labelled rock standing
  and takes out 3 of the 105 labelled trees on steep ground; 6.2 % of its trees still stand on the 4.1 %
  of its map over 55°, the vegetation on ledges among them. The rule is off at Stevens, where dense
  leafy canopy has as few multiple returns as rock (1.4 % of its trees stand on the 1.1 % of its map over
  55°). The labels are one person's reading of NAIP; 29 of the 180 steep tops were too shaded or mixed to
  call.
- One canopy tile read failed partway once and succeeded on the next run. `r20_lidar.py` reads the
  canopy in bands, so a bad strip costs only its rows, and it reports any it loses.
- Trees are all conifers. Stevens' and Crystal's lifts are towers and ropes without chairs, and their lodges, like Baker's other buildings, are plain blocks.
- Three run lines cross steep ground with no way round inside their corridor, and stay as drawn.
- `r20_lidar.py` keeps each 1 km tile it has gridded (`work/dtm`, `dsm`, `first_n`, `first_multi_n`)
  and grids only the products a tile lacks, so a stopped run resumes. A checkout built before an
  area's source changed keeps its old ground: rebuilt after the K stack merged (2026-10-25), the main
  checkout's Baker streamed all 664 M returns but kept 39 tiles gridded from rockyweb's 35 LAZ tiles
  on 2026-10-23, and wrote only their return counts. Its ground came 76.0 % from returns, against
  84.6 % from the COPC. Move an area's tiles aside before rebuilding it after its source changes.
