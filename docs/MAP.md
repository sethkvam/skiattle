# Seattle map details

Detailed geospatial, architectural, and course pipeline notes for [Skiattle](../README.md).

### Vertical exaggeration

**The ground is exaggerated 3× above a 20 m shore band** (terrain, water levels,
bridge and pier decks, tree bases; `config.engine_y`). The stretch rises smoothly
from true scale at mean sea level to 3× at 20 m above it. The seawall, the pier
decks, the docked ships and everything on the waterfront keep their real heights
above the water, and the hills keep their 3× relief, 20 m lower than a plain 3×
would put them. Footbridges keep their true clearance where an end stands above
the ground, so skybridges and ferry walkways meet the buildings they join. At
true scale the best runs average 4–8 % grades. In the engine they average 6–13°,
with steepest 400 m pitches of 24–27° (17° on High Point's long run).

**Towers are stretched 2×; low-rise and trees keep their true height.** The
stretch ramps from 1 at 15 m to 2 at 60 m and above (`config.structure_scale`).
With true-height towers on 3× hills, the hills outgrow the skyline. From Kerry
Park the Space Needle's tip drops below eye level and ranks 19th of 108
landmarks by elevation angle instead of 1st. The stretch restores the order of
the landmarks seen from the famous viewpoints:

| Viewpoint | Rank correlation of 108 landmark elevation angles with reality: towers 1× / 1.5× / 2× / 3× | Space Needle rank (true: 1st from Kerry Park) |
|---|---|---|
| Kerry Park | 0.51 / 0.75 / 0.91 / 1.00 | 19th / 1st / 1st / 1st |
| Hamilton Viewpoint | 0.86 / 0.93 / 0.97 / 1.00 | 12th / 8th / 8th / 8th (true 8th) |
| Dr. Jose Rizal Park | 0.74 / 0.92 / 0.97 / 1.00 | — |
| Elliott Bay ferry | 0.85 / 0.94 / 0.98 / 1.00 | — |

With the final roof rule the table reads 0.50 / 0.73 / 0.91 / 1.00 from Kerry
Park, Needle rank 26th / 2nd / 1st / 1st (`82_verify_composition.py`).

Every roof keeps its true height above the *uphill* edge of its footprint, so
3× slopes never bury a house's uphill wall. The downhill wall gets taller
instead, like a daylight basement (`config.structure_top`).

**Mountains are stretched 2× like the towers.** The backdrop meets the city with
the city's ground mapping and tapers to 2× by 15 km out. At true height, Rainier is only about 2° above
the horizon from the city, and the 3× ridges in between hide it. A 3× Capitol
Hill blocks it from the UW's Rainier Vista. Stretched like the towers, mountains
and skyline keep their real order.

| Course (top 6 by drop) | Drop | Length | Steepest 400 m at 3× |
|---|---|---|---|
| High Point (Seattle's highest ground, 159 m) | 157 m | 4.1 km | 17° |
| Uptown / south Queen Anne | 143 m | 1.8 km | 26° |
| Capitol Hill | 142 m | 2.2 km | 27° |
| Queen Anne | 138 m | 2.3 km | 24° |
| Highland Park | 136 m | 2.5 km | 25° |
| West Seattle | 131 m | 3.0 km | 26° |

The fall lines miss downtown, the waterfront and the landmark models, so twelve runs are picked by hand
(`51_runs.py`). The route between waypoints is the shortest path on OSM's streets and footpaths, where a
metre of climb costs 30 m of distance. Each point sits on the surface a skier rides in the engine: decks,
terraces and plazas included, under roofs and skybridges, and only surfaces Godot collides with (the
mesh nodes named `-col`, and the water of Colman Pool and Drumheller Fountain), so a cherry crown is not a floor. No run meets a
wall, that is a rise of more than 1.5 m between points 2 m apart, or anything a level ray 1 m above the
snow hits, and the 45 trees whose trunks stood on a run's line (mostly street trees on footways) are
cleared. The rider rides all twelve under the game's own physics (see Verification). Seattle Center's Space
Needle and Science Center stand on a rise above Mercer Street, so the Queen Anne run ends at MoPOP below
them. The plaza south of Husky Stadium climbs, so the Red Square run ends at the light rail station in
front of the stadium.

Three times the relief turns some stairs and paths into cliffs and ledges. A flight of 15–25° stairs becomes
about 40–55°, and a path cut across a slope keeps its width while the slope beside it triples: on the 2 m
grid it is a knife edge. A real path is level across its width, so wherever the ground 4 m to one side of a
run stands more than 1 m off the line's height, the export levels the ground within 4 m of the line to the
line's own height there, blending back over 2 m more, and past each end of a levelled stretch meets the ground
within 2 m along the line, except behind a run's start and past its finish (`groom` in `50_export_engine.py`, 5,893
vertices on the twelve runs with the grades below; not under decks,
roofs or water, nor on a stretch under 4 m long; task F3, below). The path becomes an 8 m piste with the slope's
cliff beyond it, and along the line the ground keeps the height the lidar gives it. Stairs
are along the line, not across it, so the ride test still sent the skier flying down the Blaine Street
stairs, crashing on the West Mercer Street stairs and scraping the sides of Kinnear Park's switchback
stairs; those runs take streets round them. Kinnear Park's run keeps to the street on 3rd Avenue West and
Mercer Street, where the router had taken the sidewalks, a metre or two from the building walls.

The First Hill run passes under I-5's decks on James Street, 571–633 m along. The lidar finds no ground under
a deck: near the line its ground returns come only in the strips between the decks (579–585, 597–599 and
618–621 m), and between them the DEM's gap fill (`fillnodata`, `20_merge_dem.py`) stepped the street. At 3× those
steps were drops of 6.3 m in 4 m at 593 m, 9.6 m in 8 m at 610 m and 6.5 m in 4 m at 630 m, and the skier landed
at 5.8 and 6.5 m EFH. The street has no such steps: the 77 ground returns within 2 m of the line on that stretch
lie on one straight 16.4 % grade, a median 0.01 m and at most 0.26 m off it. So the run names the stretch
(`"grade"` in `51_runs.py`) and the export sets the ground within 4 m of the line to that grade, blending back over
2 m more, and past each end meets the ground within 2 m: 198 vertices, moved by at most 3.6 m, with no ground
moved anywhere else on the map. It rides at 26°, and the steepest 4 m between 500 and 720 m along goes from 59° to
30°. Moving the line wouldn't help: the steps cross the street's whole width, and lines parallel to it out to 170 m
either side are as bad (41–280 % true grade over 4 m, against 59 % on this line before and the street's 16 %).

The Interlaken ravine's falls weren't in the lidar either, but in `groom`. Under the forest its footway still has
3,587 ground returns within 2 m of the line between 320 and 650 m along (the full-density returns, `returnkit.py`), and
the 1 m DEM follows them a median 0.09 m off in 2 m steps (0.39 m at the 95th percentile). Until task F3 `groom`
levelled the ground across a line only between the points it keeps, but a vertex past the last of them took that
point's height out to 4 m along the line, so a levelled band ended in a flat shelf and started with a step down. On the line the engine's
ground stood 0.51 m over the ungroomed grid at 407 m, 0.53 m under it at 473 m, 0.27 m over it at 506 m and 1.55 m
over it at 529 m (true); at 3× those are benches of 2–10° ending in drops of 43–65°. The skier fell at 409 m (tilted,
2.8 m EFH) and at 529 m (3.4 m, with a 5.0 m/s hit), the board at 475 m (5.0 m) and 531 m (3.9 m). So the run names
four stretches (`"grade"` in `51_runs.py`). The three on the footway lie on the returns; the steps' chord stands up
to 0.9 m over them at the foot, for the reason below:

| Stretch | Grade | At 3× | Returns within 2 m | Off the chord: median, largest | Vertices moved, largest move |
|---|---|---|---|---|---|
| The spur's footway, 395–414 m | 16.9 % | 27° | 267 | 0.12 m, 0.32 m | 63, 0.61 m |
| The spur's footway, 466–482 m | 20.0 % | 31° | 235 | 0.11 m, 0.43 m | 59, 0.79 m |
| The spur's footway, 496–511 m (to 509 m until task R8, below) | 28.9 % | 41° | 155 | 0.21 m, 0.46 m | 56, 0.40 m |
| The steps down to East Interlaken Boulevard, 523–535 m | 37.2 % | 48° | 133 | 0.31 m, 0.90 m | 39, 1.10 m |

The steps are real: 4.45 m down in 11.7 m, 56–58° at 3× where they are steepest, onto the level boulevard. The chord
that fits them best, 523–533 m, is 52° and within 0.26 m of the returns (0.55 m at most), but the 0.5 m steps a grade is
laid in tilt its triangles to 55.2°, past the 55° a rider stands on (`floor_max_angle` in `rider.gd`). Run on to 535 m,
every triangle within 2 m of the line is 51.3° or less, and the chord stands up to 0.9 m over the returns at the foot,
where snow would drift. Moving the line doesn't help: the footway's terrace (OSM 286689630) runs along the ravine 4–5 m
over the boulevard, with a bank of 45–60° at 3× below it, and four of five other lines tried cross it too; the fifth, down
the ravine's east side on footway 162600116, takes two more flights of steps and then 90 m of the boulevard, which
climbs 1 m to the steps' foot. What decides the steps is the speed a rider reaches them at. The spur's last pitch is
steeper at 3× than the brake holds (34°: `mu_brake` and `mu_glide`, 0.685). Until task R8 (below) both riders came off it
and landed hard on the terrace at 516 m (2.8 m EFH on skis, 2.9 m on the board), slowed to 5.7 m/s, and landed on the
graded steps at 0.67 and 0.02 m EFH; now they ride onto the terrace and brake along it. Each half alone fell. With the
steps graded and that pitch not, the skier reached the terrace at 11.4 m/s, couldn't turn along it, flew its edge and
landed on the boulevard at 9.3 m EFH with an 8.0 m/s hit, which fails the ride test. With the pitch graded and the
steps not, both riders landed on `groom`'s shelf on the steps and flew off its end onto the boulevard at 539 m (6.6
and 6.7 m EFH).

From the test's old start, 1.15 m up, the run rode with no fall on either profile, alone and in every order `tools/ride_order.sh` rides: 59.02 s on skis
and 59.80 s on the board (67.23 and 70.72 s with the four falls), at most 2.5 and 3.2 m off the line (6.3 and 4.4 m), and
with no hit. The grades moved 218 vertices, all within 6 m of this line, by at most 1.10 m and a median 0.10 m (true);
the line climbs 0.3 m where the steps' grade meets the boulevard (0.1 m before; 0.8 m in all since task F3, which keeps
the 2 m grid's 0.3 m hollow in the footway at 331–339 m that `groom`'s running median had filled), and the other 14 city courses ride as
they did on every tick, on all three profiles. `groom`'s other shelves were task F3's, below.

**The levelled stretches' ends (task F3).** Read back to true heights from `heights.exr` against the ungroomed 2 m grid
(`heights_and_color()`'s mean of four 1 m cells, with the terrain fills) at each routed point of `run_lines.json` on the
snow, the line's ground on `main` at af25a67 stood more than 0.25 m off that grid at 19 places on 5 runs with no grade
there (23 before R5 graded four of the Interlaken ravine's):

| Run | Places on `main` | Largest | Where | Largest since F3 |
|---|---|---|---|---|
| High Point to the Fauntleroy ferry | 8 | 1.01 m | 276, 644, 662, 2,447, 2,575, 2,579, 3,053 and 3,263 m | 0.14 m |
| Kinnear Park to Elliott Avenue | 6 | 0.66 m | 212, 244, 441, 471, 776 and 794 m | 0.10 m |
| Volunteer Park to Lake Union | 2 | 0.49 m | 192 and 209 m | 0.04 m |
| Interlaken ravine | 2 | 0.42 m | 363 and 387 m | 0.22 m |
| Pike Street to the piers | 1 | 0.42 m | 1,911 m | 0.00 m |

Fourteen were the ends of levelled stretches: the shelf at a stretch's downhill end and the step at its uphill start.
Four, High Point's at 2,447–3,053 m on Lincoln Park's bluff path, were inside a stretch, where the height `groom` levelled
to was a 5-point running median of the line's ground: it filled dips and shaved bumps one point (2 m) wide that the
1 m DEM has too (at 2,575 m it dips 0.6–0.9 m under the points either side, where the 2 m grid dips 0.6 m). The last,
Pike Street's at 1,911 m, was a stretch 2 m long between two of MarketFront's decks, at a 14 m drop of the 2 m grid.

So `groom` now gives each end of a levelled stretch the blend a grade's end has: a vertex whose nearest point of the
stretch is one of its ends meets the ground within 2 m past that end, along the line. A stretch that starts or ends a
run keeps its level pad behind the start or past the finish, as before F3 (the Interlaken ravine's, at 0–40 m and
628–644 m), so the rider starts on level ground. Within a stretch the ground takes the line's own height at each point,
and the running median only judges where the ground across the line is steep enough to level. Keeping the dips the
median filled raises the runs' climb in the engine (`runs.json`): High Point's from 61.8 to 70.8 m, Phinney Ridge's from
15.8 to 16.2, Discovery Park's from 7.2 to 7.6 and the Interlaken ravine's from 0.3 to 0.8. A stretch under 4 m long,
twice the blend, isn't levelled: its two ends' blends meet across it, so it can't hold the line's height (levelled with
them, Pike Street's left the line's point 0.37 m under it), and levelling it kept the lines and the ground from settling
(below). Pike Street's is the only one of the 31. Since F3 no point of a run's line on the snow stands more than
0.25 m off the ungroomed grid outside a grade (0.22 m at most, on the Interlaken ravine), with 5,799 vertices levelled
(5,798 on `main`). Against `main`'s ground 1,431 vertices moved by more than 0.01 m, all within 6.0 m of a line: by up
to 15.5 m under Pike Street's sliver, where the old shelf had filled the drop below the terrace's edge, and by up to
2.7 m at the other ends. The lines and the ground now settle: `groom` run again on the lines the last `51_runs.py`
wrote gives the same ground to the millimetre, and those lines are `main`'s byte for byte, so Pike Street's point on the
Overlook Walk no longer changes between the deck and the ground with each pass (it did while the sliver was levelled).
Groomed without R5's three grades on the footway, the Interlaken ravine's line would stand within 0.22 m of the grid
there, so they no longer hide a shelf; they stay, since they lie on the returns (the table above) and the ravine's ride
is set on them (task R8, below).

The rides moved on every run with a levelled stretch, 8 of the 21 city courses on each profile, and all 21 pass on both
(`tools/ride_trace.sh compare`, against `main`'s data). On skis the falls go from 7 to 5, on the board from 9 to 8;
the other 13 courses ride as they did on every tick, on all three profiles:

| Run | Skis: `main`, F3 | Snowboard: `main`, F3 | What moved it |
|---|---|---|---|
| Volunteer Park to Lake Union | 249.08 s with a tilted fall at 192 m (2.95 m EFH); 245.27 s, none | 257.07 s with that fall (2.96 m); 253.40 s, none | the 0.49 m step at its stretch's start, 192 m, which the falls table called a tilted landing |
| Kinnear Park to Elliott Avenue | 161.72 s with a fall at 269 m (3.19 m); 155.63 s, none (2.65 m at 262 m) | 164.18 s with a fall at 799 m (3.34 m); 164.93 s with one at 269 m (3.19 m) | the steps and shelves at 212–246 m and 776–796 m; the board now lands at 269 m as the skis did |
| Kinnear Park slopestyle | 79.95 s with the fall at 269 m; 74.90 s, none | 76.77 s, none; 80.70 s with a fall at 269 m (3.19 m) | the same line |
| Interlaken ravine | 58.58 s, none (1.70 m at 515 m); 58.65 s, none (2.86 m at 516 m) | 61.35 s with a fall at 516 m (3.19 m); 59.38 s, none (1.73 m at 515 m) | it parts 6 s in, at the end of the stretch at the start (whose level pad behind the start gate stays); the footway's 0.3 m hollow at 331–339 m, which the running median had filled, costs 1.2–1.3 s, and the step at 363 m and the shelf at 387 m give 0.8–1.0 s back. Each reaches R5's terrace a little differently, and the landing there was that close (task R8, below): the skis' is 1.2 m harder and the board's 1.5 m softer, so the board's fall there is gone by chance, not by F3's design |
| Pike Street to the piers | 229.50 s, none (2.80 m at 2,030 m); 231.50 s with a fall at 1,917 m (4.21 m) | 241.82 s with a tilted fall on the Salish Steps at 2,063 m; 248.08 s with a fall at 1,916 m (4.20 m) | the drop off MarketFront's terrace, below |
| High Point to the Fauntleroy ferry | 614.62 s; 621.87 s, and Colman Pool in one skim, 14.23 to 10.47 m/s | 645.13 s; 651.85 s, in two skims, 12.68 to 8.03 m/s (2.73 m/s over its stall; 3.27 before) | the ends at 276, 644, 662 and 3,263 m, which give back 1.2–1.3 s at 500–750 m, and the bluff path's dips at 2,447–3,053 m, which the median had filled: the autopilot slows for them, most after 2,575 m and 3,053 m, and loses 7.8–8.8 s between 2,500 and 3,250 m; both now land at 284 m (0.65 m) |
| Phinney Ridge to Gas Works | 376.28 s; 376.33 s | 391.63 s; 391.82 s | its one stretch, 380–455 m |
| Discovery Park to Lawtonwood | 148.22 s; 148.23 s | 151.08 s; 151.08 s | its one stretch, 1,526–1,596 m |

Pike Street's new fall is the drop from MarketFront's terrace onto the Overlook Walk, 4.7 m in the engine over 6 m of
line between two of `market.py`'s decks. On `main` the rider flew it too and landed at 2.67 m EFH on skis and 2.71 m on
the board, sliding down the ground the old shelf had raised under the terrace's edge; without that ground it lands on
the walk's deck at 4.2 m, gets up and finishes, and the board then rides the Salish Steps without its fall there. The drop
stays on purpose: it is the models' own, and the owner kept it (task F4, 2026-12-16). Kinnear Park's landing at 269 m on
the board was task R7's and the Interlaken ravine's on R5's terrace task R8's, both below.

**Kinnear Park's sidewalk on 7th Avenue West (task R7).** On F3's ground, started at 11 heights over the snow (0.05 to
0.50 m by 0.05, and the test's old 1.15 m) on skis and the board, Kinnear Park's run and the slopestyle on the same line
landed anywhere from 0.00 to 3.19 m EFH at 262–269 m, and the board fell there from the game's own start, 0.15 m (3.19 m
at 269 m). Every start brings the board to the knee at 261 m at 12.7 m/s; how it leaves the knee, and so where it lands,
is what moves with the start. The line rides 7th Avenue West's east sidewalk there (OSM 1125751412, 195–285 m), and the
sidewalk has no lip: between 255 and 277 m the 149 ground returns within 1 m of the line or 1–2 m to its left lie a
median 0.06 m under the straight chord between those two points of the line, and at most 0.20 m off it (a driveway's
apron dips 0.16–0.18 m at 261.5–263 m). To its right the ground falls away about 1 m in 4 m (the 52 returns 1–2 m out
lie a median 0.18 m and up to 1.13 m under the chord), and the 2 m grid, which averages that in, stood up to 0.35 m under
the chord on the line, a hollow of 1.05 m at 3×. `groom` left it, since the ground 4 m to the side stands about 1 m off
the line, not more than the 1 m that levels a stretch. Along the line's profile the autopilot's model of the flight
landed at about 0.5 m EFH; the board came down 0.94 m to the line's right, 0.77 m under the snow beneath the line. So
the run names the stretch (`"grade"` in `51_runs.py`), 17.2 %, 27° at 3×, on the 201 returns within 2 m a median 0.09 m
off. It moves 75 vertices, all within 5.9 m of the line, by a median 0.15 m and at most 1.35 m (3.8 m to the line's
right at 267 m); 68 go up and 7 down. From all 22 starts Kinnear Park and the slopestyle now ride with no fall and no
landing within 10 m of 266 m on either profile. The hardest landing on the line is the steps' at 146 m, 2.05 m EFH
(2.06 m on the board), and Kinnear Park's 11 times spread over 1.8 s on skis and 0.8 s on the board, against 2.0 and
5.3 s before. On F3's ground the board's landing at 799 m, which fell before F3, was already gone from every start (the
hardest within 8 m of it, 2.50 m at 798 m on skis from 0.30 m), and with the grade nothing lands within 8 m of it. The
other 19 city courses ride as before on every tick, on all three profiles. The snowskate, which the gate doesn't ride,
fails both Kinnear courses either way, timing out against the building at 628 m: off the graded sidewalk, faster than
the hollow had let it, it slides out on the pitch below for 7.9 s, and it ends up to 33.5 m off the line (The snowskate). The Interlaken
ravine's landing on R5's terrace was the other of R7's two (task R8, next).

**The Interlaken ravine's landing on R5's terrace (task R8).** From R7's 22 starts, its 11 heights on skis and on the
board, both riders flew off the foot of the spur's last pitch and landed on the terrace at 515–516 m, hard or soft by a
few decimetres of flight. The ledge they flew off isn't in the lidar. R5's grade ended at 509 m, 2 m short of the
terrace, and beside that end `groom` had cut the bank inside the bend down to level the terrace: at (552122, 5276058)
the returns stand at 50.1–50.3 m and the levelled ground stood at 49.2 m, 0.9 m under the grade's end 2 m west of it. At
3× that was a 60° face, and the riders, 1.3–1.6 m inside the bend, came onto it off a 32° one. The DEM had little to go
on there: 8 returns lie within 2 m of the line at 510–516 m and 5 at 516–518 m, against 14–29 in each 2 m of the 20 m
before. So the grade runs on to 511 m, where the terrace starts: 28.9 %, 41° at 3×, on 155 returns a median 0.21 m off
it. It moves 51 vertices, all within 5.9 m of the line, by a median 0.10 m and at most 0.31 m, 45 of them down, and the
steepest face within 2 m of the line at the bend, 507–512 m, goes from 64° to 46°. Faces are as the game cuts each 2 m
cell, north-west to south-east (Terrain3D; `events.gd`'s `ground_strip`). The pipeline's ray scene (`51_runs.py`) cuts
them the other way and reads the same change as 56° to 44°. Just above the bend, the face at 506 m, 2 m off the line,
goes from 48° to 50°. Both riders now ride off the pitch onto the terrace and brake along it, and no start lands there.
The other 20 city courses ride as before, to the last digit of every result, on skis and on the board. Where the grade
ends decides it (22 starts each, on the Windows desktop, on the ground of `main` at 80b4593):

| The pitch's grade ends at | Steepest face at the bend, as the game cuts it | Starts that fall | Hardest landing on the terrace | Speed at the steps, 523 m |
|---|---|---|---|---|
| 509 m (R5) | 64° | 4 | 3.21 m EFH | 4.8–7.8 m/s |
| **511 m** | 46° | 0 | none | 7.9–8.1 m/s |
| 513 m | 61° | 0 | 0.98 m | 7.9–8.3 m/s |
| 515 m | 68° | 5 | 3.61 m | 5.0–8.0 m/s |
| 517 m | 66° | 0 | 1.17 m | 7.8–8.1 m/s |
| 519 m | 64° | 0 | 0.78 m | 8.0–8.2 m/s |
| 509 m, with a second grade over the landing, 511–517 m | 55° | 0 | none | 7.8–8.0 m/s |

The last row is the grade R7 tried and took out, when it moved the falls to the steps; on the autopilot since I18, I20 and
I21 it doesn't. With the pitch's grade ending at 511 m the hardest landing on the steps is 0.71 m, and the hardest
anywhere is the 1.15 m start's own drop. It holds with room: none of 96 more starts from 0.02 to 1.26 m falls (17 on
`main`), nor any of 50 rides with the autopilot's cornering limit set from 4 to 10 m/s², which bring the riders to the
pitch at 9.4–11.8 m/s (10 on `main`). The snowskate, which the gate doesn't ride, comes to the pitch at 15 m/s and still
falls below it, from 10 of the 11 heights, 6 of them failing the ride test (11 and 4 on `main`; Known limits).

Two runs began in the air, because the street node nearest the start stood under a building. Red Square's lay
under Raitt Hall's eave, 16 m over the ground below it and 19 m over the snow it lands on, and High Point's on the
library's roof, 6 m up. Each now starts further along its line (`"start_m"` in `51_runs.py`): Red Square 13 m, on the
flat past Raitt Hall, and High Point 11 m, on Graham Street. A whole number of metres keeps the rest of the run
as it was. The autopilot reads the snow every 0.5 m from the start of the line and files each lip by the metre,
and where those readings fall decides which lips it sees: cut at 10.6 m, the High Point run read a lip at 3,264 m
that isn't on the whole-metre line, braked for it, reached the flat before Colman Pool at 10.6 m/s instead of 17 and
sank.

The West Seattle run was asked to pass C&P Coffee, but C&P stands on the ridge west of the Fauntleroy
valley: from the valley the run would climb at least 8 m, 25 m at about 14° in the engine, steeper than the
skier can skate. The run passes Morgan Junction instead, 750 m south of it. It enters Lincoln Park at its
north-east corner, where the lawn meets Fauntleroy Way without the bank that edges the rest of the park
(17° in the engine). It follows the trail along the bluff top and the path down the bluff, and leaves the
path for its last 20 m drop to come round under the trees to Colman Pool's south end. A pond skim needs
speed (see Playing). After 73 m of flat the skier meets the water at 12.2 m/s, skims 29 m up the pool
to 7.7 m/s and steps up over the west edge onto the deck. Then it rounds the north shed, goes south along
the shore path and the beach below the Fauntleroy Cove houses to Cove Park, up the park's path to
Fauntleroy Way, along the ferry dock and over the transfer span onto the ferry's car deck, where the run
ends at midships.

| Run | Drop | Length | Steepest 100 m | Route |
|---|---|---|---|---|
| First Hill to Smith Tower | 104 m | 1.3 km | 24° | Down James Street from Broadway, past Smith Tower on Second Avenue, to Pioneer Square |
| Pike Street to the piers | 84 m | 2.1 km | 27° | Down Pike Street from Broadway to the Market, along Pike Place, through the North Arcade, over the Desimone Bridge and across MarketFront, then down the Overlook Walk and the Salish Steps |
| Queen Anne to the Needle | 68 m | 1.7 km | 26° | From Kerry Park down Queen Anne Avenue (the Counterbalance) and Warren Avenue into Seattle Center, past the International Fountain to MoPOP at the foot of the Space Needle |
| Beacon Hill to the stadiums | 50 m | 2.7 km | 18° | From the Jose Rizal Bridge by Dr. Jose Rizal Park down the South Lane Street steps and Dearborn Street, between T-Mobile Park and Lumen Field, along Lumen Field and King Street to King Street Station |
| Phinney Ridge to Gas Works | 98 m | 3.4 km | 20° | Down Linden Avenue to the Fremont Troll, under the Aurora Bridge and along the Ship Canal to Gas Works Park |
| Red Square to Husky Stadium | 32 m | 1.4 km | 10° | From the Quad's cherry trees through Red Square and down Rainier Vista, then along Husky Stadium's west side to the UW light rail station |
| Volunteer Park to Lake Union | 130 m | 2.7 km | 20° | From the Water Tower out onto Prospect Street, north along 10th Avenue East and over its bridge at Roanoke Park, then down Roanoke Street over I-5 to the Roanoke Street Mini Park on the lake |
| Admiral to Alki Beach | 96 m | 2.1 km | 24° | From the Admiral Junction west along Admiral Way, down Lander Street and Lander Place to Alki Beach and along it to Little Liberty, the Statue of Liberty replica |
| Kinnear Park to Elliott Avenue | 99 m | 1.6 km | 25° | From West Highland Drive down 7th Avenue West to Kinnear Park's upper lawn, along West Olympic Place and West Roy Street, down 3rd Avenue West to Mercer Street, then West Mercer Place to Elliott Avenue |
| High Point to the Fauntleroy ferry | 109 m | 4.9 km | 25° | From the High Point library down Graham Street to Fauntleroy Way and Morgan Junction, into Lincoln Park at its north end, along the bluff-top trail and down the bluff path to skim Colman Pool, then the shore path and the beach to Cove Park, and along the ferry dock onto the car deck of the ferry in the slip |
| Discovery Park to Lawtonwood | 97 m | 1.6 km | 23° | From Fort Lawton's California Avenue along Washington Avenue, down a footway and its steps to Illinois Avenue, down that through the forest to Texas Way and Bernie Whitebear Way, then out of the park's north side down Lawtonwood Road |
| Interlaken ravine | 71 m | 0.6 km | 32° | Down Interlaken Drive East into the Interlaken Park ravine, then its forest footway to East Interlaken Boulevard |

The exaggeration factor is a single argument (`50_export_engine.py 3`). The
`*_x1`–`*_x4` columns in `data/out/courses.json` show how the slopes change with it,
measured on the engine ground.

### Building materials

Every ordinary building has a finish of its own (task V5), drawn by `building.gdshader` with the look of V3's James
Street (below). It comes from the building's class and ID, so it is the same on every build and on every wall of it.

| Class (`facade()` in `50_export_engine.py`) | Buildings | Finish |
|---|---|---|
| house | 106,923 | 33,479 with 2.55 m bays in stone surrounds, the rest painted, with 3.2 m bays |
| midrise | 163,958 | 58,612 brick with 3.9 m bays, 35,329 of them with segmental arches and the rest with square industrial panes; 51,409 in stone surrounds; the rest painted |
| curtain | 292 | coated glass with metal caps, 1.6 m bays and 4 m floors |
| blank | 3,653 | painted, no windows |

Masonry floors are 3.4 m. Windows show a room behind the glass up close, flat panes further off and their mean tone at
distance. A brick wall's openings are arched where the red of its facade colour is over 1.12 times its blue, before any
tint. The rooms' lights come on at dusk and in the morning (Seattle's light, below); `seattle.gd` keeps both
materials and `set_facade_light(lit_fraction, lit_energy)` sets them without walking a mesh. The hand-modelled landmarks (the 15 `_facade`
meshes) have a material of their own with `landmark` on: they keep the wall colours they were modelled in, without the lots' tints, brick and stone,
and since V19 their windows are the city's, with a recess, a frame and a room behind the pane.

**Presets.** The rooms behind the panes (`interiors`, a ray against a box for each pixel of a near window) and each pane's
tilt (`pane_wobble`) are on at Medium, High and Ultra and off at Low, which keeps the built scenes' flat windows
(`Settings.FACADE_DETAIL`, by the shadow quality that tells the presets apart). `houses_m` there is how far off the buildings under 25 m are drawn: 3.5 km on Low, 7 km
on Medium and 14 km, the length of the map, above, where every hill in sight then has its houses for 0.4 to 0.6 ms (RTX 4070 SUPER, 1080p). `Settings.apply_map()` sets them on the city
whenever a preset is applied, and `seattle.gd` sets them in `_ready()` so a city entering the tree under Low never draws a room.

**Class and ID.** `building_id.py` writes both into each vertex's UV. The ID is the OSM way, up to 1,568,982,153 here, and
for the 481 rows without one a number made from the centroid. A float32 holds whole numbers only to 2^24, so U has the
ID's low 16 bits and V the rest, times 8, plus the class. The lidar tiers of a tower share their footprint's ID, and an
OSM `building:part` takes the ID of the largest outline it lies in (56 rows), as does what the parts leave of an outline and
of an outline inside a larger one, so a remainder and its parts never split across two IDs. The export refuses a way at or over
the 0x60000000 where the centroid IDs start, and two buildings that come to one ID. `pipeline/test_building_id.py` (in
`tools/test_tools.sh`) holds both on fixtures: tiers, parts, nested outlines, relations, reordered rows, the range guard and
the encoding. The map's 276,295 building rows come to 274,966 distinct IDs, and the 236 tiles hold 274,826 of them, one
for each building in the table above. The landmark models replace every row of the other 140. Both counts were the same
before nested outlines were joined.

**OSM is close to the limit.** Its highest way here, 1,568,982,153, is 2.6 % below 0x60000000 (1,610,612,736), and OSM numbers
new ways upward. The first building in a newer extract at or over it stops the export with an error that names the way.
`building_id.py`'s `ASSIGNED` then has to move up or the UV's split widen. Moving it changes every ID made from a centroid.

**The window grid.** `game/scripts/facade_layout.gd` has its numbers and gives any wall's bays, floors and opening
centres. The walker climbs by it and the street kits are to hang on it. Since V19 the shader fits a building over 25 m its own bays, between the corners of each wall
("The rendering pipeline", below); under that it draws this grid. The shader and the CPU preview hold copies,
which `tools/check_copies.py` keeps equal. The grid counts from the world's origin, so a wall's normal has to be the one
Godot stores, in two 16-bit numbers: 0.00003 rad out moves a window 0.3 m on a wall 10 km away (`stored_normal()`).

**Cost.** The UVs take the buildings' vertices from 16 to 32 bytes, 191.1 MB to 382.2 MB over 11,942,623 of them, because
Godot's importer no longer compresses these meshes once they carry them. 47.8 MB of it is tangents, which the importer
adds to a mesh with UVs and this shader doesn't read. That is a known cost of Godot 4.7.2, not something to turn off:
`meshes/ensure_tangents=false` makes the importer compress the mesh's attributes, which quantises every integer UV to 16 bits and
corrupts every ID, and `meshes/force_disable_compression=true` still allocates the 32 bytes a vertex with the tangent bit set.
`50_export_engine.py` therefore writes `force_disable_compression=true` into each building tile's `.import` (`meshkit.pin_import()`,
whatever the importer's defaults are, and over the value an earlier build left), and `test_facades.gd` fails on a tile whose `.import`
lacks it or whose surface Godot compressed. The glbs grow from 414.0 MB to 509.7 MB, with positions, normals
and colours the same to the byte, and the scene's 236 building collision shapes are the same too.

Known limits: the finishes are drawn by lot, not surveyed. OSM's `building:material` picks a building's class and colour but
not its finish, so one tagged brick can get stone surrounds. The bricks are the 215 x 65 mm British size of V3's study.
Under 25 m the grid takes no notice of a wall's ends, so a corner can cut a window.

### The fall lines, ridden

The picker lists the six fall lines in the table above after the hand-picked runs and the event courses (Playing).
Until task F2 the export took every third 4 m cell of each trace, 1 m over the bare earth, and the ride test
never rode them. Ridden under its rules on `main` at 35291f0, 1 of the 6 passed on both riders:

| Fall line | Skis | Snowboard | Where it failed |
|---|---|---|---|
| High Point | timeout | timeout | against a house at 858 m, whose corner the line's chord cut; the breached trace also climbs embankments at 0.86 and 2.25 km, and 137 m from its end is the hump the survival stalled on |
| Uptown | timeout | timeout | against a 3.7 m building at its start: `40_courses.py` walls only buildings of 4 m and over |
| Capitol Hill | the start: 1.52 m EFH at 20 m | the start: a fall at 21 m, 5.05 m EFH; an 8.7 m/s hit | off the Volunteer Park water tower's mound, then falls down the 3× face at 0.9–1.1 km and two hits on a building at 1,512 m |
| Queen Anne | timeout | timeout | against a house at its start, which the trace's first cells cut |
| Highland Park | pass, 1 fall | pass, 2 falls | |
| West Seattle | a 16.7 m/s hit, 12.9 m off | a 16.7 m/s hit, 12.5 m off | off the bluff at 2.6 km: 64 m down in 50 m, 55–61° at 3× |

So `51_runs.py` now lays each fall line on the engine's ground from its trace (`fall_lines()`), as the least-cost
path over the engine's 2 m vertices from the summit to the shore within 25 m of the trace. A vertex within 1.5 m of a
building's footprint (any height; not a canopy open under it), on OSM water or on ground under 0.3 m over the Sound's
level is closed, and within 8 m of a footprint a step costs up to 3 times its length, since the autopilot strays up
to 5 m off a fall line on its steep pitches. A step costs 50 m for each metre it climbs steeper than 10°, and ten
times that on ground steeper than 25°, as K4's path search does (`r40_runs.py`; the rider's push still skates up 10°, it
steps up steeper ground at most 0.4 m/s of height, and ground over 25° holds faces the step-up stalls on, as
"Rideable" under Ski areas says). Ground steeper than 35° (over 6 m, or in a step to the next vertex, which
keeps a pit one vertex wide that the smoothing hides) costs ten times a step's length within 4 m of it, and on it 50 m
for each metre up or down: the hand-picked runs' steepest 100 m are 10–32° (`data/out/runs.json`). Where buildings close
the corridor (the trace cut through a block), or the path still drops over a cliff (a stretch over 35° with a step over
45° that drops 3 m, `Rider.EFH_CRASH`; or 1 m in the first 50 m, where the ride test fails a landing over 1.5 m EFH),
the corridor takes in a circle of 50 m round that place, then 100 and 200 m. A drop left in the first 50 m moves the
start below it. A climb over 2 m steeper than 10°, after 50 m that drop less than it rises, so that the rider meets it
at a skater's pace, ends the line at its bottom. The points are 2 m apart on the riding surface, every third
exported, as a hand-picked run's are. The trees on a fall line stay and the ground isn't groomed under it, so nothing
the hand-picked runs and the event courses ride moves (Verification). `51_runs.py --fall-lines` lays them alone, in
about 2 min.

| Fall line | Laid, of the trace | Off the trace, most and median | The corridor widened | Start and end | Skis | Snowboard |
|---|---|---|---|---|---|---|
| High Point | 3.74 km of 4.09 | 82 m, 4.0 m | round a block at 2.23 and 2.29 km (50 m), a 6 m drop at 95 m (100 m), a 47 m drop at 3.43 km (200 m) | ends 198 m short, at the foot of the last hump: 7 m up, at up to 20° | 372.3 s | 385.1 s |
| Uptown | 1.77 km of 1.78 | 90 m, 8.0 m | a 36 m drop at 125 m (200 m) | | 164.7 s | 168.4 s |
| Capitol Hill | 2.40 km of 2.21 | 110 m, 5.7 m | round a block at 1.62 km (100 m), a 6 m drop at its start and a 22 m drop at 0.88 km (200 m) | starts 18 m in, off the water tower's mound | 291.5 s, 4 falls | 284.0 s, 5 falls |
| Queen Anne | 2.40 km of 2.33 | 202 m, 6.0 m | a 3 m drop at 19 m and an 18 m drop at 1.0 km (200 m) | starts 46 m in | 225.2 s | 231.9 s |
| Highland Park | 2.34 km of 2.52 | 46 m, 8.8 m | an 8 m drop at 0.20 km, a 6 m drop at 0.57 km (50 m), a 6 m drop at 1.19 km (100 m) | | 267.3 s | 270.5 s |
| West Seattle | 3.10 km of 3.01 | 108 m, 4.0 m | a 6 m drop at 2.76 km, the bluff (200 m) | | 356.1 s | 369.2 s |

Every one now passes on both riders, 12 of 12: at most 5.6 m off the line (Highland Park, and Capitol Hill on the board), no hit over
5.7 m/s (a trunk, on Capitol Hill on the board), and in the first 50 m no fall and no landing over 0.44 m EFH. Every line ends on
ground 0.31–6.48 m over the Sound's level, and none sinks. Their figures in the table at the top of this section are
still the traces'.

Known limits:

- **They aren't steepest descent all the way down.** Round a cliff the path goes where the corridor's circle lets it:
  Queen Anne's leaves its trace by up to 202 m round an 18 m drop at 1 km, and each line keeps a median 4–9 m off its
  trace. The costs and the circles' sizes were chosen by riding these six, not measured, and a new trace (from new
  lidar, say) can need them looked at again.
- **Capitol Hill still drops over four faces.** Its corridor finds no way round 21.5 m at 800 m, 4.6 m at 1,113 m,
  11.0 m at 1,294 m and 7.5 m at 1,337 m (on the engine's ground, 3×), where the rider falls 6 times on skis and 5 on
  the board, landing at up to 6.9 m EFH, and gets up each time.
- **High Point stops short of the shore.** It ends at the foot of the 7 m hump behind Lowman Beach that the board
  stalled on, and the 198 m beyond it, to the water, are left out.
- **Queen Anne starts on a pitch.** Moved 46 m in, below a 3 m drop, its start falls 28° over its first 12 m, steeper
  than the heli's 25° (`Heli.SAFE_SLOPE_DEG`), so a heli drop to it lands 17.9 m away (`test_heli.gd`). The ride test's
  start there lands at 0.67 m EFH.
- **A best time stays with the name.** `ride.gd` keeps best times by course name and the six keep theirs, so a best set
  on a fall line before F2 stands against the new line, which the game measures 5 % shorter (High Point) to 13 % longer (Capitol Hill).
- **Distances measured on the old lines.** The biathlon's table below (Biathlon) puts Hiawatha Playfield 63 m from the
  West Seattle fall line, as `biathlon_range.py` measured it before F2, and `events.json` says the same of the
  survival's gate. In plan the gate stands 86 m from the new line (80 m from the old one).

### Forest runs and boughs

The last two runs go through the city's forest, where the other ten pass mostly street trees. Counting the
lidar trees within 10 m of each line:

| Run | Trees per hectare | Conifers | Median height |
|---|---|---|---|
| Discovery Park to Lawtonwood | 41 | 75 % | 27.6 m |
| Interlaken ravine | 51 | 52 % | 25.0 m |
| The other ten | 16–36 | 3–43 % | 8.7–17.6 m |

These are the crowns the watershed can separate from the canopy (the table above), not every stem in the forest.
The task named four forests, and the ride test and the engine's ground chose between them:

| Line tried | What it met | Kept? |
|---|---|---|
| Interlaken Park's ravine, to East Interlaken Boulevard | No walls, 0.1 m of climb; two falls where the footway drops 40–50° onto the boulevard's bench, which R5 found were `groom`'s shelves and graded away, leaving 0.3 m of climb, 0.8 m since F3 kept a hollow in the footway (Vertical exaggeration) | Yes |
| Discovery Park, Illinois Avenue and Lawtonwood Road | No walls, 7.6 m of climb (7.2 before task F3), no falls | Yes |
| Discovery Park, on to North Beach down the North Beach Trail | Its flights are 40–55° at 3× relief: on skis three falls and stuck at 1361 m, on the board three falls and off course at 1305 m | No |
| Discovery Park, a straight line down that bluff | 56–66° at its steepest, on all 54 lines tried | No |
| Schmitz Preserve's creek trail | 53 walls and 125 m of climb: the trail rises and falls beside the creek, three times as much in the engine | No |
| Seward Park's forest, on the peninsula's top | 0.8° at its steepest over 100 m: nothing to ride down | No |

A skier used to pass through a small conifer's boughs. The drawn tree's lower tier starts 0.16 of its height over
a base sunk 0.3 m, so a 5 m conifer's rim is 0.5 m over the snow and about 3 m from a trunk collider that
was all there was to hit. `pipeline/boughs.py` now gives each conifer under 6 m a second cylinder round its trunk,
and `tree_collision.gd` streams them with the trunks:

| Map | Conifers | Under 6 m, with boughs | Cleared off the run lines |
|---|---|---|---|
| Seattle | 343,404 | 4,036 (1.2 %) | 1 |
| Mt. Baker | 202,253 | 19,818 (9.8 %) | 129 |
| Stevens Pass | 211,854 | 11,459 (5.4 %) | 132 |
| Crystal Mountain | 564,735 | 28,095 (5.0 %) | 257 |

The city has few because `35_trees.py` keeps tops of 5 m and more, against the ski areas' 4 m (`r30_trees.py`).
The collider is a cylinder rather than the drawn cone because that cone rises about 44° on a 5 m tree with a
3.2 m crown, which the rider takes for snow (`floor_max_angle` is 55°) and would ride up. A cylinder's side is a wall
from the snow up, and the rider meets it by the crash rule of every other wall: stopped at 5 m/s, down at 12
(Verification). It has half the drawn radius, 1.2–1.8 m in the 5th to 95th percentiles, since a bough's tip bends and
the skier gets in among them before the thick limbs stop it. It stands as tall as the trunk's collider, half the
tree, so a jump can clear it. The autopilot steers round it as it does a trunk. A city run clears a small conifer
whose drawn crown its line passes under, which keeps the line about 1.6 m from the collider. A ski area clears
those within 12 m of a line, the ride test's limit on how far a rider strays, since a piste is cut and brushed.
With only the crowns cleared there too, riders thrown off Crystal's steep bands met boughs 3.8–7.4 m from a line,
and on the board Northway Bowl lost 9.1 m/s to one and failed. The wider clearing also took out the two 5 m trunks
Crystal's skier used to hit, on Bear Pits and Northway Bowl. The records come from the conifers' instance buffers,
so they hold exactly the trees that are drawn. No ride in the last gate touched a bough.

`test_tree_collision.gd` reports what they cost: the frame time riding 500 m through each map's densest tile of
them, 2,400 frames with the boughs and 2,400 without, in turn, casting what the autopilot casts and moving as the
rider does. Headless there is no drawing, which colliders don't add to. These ran in the strict gate at a load of 4–8 on 12 cores:

| Map | Boughs in the tile (at most live) | The node's `update` p99, without / with | Frame p99, without / with | `fill_now`, without / with |
|---|---|---|---|---|
| Seattle | 60 (14) | 0.092 / 0.098 ms | 0.292 / 0.288 ms | 0.9 / 1.2 ms |
| Mt. Baker | 2,492 (847) | 0.110 / 0.139 ms | 0.300 / 0.323 ms | 1.3 / 2.0 ms |
| Stevens Pass | 1,655 (814) | 0.115 / 0.125 ms | 0.302 / 0.327 ms | 1.5 / 2.2 ms |
| Crystal Mountain | 1,204 (330) | 0.132 / 0.151 ms | 0.320 / 0.338 ms | 1.4 / 1.6 ms |

The figure to read is the node's own `update` p99, of a 16.7 ms frame: at most 0.03 ms more with the boughs on a quiet machine, and 0.2–0.3 ms more at Stevens (0.445 to 0.774 ms) and Crystal (0.597 to 0.815 ms) at a load of 22–40. A frame's p99 is the machine's load, up to 4.6 ms at that load either way, so it says nothing of the boughs.

Known limits:

- Half the drawn radius is a judgment. Nothing measured it, and the lidar's crown is a watershed basin, not a
  measured crown (its median on these trees is 3.0–3.4 m). The crown equations a search found go by stem diameter
  ([BC's sapling allometry](https://datahub.bvcentre.ca/dataset/90d96d2d-8dd6-46f0-ac09-d604a35ac341/resource/8fbb420f-e64d-4bfb-aff3-e631ba4a6a06/download/05-07allometricseedlingssaplings-en4.pdf),
  [western Oregon's largest crown widths](https://ir.library.oregonstate.edu/concern/technical_reports/jd472x893?locale=de)),
  which the lidar doesn't give, so none was applied.
- Twelve metres either side of a ski area's line is the ride test's limit, not a piste's measured width, and it
  clears a glade's line as it does a groomed one. So the autopilot doesn't meet a bough at a ski area: a rider
  does only by leaving the line by about 10 m, and only the collision test rides into one. The city's forest
  runs keep theirs.
- The frame times above are from a loaded machine, without drawing. `bench.gd` needs a display for the rest.
- A conifer of 6 m or more keeps only its trunk, as the task asked, though its rim is within reach of a rider 1.7 m tall
  until about 12.5 m: 8.1 % of the city's conifers, 19.5 % of Baker's, 11.7 % of Stevens' and 20.3 % of Crystal's.
- Boughs are as rigid as a wall. A real one gives, slows the skier and drops its snow. The rider stops dead or
  crashes, and a rider who comes down on the cylinder's flat top can stand there.
- The classifier reads about 3 in 10 of the city's street conifers as deciduous (Known limits, below), and those
  have no boughs.

### Street spots

`tools/build_scene.gd` places the spots of `street_spots.json` on the engine ground (`scripts/spots.gd`,
saved as `assets/spots/spots.scn`, 1.6 s):

| Kind | In the game | Placed | Too steep on the engine ground | Of those, rideable at true scale |
|---|---|---|---|---|
| Rails (stairway handrails, OSM handrails) | A 5 cm bar 0.9 m over the ground, on posts every 2 m; group `rail` | 941 | 631 | 570 |
| Stair sets without a rail | A marker: the terrain is the stairs; group `stairs` | 807 | 542 | 515 |
| Ledges (0.25–1.2 m), 48 of them found on plazas | A 0.4 m concrete box; group `ledge`. The 5 that are rows of blocks are markers | 418 | 32 | 23 |
| Walls | A 0.3 m box; group `ledge` | 470 | 114 | 81 |
| Banks | A slab from the bank's top to its foot; group `bank` | 11 | 4 | 4 |
| Skateparks | A marker; group `skatepark` | 21 | | |
| Gaps | A marker with the line from lip to landing: the terrain is the gap; group `gap` | 8 | | |
| Wallrides | A marker along the run-in: its `wall` spot is the wall; group `wallride` | 3 | | |
| Banks to walls | A marker: the terrain is the bank; group `bank_to_wall` | 1 | | |
| Roof drops | A marker along the foot of the edge: the building is the roof; group `roof_drop` | 637 | | |

Each spot carries its id, kind, name, OSM ids and the pipeline's line as metadata, with the line it was
placed on and its drop and pitch on the engine ground. Its collider is on the rider's layer and on a layer
of its own (8), so a query can find spots alone. Spots stand on Terrain3D's 2 m grid, not on their line's
own heights, which lie 0.29 m under to 0.39 m over the grid (10th–90th percentile). A rail's bar is 0.9 m
over the ground (IBC 1014.2: 34–38 in), a free-standing wall its measured height. A retaining wall's line
runs along its upper side, so its box is flush with the upper ground (a 5 cm coping) and drops to the lower.
The 30 rails on decks and bridges keep the lidar surface's line.

A spot's pitch is the steepest over 4 m (two grid cells) along it. A rail, stair set, ledge or wall steeper
than 40° is flagged (meta `rideable` false, with `why`): no stair is that steep, since the steepest the US
codes allow is 7¾ in risers on 10 in treads, 37.8° (IRC R311.7.5). A bank steeper than 45°, the top of a
skatepark bank, is flagged too; beyond that it is a wallride. Flagged spots are placed all the same, so a
skier still meets them. The exaggeration made almost all of them: 1,193 of the 1,323 are within those limits
at true scale. The Blaine Street Stairs drop 53 m at up to 33° in reality and 158 m at up to 63° in the engine.

Left out: 89 walls and 2 ledges OSM puts on a bridge or deck (`layer` 1 or more, or `bridge`), most on I-5's raised
lanes. The ground model runs under the deck, so their lidar heights, 5–14 m, were mostly the deck's: Freeway
Park's three read 13.0–15.7 m on its lids over the freeway. They are `lidar-unverified` at 3 m at most. One
skatepark of 22 lies outside the lidar. Wherever a spot comes within 3 m of a hand-picked run's line (the
autopilot keeps within 2.4 m of it), between 0.5 m under the line and 2.2 m over it, the stretch is cut
out. Three rails lose 1–15 m, on the Red Square, Kinnear Park and Admiral runs, and an 11 m rail on Red
Square's run is gone. With the spots in place the ten runs still ride 10/10 with no hits.

`docs/STREET_SPOT_REFERENCE.md` (S6) checks the finder against 23 Seattle spots from written
sources (Seattle Met, Daily Hive, skatepark listings, OSM names). S6 found 20, 2 with the wrong dimensions
and 1 missed; since S7 all 23 are found, and `56_street_spots.py` re-runs the table each time
(`known_spots`). The finder reads skateparks straight from OSM, so their rows are found by construction and
the count is not its recall. Its rules for what has an OSM line or a lidar shape, with their measurements in that
document:

- **Plaza ledges.** A granite ledge has no OSM tag, and `dsm_1m.tif` takes the highest return within 1.41 m of a
  cell, so S7's rule on it read 27 of its 66 lines as real and couldn't separate Westlake's fountain from what
  stands beside it. S8 reads USGS's full-density returns over the plazas instead (about 20 first returns per m²; 1,450
  tiles of 50 m, 205 MB, under `data/raw/ept_tiles`, about 5 tiles a second the first time, then offline). On a 0.5 m
  grid of last returns, cells 0.25–1.2 m over the local ground make lines. A line at least 4 m long is a ledge if its
  returns hold one level band on at least 80 % of its length, with no gap over 1 m, a face on both sides, few returns
  halfway up those faces and little else low around it. A second pass finds straight rows of thin blocks. 48 lines,
  4.0–45.3 m and 0.33–1.15 m, 5 of them rows (`broken: true`), and the game places a row as a marker since a box along
  it would stand across its gaps. **Read by eye against the returns, 18 of a sample of 23 hold one level top, under
  the task's bar of 20.** Two more are arguable and counted false, and the rule was tuned on draws that held at least 18
  of these 23, so the figure is more likely high than low: of the 5 it hadn't seen, 3 are real. At Westlake the rule finds
  the row S7 saw beside the fountain, 14.2 m at 0.57 m, but on the returns it's blocks about 0.7 m long every 2 m, not
  the long granite ledges the listings describe, and it loses S7's curved seat wall. Sidewalks stay out: this doesn't
  tell a ledge from a garden curb.
- **Free-standing wall heights.** With no `height` tag, a wall reading over 3 m takes the 20th percentile of the
  lidar surface over the ground, since crowns, roofs and decks only read high. If that differs from the median
  by over 1 m, or the wall is under canopy, or on a deck, it is `height_from: "lidar-unverified"` and capped at
  3 m. Placed walls over 3 m fall from 206 to 38, the tallest from 101.0 m to 12.2 m, and against the 14 walls
  OSM gives a height the median absolute error falls from 0.54 to 0.26 m. Two of the three walls this drops are
  the ship canal's seawalls at the Montlake Cut, whose tops are about level with the path.
- **Stairways across a street.** Flights of one OSM name up to 45 m apart stay separate spots (a merged Howe
  would lose its rail) and each carries the whole stairway's figures in `stairway`. The Howe Street Stairs
  cross Lakeview Boulevard in a 39 m gap: 3 flights, 365 steps against 388 published, 65.1 m, a 0.168 m riser
  on the published count. No rail or stair set moved.

S8 added five kinds, each sampled on the same returns by `57_verify_street_spots.py` and read by eye against a test
written down before the draw (`street_spot_labels.json` holds each reading). Precision here says the returns show the
thing, not that it can be ridden, and an agent read them with no photographs:

| Kind | Rule | Found | Read | Real |
|---|---|---|---|---|
| Plaza ledges | Above | 48 | 23 | 18 |
| Gaps | Walkways 3–10 m apart across a road, the lip's ground climbing 0.5 m from the road and level beyond, the landing 0.5 m lower, the air clear on the returns | 8 | 8 | 7 |
| Wallrides | A `wall` spot 2 m or more over a walkway along its foot for 6 m of hard, clear ground, read from that foot on the returns | 3 | 3 | 2 |
| Banks to walls | `banks()`' test up to a footprint or `wall` line, a plane of single returns with a wall rising from its top | 1 | 1 | 1 |
| Roof drops | An edge of a roof 2–5 m over its foot and about flat, with 4 m of clear, nearly level landing on a walkway or hard open ground | 637 | 23 | 23 |

There is no rule for flat bars. One ran for a day: `barrier=handrail` whose ground varies under 0.3 m along it found 5, and
none showed as a level bar on the returns, so the owner dropped it on 2026-11-03. Those 5 stay the ordinary rails they
were, so no rider sees a change. All 8 gaps are a residential sidewalk above the road's far side, and no source names
one. Most walls have no OSM walkway on their foot, so 3 of the 179 that could qualify have a run-in. One bank to a wall
is no precision: of 19 candidates near buildings, the other 18 aren't planes on the returns. Roof drops are geometry:
a low roof with room below it, 85 on a walkway and 552 on hard open ground, with nothing to say a rider can get up
there. The markers add no collider.

S8's colliders differ from S7's in plaza ledges only, 43 added and 66 gone, the nearest 16.1 m from a run's line and
16.3 m, so the cuts above are unchanged and `features.json` is byte-identical. Ridden in sequence on the same code, S7's
spots against S8's, 10 of the 13 courses on skis and 11 on the board match in every field, with the same falls and no
hits. The rest moved by at most 0.95 s, the Admiral Way cross on the board, which gained a 4th landing. No changed collider
is within 2.3 km of it or 1.4 km of High Point, the others that moved, so then, as in S7, a change in the spots could shift a
sequence's timings with no spot in reach.

That was before T4 (What rode before a ride), and neither moves now. Ridden on `main` at `479aa00` (task G7: `tools/ride_trace.sh`
and `test_runs.gd --order`, compared tick by tick with `tools/ride_compare.py`):

| Ride | Skis | Board |
|---|---|---|
| The Admiral Way cross alone, on S8's spots | 112.43 s, 3 landings, no fall | 117.95 s, 3 landings, no fall |
| The cross second in the city's sequence, after Lumen Field | the same on every tick | the same on every tick |
| All 15 city courses in sequence, with `main`'s spots from before S7 put back | 15 of 15 the same on every tick | 15 of 15 the same on every tick |

The spots put back are the `street_spots.json` that `main`'s data held until #73's rebuild: 2,715 spots then against 3,409 now, of
which, by kind, OSM ids and first point, 711 are new, 17 gone and 976 changed, and 2,623 placed against S8's 3,317. Only
`seattle.tscn` was rebuilt for it, and its terrain came out byte for byte the same. So on this code the cross rides alike alone,
after Lumen Field and among either set of spots, and its 4th landing and 0.95 s can't be read again. Why they came stays inferred.
Before T4 a ride began on the floor and contacts the last ride left in the engine, and the order Jolt meets contacts in follows the
bodies' history, which a different set of spots changes (#68's review guessed the physics server meeting a different set of
bodies). With that state cleared, the other set of spots moves none of the 30 rides.

Admiral to Alki Beach's part on skis is unattributed. On #73's rebuilt data it rode 1.45 m apart from `main`'s old data from 76 s
in, while that branch's code on the old data rode as `main`'s did, so #73 put it to R4's or S8's data without finding which. It
isn't the spots now: with the old ones put back it rides 216.63 s with no fall, the same on every tick, and on S8's it rides the
same alone as after Volunteer Park. Nothing else in that rebuild comes near it. Its line is the same; none of the 1,544 height
cells that changed is within 1 km of it, the nearest being 5.1 km off; the nearest tree tile that gained or lost a tree is centred
3.9 km off; and the nearest changed spot is a ledge 28.7 m from its finish. The old ground back in place, R4's and F1's grading
together, would take a second rebuild, of the terrain, and G7 stopped at one; #73's own code, from before T4, wasn't ridden either.
What rode before it, carried as above, fits, and is inferred.

A failed read of the full-density returns is tried again (S9, `returnkit.py`), since one stopped a rebuild at about 700
of 1,151 tiles on 2026-11-03 and the host answered seconds later. A tile gets 5 tries, about 2, 4, 8 and 16 s apart, 30 s
in all, each wait 25% either way so that the four fetching threads don't come back together. Each try builds a new
pipeline, and tiles are still written whole, so a failed try leaves nothing on disk. Only a failed read is tried again,
told by PDAL's words, which `pipeline/test_returnkit.py` (the gate's `returnkit` step, about 1 s) asks PDAL for against a
server on loopback: `Could not read from` for `ept.json`, a hierarchy page or a data tile, and `Error reading tile` for
a tile cut off part way, which arbiter, PDAL's HTTP layer, passes on as a short file. A proxy that answers `CONNECT` with
403, as a stand-in for a host the sandbox denies, reads the same way at once. A tile that still fails stops the step,
naming the tile and `s3-us-west-2.amazonaws.com`, and a re-run resumes from the tiles on disk.

Known limits, read on that loopback server. Nobody has re-run a real outage. A body cut off past the LAZ header, tried at
30%, 60% and 95% of a tile, hangs `pipe.execute()` with the CPU idle, so no retry sees it and the step waits until it's
killed; it was still waiting after 300 s at 60%. A 404 reads the same as an outage and takes its 30 s. Arbiter already
tries a 5xx 9 times over 255 s, so a host answering 503 for good stops the step after about 22 min at `ept.json`, and
40 min or more at a data tile, which hadn't come back from one read in 500 s. `gaps()`, `wallrides()` and
`banks_to_walls()` still fetch one tile at a time. They read 67 tiles outside the plazas' prefetch of 1,151, about 40 s
more on an empty cache at `prefetch`'s 5 tiles a second over four threads. Collecting their boxes first means splitting
three loops, prefetching their whole area is a box of up to 240,000 tiles, and walking the rules twice adds their
100 s of tests to every rebuild.

### The spot book

The street spots are the city's collectibles, as SSX 3's crystals are its peaks' (`docs/GAME_LOOP.md`, section 3).
`scripts/spot_book.gd` records them. A spot is found the first time the rider grinds it, rides its wall, or is on
the snow within 3 m of its line in plan (the autopilot keeps within 2.4 m of a line), between 3 m over its top and
3 m under its foot, so a deck overhead doesn't count. The first find shows a line on the HUD: `Spot found: rail,
Howe Street Stairs   13 of 1,319`. The set goes in the career file as `found` straight after the physics step (Saved files), each spot under a key with the Unix
time of its find and how it was found (`grind`, `wall` or `pass`), which the city's goal can count apart (Goals that open the next map). The key is the spot's kind and its
smallest OSM id, as `rail:311211010`, since a spot's id is only its place in a list sorted by height and S8 moves 947 of them;
a spot with no OSM id, or a plaza's ledge, which shares its plaza's id, adds its end rounded to 2 m (`Spots.key_of`). Finds under
the autopilot count, as its best times do, and Q2's goal counts them too. The picker shows `Spots found 13 of 1,319` under its title and, on a run's line, `spots 1 of 5`: how many of
the spots within 25 m of that line in plan are found. It writes nothing to the rider, and it watches only the rider
you ride, not a heat's others.

Only spots with meta `rideable` true count. On the current `street_spots.json` that is 1,319 of the 3,317 placed:

| Kind | Placed | In the book |
|---|---|---|
| Rails | 941 | 310 |
| Stair sets | 807 | 265 |
| Ledges | 418 | 381 |
| Walls | 470 | 356 |
| Banks | 11 | 7 |
| Skateparks | 21 | 0 |
| Gaps, wallrides, banks to walls, roof drops | 649 | 0: markers, with nothing to grind or ride |

Both counts come from the map, not from the code, so they follow a rebuilt `street_spots.json`.

A spot a run cut back counts by what is left of it: the book reads its `placed` lines, not the `line` it started from.
A stair set has no collider, so it is measured from its pipeline line. A wall ride's record carries the id of every spot
it rode, in the order it met them (`spot_ids`), as a grind's carries its `spot_id`: the rider adds a spot's id as the ride
starts on its wall, at each frame's wall, and round a bend it follows (task I8). The `collider` it also reports is
`collider_name()`, which reads `Seattle/Spots` for every spot, so it can't tell them apart. Before I8 the book cast its own
ray at the wall as a ride began and kept that one spot until the ride ended, so a ride round a corner onto a second
spot's wall found only the first, and a ride too short to count (0.15 s) left its spot in the latch for the next ride to
be credited with. `test_spot_book.gd` rides two walls of made spots 1,500 m up, the second turned 20° in from the first:
both are found.

Known limits:

- **Half the book is out of reach of the runs.** Of the 1,319, 32 lie within 25 m of any of the 21 courses, 87 within the
  60 m that puts a rider back on the line, 165 within 150 m and 397 within 500 m. So `docs/GAME_LOOP.md`'s goal of half
  the spots (660) gave way to more than 30 % of the 1,310 the free ride can reach, 394 (Goals that open the next map).
- **A run rarely finds one on its own.** S1 clears spots from a hand-picked run's line out to 3 m, the same as the
  book's reach. The autopilot finds none on the Admiral Way cross (no rideable spot within 3 m of its line), Admiral to
  Alki Beach or Queen Anne to the Needle. On those a player has to leave the line to find one.
- **Skateparks aren't in the book.** They carry no `rideable`, and their line is one point.
- **Banks are measured from the line down their middle,** and a slab is up to 10 m wide, so the edge of a wide one can
  be out of reach.
- **A key follows its OSM way.** A rebuild that drops a spot leaves its key in the file, not counted, and a key with a place
  in it moves if the finder moves that end across a 2 m line.
- **The city's goal reads it** (task Q2). Ski areas have no spots, so their picker shows no count and their goals ask for none.

### Street sites

Where a wall can carry a shop front or a porch, and a roof a chimney, is data beside the city (task V14), which the street
kits ("Street kits (V7)", below) read as the game runs. `pipeline/57_street_sites.py` (80 to 146 s)
runs last in `make city` and writes only `game/assets/street_sites/`: one JSON file per 1,024 m tile (16 by 16 of the 64 m
cells), `index.json` and an empty `.gdignore`, which keeps Godot from importing the folder's JSON as resources. It is generated
data like the building tiles, so git ignores it: `make city FROM=57` builds it alone. A run leaves alone each file whose bytes
are already there. Seattle has 222,428 sites on 140,910 buildings, and 141,158 roofs, in 51,280 cells packed into 396 tiles:
137.3 MB, 132 MB on an APFS disk.

**A candidate** is a stretch of outside wall whose middle looks straight at a street, within 24 m and 28° (the reach of V3's
ray), with no building between. A wall is cut into stretches of 8 to 16 m, `CORNER_M` (0.4 m) short of its corners. The walls
are the ones `50_export_engine.py` extrudes, the ground is the engine's, and the streets, kerbs, paths, gates and entrances are
OSM's. Each of the 460,379 candidates is a site or is counted once, under the first of these that rules it out:

| Reason | Candidates | The rule |
|---|---|---|
| `replaced_row` | 614 | A row in the manifest's `replaced_building_rows`: a landmark stands there instead |
| `hanging` | 766 | `HANGING`: a roof on posts, a carport or a skybridge |
| `upper_tier` | 2,851 | A part with at least 80 % of its plan inside a wider footprint: its wall shows only over the lower roof |
| `facade_landmark`, `landmark_model` | 5, 8 | Within 3 m of a landmark's walls: the `_facade` nodes, and the other models |
| `secret_door`, `secret_hole` | 5, 4 | Within 6 m of a door in `secrets.json`, 3 m of the last 15 m of line to it, or 3 m of a hole or lowered vertex |
| `street_spot` | 604 | Within 2 m of a spot's line, or on a skatepark's area |
| `feature`, `bus_stop` | 0, 4 | Within 2 m of a built feature, or 15 m of a stop in `buses.json`: `STOP_RADIUS`, `game/scripts/maps.gd:22`, where the game offers the bus (`tools/check_copies.py` keeps the two equal). No feature comes that close; no site's middle is within 15.6 m of one of the 3 stops |
| `course` | 189 | Within 6 m of a course's line, the width `groom` levels and blends |
| `gate`, `entrance` | 150, 1,600 | Within 3 m of an OSM gate, or 1.5 m of an OSM entrance |
| `intersection` | 2,639 | Within 1.5 m of a crossing, or inside the corner of a junction's pavement and 3 m past it |
| `path`, `barrier`, `water` | 891, 233, 13 | On a footpath (a sidewalk is not one), stairs or a cycleway; on a fence or wall; on water or at the Sound's level |
| `missing_data` | 440 | No ground there: all are off the map's edge |
| `short_wall` | 153,984 | Under 4 m between corners. Pieces under 2 m aren't candidates |
| `unsupported_corner` | 2,113 | Another building in the 1.6 m in front of it, or an end where the ground falls below the wall's foot |
| `narrow_sidewalk` | 21,114 | Under 2.82 m to the kerb: V3's deepest piece (1.6 m) and the 48 in (1.22 m) that [PROWAG R302.2](https://www.access-board.gov/prowag/technical.html) keeps clear for walking |
| `steep` | 47,639 | Over 40 % on the engine's ground, along the wall or away from it: V3's limit for a drift, 1.6 m over 4 m |
| `buried_wall` | 262 | The roof of the footprint the wall was cut from is at or under the highest ground at its foot, at an end or in the middle, so there only a taller part on it shows, up to 0.6 m off the wall's line and in a colour and sometimes an ID of its own. Judged before `wall_top_y`'s lift below |
| `low_wall` | 1,822 | Under 3 m of wall over the ground at its higher end, counting a taller tier flush on the wall (`wall_top_y`) |
| `duplicate` | 1 | Within 1 m of another site that faces the same way |

**Four places**, as squares round a Godot point (x, z), from `90_preview.py --sites`:

| Place | Sites (uncertain) | Turned down | Roofs |
|---|---|---|---|
| James Street, 2nd to 5th Avenue: 300 m round (60, −780) | 98 (15) | 143: 38 steep, 26 upper tiers, 26 replaced, 25 narrow, 13 entrances, 7 intersections, 8 others | 20 |
| Houses, 19th Avenue East and East Harrison Street: 180 m round (1806, −2850) | 23 (4) | 35: 15 short, 8 steep, 7 narrow, 5 others | 20 |
| A dense junction, 4th Avenue and Pine Street: 260 m round (−460, −1685) | 138 (40) | 60: 24 narrow, 16 upper tiers, 10 entrances, 5 paths, 4 intersections, 1 short | 22 |
| A park's edge, Cal Anderson Park: 300 m round (920, −2345) | 101 (17) | 51: 32 short, 13 upper tiers, 2 entrances, 2 steep, 2 others | 27 |

**The files.** Metres in the Godot frame (x east, y up, z south), from the origin `index.json` gives in EPSG:32610. A site or
roof has one owner, the cell its `at` falls in: `floor(x / 64)`, `floor(z / 64)`, so −0.01 is in cell −1 and 64 in cell 1.
A cell's tile is `floor(cell / 16)` on each axis, the 1,024 m tiles of the trees and V12's `VisualCells.tile_of()`. A tile
file, `tile_<tx>_<tz>.json`, holds `format_version`, `grid`, `tile` and `cells`, which maps `"cx,cz"` to `{"sites": [], "roofs": []}`
for each cell in the tile that has either. `grid` is V12's coordinate contract
(`VisualCells.CONTRACT`), written whole into every tile and `index.json`, so `VisualCells.mismatch(file)` reads it from a `grid`
key: `schema_version` 1, `cell_m` 64.0, `origin_xz` [0.0, 0.0] and `units` "m". The layout of these files has its own
`format_version` (2, since each site has `face`), apart from the grid's `schema_version`; the UTM origin stays under `origin`.

| A site's field | What it is |
|---|---|
| `id`, `wall`, `roof` | Names made from the building's ID and the wall's or roof's place, so the order of the input doesn't change them. `roof` is null where that roof has no room, and `roof_cell` is the cell that owns it, often another one |
| `building_id`, `building_class`, `facade_rgba` | What the mesh carries: V5's 31-bit ID and class code (`class_codes` in the index), and the wall's colour with its style in the alpha |
| `building`, `street` | OSM's `building` value and the class of the street it looks at, to tell a shop from a house |
| `at`, `normal`, `width_m` | The middle of the stretch at the wall's foot, the way out of the wall (x, z), and the length usable |
| `face` | The normal (x, z, to 8 decimals) of the footprint's own edge at `at`, which is the mesh's. A wall here may bend by `FLAT_M` (0.1 m) and has one `normal`, but the shader counts an edge's windows along that edge from the world's origin, so 0.3 thousandths of a radian move them 0.3 m 1 km out. Give `facade_layout.gd` this one (task V7) |
| `wall_xz`, `wall_top_y` | The whole wall's ends (x, z, x, z) and the y of the highest roof on the wall at the stretch's middle: the building's own, or a taller tier standing flush on that wall |
| `slope_along`, `slope_out` | Rise over run of the engine's ground: from `wall_xz`'s first end to its second, and away from the wall |
| `clearance_m`, `sidewalk_m` | To the nearest kerb, up to 12 m, and to a mapped sidewalk's middle, null where none is within 12 m (100,688 sites) |
| `uncertain` | The clearance is within 1.5 m of the limit, as far as the lidar and OSM can differ (`config.py`): 12,240 sites |

A roof has `id`, `building_id`, `building_class`, `at` (the middle of a free circle, at the roof's y), `radius_m`, `area_m2`,
`free_m2` (1 m in from its edge and clear of the tiers on it), `tier` and every cell it covers, `cells` (60,484 cover more than
one). Only buildings with a site have them. 453 had under 12 m² free, 97 the hillside comes through or within 0.3 m of, and 7
are tiers `30_buildings.py` cut twice. `index.json` has `format_version`, `grid`, `shard_m` (1,024) and `tile_cells` (16), the
origin, the counts, `cells` (the number of them) and `tiles` as `[tx, tz, cells, sites, roofs, mask]`, and the SHA-256 of every
file read. It is written last, so a folder with an index is whole.

**The mask** says which of a tile's 256 cells have a site or a roof, so the index alone (45 kB) answers `has_cell()` for the
whole city without opening a tile. It is a 256-bit number as 64 lowercase hex digits, most significant digit first. Cell
`(cx, cz)` of tile `(tx, tz)` is bit `b = (cz - tz * 16) * 16 + (cx - tx * 16)`, so bit 0 is the tile's north-west cell, x runs
first and z by rows of 16. Bit `b` is bit `b % 4` of digit `63 - b / 4`, counted from the left:

```gdscript
mask[63 - (b >> 2)].hex_to_int() >> (b & 3) & 1
```

The last digit is cells 0 to 3 of the first row, and the first digit is cells 12 to 15 of the last. A digit at a time is needed
because the whole number is four times as wide as a GDScript `int`. The 396 masks have 51,280 bits set, one for each cell.

**For V7.** Read the index first. Where it is missing, or `VisualCells.mismatch(index)`, its `format_version`, its origin or the
shape of a tile's entry isn't what is expected, dress nothing and leave the plain facades. Sites from before V7 (`format_version`
1) are refused with a warning that names `make city FROM=57`. A tile that isn't listed has no sites, and neither has a cell
whose mask bit is 0: keep the masks in memory, keyed by tile, and answer `has_cell()` from them. Treat a null as unknown and
leave out what needs it: a site without a `roof` keeps its shop front.

**Checked.** `test_street_sites.py` (in `tools/test_tools.sh`, 2 s, no city data) breaks one rule at a time on a wall with
room for two sites and expects one to stay. It also covers a roof over a seam, both sides of zero, the tiles the cells pack
into, every bit of their masks, a stepped building and the wall a flush tier lifts, a wall that bends by 6 cm, a stop 14 m and 16 m from a front,
shuffled rows, a source under a `data/` that is a link or junction, and a folder that is a link into the main checkout (the link goes, the main checkout's files
stay; a second write leaves unchanged files unwritten and clears stale ones). On the
map, a separate script read the files back: no site is nearer than its limit to any door, hole, spot, stop or course, or to
a built feature's footprint (4.2 m at the closest), and none has a replaced or hanging row behind it. Two builds gave the
same bytes, and `seattle.tscn`, `heights.exr`, the terrain and the building, tree, spot and feature files hashed the same
before and after.

**Against the building meshes** (V5's export and these sites from one checkout, 2026-12-12), each site's middle was looked up
among the mesh walls within 0.15 m that face its way and stand at its height (from its foot up). All 222,428 sites have a wall
there with their ID, class and colour (100 %), 3,256 of them on buildings of several rows (setbacks and parts) and 9,558 on
buildings whose roof crosses a tile's edge, and under every one of the 141,158 roofs there is a mesh roof within 0.15 m of
its height with its ID and class (100 %). Before `buried_wall`, 39 of 222,475 sites didn't match: 8 with the ID and class but
another colour and 31 with no wall that near, all on a footprint whose own roof the ground had buried.

Known limits:

- **Most doors aren't mapped.** OSM has 3,588 entrances for the whole city, so a site can cover a real door nobody has mapped.
- **Kerbs are worked out,** from the street's class (`ROAD_WIDTH`, as the export paints them) or 10 ft a lane where that is
  wider, since few streets have a tagged width. `uncertain` marks the clearances that could be wrong for it.
- **Trees, poles and parked cars aren't looked at,** here or by the street kits, so a crown can stand before a sign.
- **Steep is the game's steep.** The 3× relief turns down walls on James Street that a real shop stands on.
- **A wall the hill has buried is left out,** not dressed: `buried_wall` turned down 262 candidates, 47 of them sites that
  `low_wall` had kept. One whose own roof is under the ground only at its ends or only in its middle is left out with them, and
  the lift of `wall_top_y` is for a wall whose own roof stands over the ground all along it.
- **Only the two bus stops in `buses.json` are kept clear,** not the 3,190 OSM maps.

### Built features

The terrain gives the city's runs no kickers, berms or big air, so `pipeline/features.py` (~20 s) designs
them as data in `game/features.json`. For each feature it writes the type, a frame and a profile. The
frame is a straight line from an origin along a bearing, or a hand-picked run's line from an arc length.
The profile is the top's engine height along the frame, and berms add a bank across it and, at their ends, the
street's own shape across the line (`camber`, below).
`tools/build_scene.gd` sweeps each profile across its width into a collider in the `feature` group. It is
on the rider's layer and a layer of its own (16), and closed down to 0.3 m under the lowest ground beside
it (`scripts/features.gd`, saved as `assets/features/features.scn`). A run that rides over a feature is
lifted onto it, a point every 0.5 m, 1 m over its snow, so the autopilot reads it like any other snow.

The three event courses of `docs/GAME_LOOP.md` are courses of their own (kind `event`), listed after the
hand-picked runs:
- **Lumen Field big air**, from its in-run's top to its finish.
- **Admiral Way cross**, the first 1,296 m of Admiral to Alki Beach.
- **Kinnear Park slopestyle**, the first 696 m of Kinnear Park to Elliott Avenue.

Each feature keeps clear of the buildings, the trunks left on the map and the street spots' colliders
(`data/out/features_report.json`).

Every jump is sized by its equivalent fall height (EFH, see Tricks, landings and crashes). Its landing
is shaped so that every takeoff speed in its range lands at 1.5 m EFH, McNeil et al.'s construction.
Here the construction flies with the game's air drag (0.5 m², standing) the way `rider.gd` flies: at
60 Hz, gravity, then drag, then the move. `game_loop_courses.py` has the drag-free version.

**The Lumen Field big air** follows `docs/GAME_LOOP.md`'s design, on the pitch's north–south axis (OSM's
outline). Its finish ends at the pitch's south end, on the field at engine y 8.48. It is 130.4 m long and
20 m wide:

| Part | Shape |
|---|---|
| In-run | 30°, 22 m of vertical, from 39.0 m over the field |
| Flat | 8 m; the in-run and the kicker are rounded into it at 12 m and 10 m radii, which leaves 2.6 m level |
| Kicker | 3 m at 25°; the lip stands 20 m over the field |
| Deck | 3 m under the lip, 20 m out to the knuckle |
| Landing | 17.4° at the knuckle, 28° 29.3 m from the lip, 38° at 41.1 m, then straight at 38° to the field 47.9 m out (rounded at 12 m) |
| Finish | 30 m, flat |

Shaped with drag, the landing holds 1.5 m from 14.4 to 18.35 m/s off the lip; the drag-free shape held it
from 13.9 to 17.7 m/s. Nothing on Lumen Field stands within 2.5 m over its snow, checked every 2 m. The
north stands under the in-run are at least 17 m below its top.

| Off the lip | Lands from the lip | EFH (`features.py`) | EFH in the game (`test_features.gd`) |
|---|---|---|---|
| 13 m/s | 17.1 m (deck) | 4.34 m | 4.34 m, a crash |
| 15 m/s | 22.3 m | 1.51 m | 1.55 m |
| 16.5 m/s | 29.3 m | 1.54 m | 1.47 m |
| 18 m/s | 38.6 m | 1.53 m | 1.50 m |
| 19 m/s | 45.6 m (38° straight) | 3.92 m | |
| 20 m/s | 49.9 m (finish) | 14.8 m | |

**Kickers and jumps** are step-down tabletops on the runs' lines. A kicker rises from the ground,
rounded into it, to its lip. A deck under the lip falls as the ground beneath it does. From the knuckle,
a constant-EFH landing runs down to the ground and is rounded into it. Each is sized, the way the big air
is, for the speed the course gives there: the autopilot's speed at the kicker's toe on the run without
the features (`test_runs.gd`'s trace), less the climb to the lip.
- **Soft band.** Every speed from a standstill to 2.5 m/s over that lands at 1.5 m EFH or less.
- **Deck.** Its drop puts a rider 2.5 m/s slower down on it at exactly 1.5 m, at the knuckle.
- **Takeoff and lip.** The takeoff is the steepest the site allows under a 3.5 m lip, from FIS's big-air
  minimum of 25° down in 5° steps. The lip is the lowest that keeps the landing over the ground until
  the band's top has landed.
- **Landing angle.** Slopestyle landings fall at most 35° and cross landings 30°.

Kinnear Park's slopestyle has three kickers and one jib. With S1's rail (spot 28) and stair set
(spot 1324) beside the course, that makes FIS Level A's six judged hits and three jump sections
(ICR 3102.3.3):

| Feature | Along the run | Takeoff | Lip over the ground | Deck | Speed at the toe → lip | Soft up to | Long |
|---|---|---|---|---|---|---|---|
| Kicker 1 | 349–375 m | 20° | 3.5 m | 1.1 m under the lip, 4.9 m | 11.3 → 8.5 m/s | 11.0 m/s | 25.9 m |
| Kicker 2 | 397–437 m | 15° | 3.25 m | level with the lip, 12.3 m | 15.5 → 14.3 m/s | 16.8 m/s | 39.8 m |
| Jib: a box on the upper lawn | 484–497 m | | 0.5 m, from a 3 m snow ramp | 10 m long, 1 m wide | | | 13 m |
| Kicker 3 | 558–584 m | 25° | 2.75 m | 0.95 m under the lip, 5.8 m | 12.2 → 9.8 m/s | 12.3 m/s | 25.7 m |

The kickers are 8 m wide. Admiral Way's cross has four berms, a rhythm section of rollers and two jumps,
as ICR 5102.1.2.1 asks:

| Feature | Along the run | Shape |
|---|---|---|
| Berm 1 | 365–465 m | 49° left turn, radius 93 m, banked 14.8° for 15.5 m/s; 8.5 m wide |
| Jump 1 | 540–584 m | 15° takeoff, lip 2.5 m, deck level with it 15.2 m; 18.6 → 17.6 m/s, soft up to 20.1 m/s; 10 m wide |
| Berm 2 | 638–730 m | 50° right, 83 m, 19.6° for 17 m/s; 10 m wide |
| Jump 2 | 739–780 m | 20° takeoff, lip 3.0 m, deck level 12.6 m; 16.9 → 15.4 m/s, soft up to 17.9 m/s; 10 m wide |
| Rollers | 795–938 m | four, 1 m high and 35.8 m long: a crest that keeps a rider at 25 m/s on the snow (23 m/s, the most the course gives there, and 2 more); 10 m wide |
| Berm 3 | 1,055–1,140 m | 37.5° left, 99 m, 20.3° for 19 m/s; 10 m wide |
| Berm 4, the Lander Place corner | 1,147–1,178 m | 42° right, 20 m, 22° for 9 m/s; 9 m wide |

A berm's bank is the angle at which its speed needs no sideways grip: tan(bank) = v²/gR, with R the
turn's mean radius. It eases in and out over 8–10 m at each end. Its inner edge sits on the ground
2 m inside the line, so the line rides 0.5–0.8 m up the bank, and the outer edge stands 2.2–3.7 m up.

**A berm's ends lie on the street across their whole width (task J2).** The street isn't level across, and a bank eased
out to 0° ends in a level top, which off the axis stood over the snow or under it. Now, as the bank eases out over each
ramp, `berm()` eases in the ground's height over the axis's, at points every 0.5 m across (`camber` in `features.json`),
and `scripts/features.gd` sweeps the top through them. It is 0 on the axis, so the line keeps its heights. A flat bank
can't do it, because the street's section bends: the best tilt through the axis is still 0.42 m off at berm 2's start and
0.50 m at berm 4's end. The furthest each end is from the ground, over it (+) or under it (−):

| Berm | Start, before (every 0.5 m across) | Start (every 0.1 m) | End, before | End |
|---|---|---|---|---|
| 1 | +0.77 m | +0.03 m | +0.52 m | −0.01 m |
| 2 | +0.85 m | −0.02 m | +0.15 m | +0.01 m |
| 3 | +0.35 m | +0.02 m | +1.22 m | 0.00 m |
| 4 | +0.31 m | −0.01 m | −0.65 m | +0.13 m |

Berm 4's 0.13 m is between two points, where a steep bank crosses its outer edge. On skis and on the board both of
Admiral's courses ride as before to the bit until berm 1 at 365 m. From there the cross takes 111.3 s on skis (111.6 s
before) and 115.0 s on the board (116.6 s), still with no fall and no wall hit.

**The streets' width.** From the line's snow out to each side, `features.py` measures to the first
thing in the way, every 10 m:
- a wall or bank that a level ray 1 m over the snow meets (terrain, buildings or models);
- a drop of 1.5 m;
- a trunk within 1 m of the cross line;
- a street spot's collider.

It looks at most 20 m each way:
- **Admiral Way** has a median of 27.5 m open, and 92 % of its 131 stations reach FIS's 20 m track.
  The narrow ones are Lander Place, 13.6–19.0 m from 1,140 m to the course's end, and a street tree at
  370 m (19.7 m).
- **Kinnear Park's course** has a median of 18.4 m, and only 13 % of its 71 stations reach FIS's 30 m
  (ICR 3102.3.1). The narrowest is 5.8 m, at 140 m above the steps, between the bank and a rail of the steps
  (rail 513) at the line. The park path at 210 m, 4.4 m between two trunks when task J1 last wrote these
  widths, is 7.1 m, a trunk on one side and the bank on the other. Its kickers are 8 m wide.

The autopilot rides the three event courses, under the gate's ride test:

| Course | Time | Mean speed | Wall hits | Falls |
|---|---|---|---|---|
| Big air | 9.4 s | 15.0 m/s | 0 | 0 |
| Cross | 111.3 s | 11.9 m/s | 0 | 0 |
| Slopestyle | 73.9 s | 9.7 m/s | 0 | 0 |

All three since I21, which reads no turn past a line's end, on skis on the city's ground since R7. Before I21 the big air
rode 9.93 s at 14.2 m/s, the cross 112.55 s at 11.8 m/s (111.45 s since, and 111.27 s since J2 laid the berms' ends on
the street) and the slopestyle 74.20 s at 9.6 m/s (73.93 s since); the 74.9 s this table gave was the slopestyle on F3's
ground, before R7 graded 7th Avenue West's sidewalk. On a checkout whose city scene predates F3 the big air and the
cross ride as here, tick for tick, and the slopestyle falls at 269 m, in 79.95 s before I21 and 79.60 s after.

The ten runs still ride 10/10.

Known limits:

- **Only takeoffs launch a rider who doesn't jump.** Ridden up a kicker, a jump or the big air, the rider
  leaves the lip along the takeoff: up the big air's kicker for 15, 16.5 and 18 m/s, it leaves at 25.0° and
  lands at 1.49, 1.49 and 1.51 m EFH (`test_features.gd`). The floor snap goes on holding it to the terrain,
  rollers and berms, so a natural lip doesn't throw it, and to a model, a deck or a roof while there is snow within
  the snap's reach (0.62 m) under where the velocity takes it; past a corner of one with none, it flies on as it rode
  (Tricks, landings and crashes, below; task I13). Letting every
  crest over 8° launch threw hops off the 2 m grid's seams at about 6 m/s, each costing speed at its landing:
  the High Point run came to Colman Pool too slow and sank at 3,362 m, and Pike Street and Volunteer Park
  each gained a fall. The rule holds across a whole takeoff, so a rider who comes down short on the
  big air's deck also leaves its knuckle in the air, not snapped down the landing (inferred, not ridden).
- **The landings assume no pop.** `rider.gd`'s pop off a lip (1.2 m/s, square to the snow) makes them
  harder: about 2 m EFH on the big air (`docs/GAME_LOOP.md`).
- **The speeds are the autopilot's.** A player who brakes less comes faster. Past each band's top, the
  EFH climbs: on the big air, 3.9 m at 19 m/s.
- **The capsule lands early.** The rider touches down on its 0.3 m capsule, 0.08 m before its soles would
  on 38° snow. The game lands within 0.2 m of where `features.py` predicts.
- **Berms are shape, not grip.** `rider.gd`'s edges take the pull across the skis on any slope, so
  a bank doesn't help a turn.
- **The rollers are gentle,** 1 m in 35.8 m, because they are sized to keep a rider at 25 m/s on the snow.
- **The profiles hold engine heights.** Exporting the terrain again needs `features.py` to run after it.
  `test_features.gd` fails if a feature's ends no longer meet the ground.
- **Kickers, jumps and rollers still end level.** They meet the ground on their axis alone. At a side edge the kickers' and
  jumps' ends stand up to 0.43 m over the snow, and the rollers' first 0.65 m (task J3).
- **No frame has been seen.** `capture.gd -- --features` renders each feature and the view from the big
  air's start; it needs a display.
