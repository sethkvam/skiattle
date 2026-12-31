<img src="assets/icon.svg" width="64" height="64" alt="">

# Skiattle

Seattle built from survey data as the map for an SSX Tricky–style
ski/snowboard/splitboard game, running in Godot 4.7 with the Terrain3D C++
extension. A skier rides twelve hand-picked runs against the clock (see Playing), and a bus
takes it to three ski areas built the same way, each its own map: Mt. Baker, Stevens Pass and Crystal
Mountain (see Ski areas).
See [docs/ENGINE_CHOICE.md](docs/ENGINE_CHOICE.md) for why Godot, and
[docs/GAME_LOOP.md](docs/GAME_LOOP.md) for the game planned on the map: SSX-style cross,
slopestyle, big air and freeride events on courses measured by `pipeline/game_loop_courses.py`.

## What's in the map

| Layer | Source | How |
|---|---|---|
| Ground (1 m master, 2 m in engine) | King County 2021 lidar, streamed from the USGS 3DEP Entwine point tiles (31 billion points; about 2.1 billion used) | PDAL: IDW of class-2 ground returns per 1 km tile |
| Water depth | NOAA NCEI CUDEM 1/9″ topobathy (NAVD88) | GDAL warp; used only where lidar has no ground and the cell is water |
| Buildings (276k) | OpenStreetMap footprints | Heights from lidar (DSM p90 − DEM p2); stepped towers split into lidar tiers (LOD1.5). Where OSM maps `building:part`s for only part of a building, the rest of its outline stays a footprint. Open-sided roofs, carports and skybridges (`building=roof`, `carport`, `bridge`) hang as slabs with the street open below them |
| Facades | OSM `building`, `building:colour`, `building:material` | `building.gdshader`: windows by floor (curtain wall, punched or blank), a finish from each building's class and ID (Building materials, below), snow on roofs |
| Space Needle | Its own lidar returns | Top house: lathe of the outer envelope per metre. Below it: three leg pairs on the bearings fitted to the leg returns, around a core |
| Seattle Great Wheel | Its own lidar returns (OSM has only a point) | Plane, centre, radius (27.8 m) and top fitted to the DSM |
| Volunteer Park Water Tower | Its own lidar returns, photographs, OSM entrances | Drum (radius 10.3 m), granite bands, eave and conical roof measured in the point cloud; arched deck windows, cornice and doorways from photographs |
| Lumen Field, T-Mobile Park, Husky Stadium, Climate Pledge Arena | Their own lidar surface; OSM outlines and pitches; NAIP, photographs and published sections | Bowls cut from the lidar. Wherever the stands step up more than 8 m, that step is an upper deck: its lidar top with a fascia lip overhanging the stands below by the published depth, over the lower rake and a back wall of suites. Under the roofs, the stands are sections from published figures. Video boards stand on their legs with the stands running on beneath. Roofs over open space are shells on the lidar, with the trusses and arches the lidar shows rebuilt in steel at their measured width. Each bowl and roof stretches by its own height. Pitches are painted from OSM, including T-Mobile's infield, mound and warning track. The arena is modelled from outside: its 1962 roof overhangs a glass wall, with the A-frame buttresses (`venues.py`) |
| 12 statues outside the venues | OSM points, photographs, published sizes and descriptions | Bronze figures posed from photographs: limbs by two-bone IK, torsos as hulls of elliptical rings, outfits and caps per statue. The Mitt, Vital Spirit and La Diab Pish are cut-out solids. Plinths span the engine terrain under them (12.4k triangles, `statues.py`) |
| Smith Tower, Columbia Center, Central Library, Pioneer Square pergola | Their own lidar; NGS SY4513 (Smith Tower's flagpole); photographs; published heights | Flat roofs traced from the DSM at each height level, with vertical walls: Columbia Center's ten terraces and concave faces, Smith Tower's base block. Smith Tower's pyramid is fitted to the DSM, with its glass globe on top. The library is 73 planar faces lofted from the lidar's profile of each street side, cantilevers included, with its diamond lattice painted on, and its doors open (see Secret buildings). The 1909 iron pergola at First Avenue and Yesler Way stands under maples, so its curved plan, flat top and cornice come from the full-density returns under their crowns; its twelve Corinthian columns, sixteen arches, glass vault and globe lamps from photographs (`downtown.py`) |
| Pike Place Market | Lidar; OSM; photographs; LMN and the City for what came after 2021 | The Main and North Arcades, the Corner, Sanitary and Economy Markets, the Triangle and Soames-Dunn buildings, MarketFront and the Heritage Center, with roofs from the lidar. The PUBLIC MARKET CENTER sign and clock, FARMERS MARKET and MEET THE PRODUCER are real lettering, sized from photographs. Rachel the Pig. The Overlook Walk and the Aquarium's Ocean Pavilion (2024) come from OSM footprints and published dimensions. MarketFront's covered pavilion and the North Arcade are roofs on posts over floors at Pike Place's level, and the Desimone Bridge, which OSM has only as an outline, crosses Western Avenue to MarketFront's plaza (`market.py`) |
| Waterfront piers and Colman Dock | Lidar; OSM; Seattle Landmarks Preservation Board report LPB 532; photographs | The pier sheds on Piers 54–57 and 70, with roof sections fitted to the lidar and their signs (Ivar's Acres of Clams, Ye Olde Curiosity Shop, Miners Landing …). The Aquarium on Piers 59/60, Pier 66 with Bell Harbor, the Edgewater, the Port of Seattle headquarters. Colman Dock's terminal and walkways, its 2023 entry building, and Pier 58's jellyfish climber (`waterfront.py`) |
| A ferry and a cruise ship | The ferry's own lidar returns in Colman Dock's south slip; WSF, Wikipedia and the Port of Seattle's 2026 cruise schedule; photographs | The ferry is fitted to its returns: 140 × 27 m, a Jumbo Mark II, lettered *Wenatchee*. Norwegian Bliss (333 m, Pier 66's Saturday ship in 2026) is built to its published dimensions, with Wyland's whale hull art. Below the dock deck the hulls follow the ground mapping like the piers (true scale at the waterline), so the ferry's car deck meets its slip (`ships.py`) |
| Colman Pool, the Fauntleroy ferry terminal and its ferry | Their own lidar returns; OSM; WSDOT and Wikipedia (the Issaquah class), Westside Seattle (the pool's depth); photographs | The 50 m saltwater pool on Point Williams was full when the lidar was flown: its water lies 0.21 m under the deck. It is water a skier can skim (see Playing), over a basin from 3.5 ft to 12.5 ft deep. The terminal's trestle stands at its roadway where the lidar sees it bare, because cars waiting in the holding lanes lift the median by up to 1.4 m. Its transfer span is lowered onto the ferry's car deck between the span's two towers, and the five dolphins stand at their own returns. The boat in the slip is fitted to its returns like the one at Colman Dock: 101 × 23 m, an Issaquah-class ferry (100 × 24 m), lettered *Cathlamet*. The pool's corkscrew slide (one turn round a 1.8 m radius from a platform 3.2 m over the deck), the brick building at its north end and the terminal building on the dock are shaped from their full-density returns (`fauntleroy.py`) |
| UW: Red Square, Suzzallo, Kane, Odegaard, the Quad, Drumheller Fountain | Lidar; OSM (the Quad's 28 *Prunus × yedoensis*); MoMA; UW Facilities (the fountain's volume); photographs | Roofs split into planes from the lidar. Suzzallo's west front with its 11 Gothic bays, portals and pinnacles; Kane Hall's portico; Red Square's brick shafts from the lidar and the Broken Obelisk to MoMA's dimensions. Red Square's brick and granite bands are painted on the terrain. The Quad's eight Collegiate Gothic halls, and its cherry trees in bloom, as asked, in a winter map. Founders Hall (2022) stands at its five storeys. Drumheller Fountain at the head of Rainier Vista is water a skier can skim: the 58 m pond on the circle its full-density returns give, its capstone 0.69 m over the water, and a floor at the depth its published million gallons gives, 1.44 m on average (`campus.py`) |
| Seattle Center: MoPOP, Pacific Science Center, International Fountain | Lidar (the DSM and full-density returns); OSM; NAIP; photographs | MoPOP's sheet-metal masses are the lidar surface, coloured per mass from photographs, with its ribs and the Monorail's passage through it. The Science Center's white courtyard buildings, pools and walkways, and its five arches fitted to 70k full-density returns. The International Fountain's dome is a cap fitted to 344 full-density returns, 7.44 m across and 3.09 m tall on a 1.29 m skirt, with the published 77 nozzles and 4 super shooters; its bowl is the lidar terrain, inside a granite seat wall open to the north (`seattle_center.py`) |
| Kerry Park's *Changing Form* | Lidar (full-density returns); Seattle Office of Arts & Culture; photographs | Doris Chase's 1971 Cor-ten sculpture, 4.55 m on its three-step brick plinth: a triangular base with an oval opening in each face under the hollow top that once turned. Its position, lid height and the base's bearing come from 23 returns off its top (`queen_anne.py`) |
| Volunteer Park: Seattle Asian Art Museum, *Black Sun* | Lidar; the museum's 2016 National Register nomination and 1932 drawings; the Office of Arts & Culture; conservators' drawings; photographs | Carl Gould's 1933 museum: its roof split into 12 zones from the lidar, the hipped gallery skylights fitted to it, and the sandstone west front in its alternating courses, with the entry's aluminium diamond screens, the fluted ends, their fountains and the two camels; the 2020 addition behind. Noguchi's *Black Sun* (1969) is a faceted ring of black granite 2.79 m wide, 2.74 m tall and 0.94 m thick, its hole turned toward the Space Needle (`volunteer_park.py`) |
| West Seattle: Little Liberty, Alki Point Light Station, the High Point library | Lidar; the 1913 Lighthouse Service inspection report; OSM; photographs | The Statue of Liberty replica (1952) on Alki Beach: a 2.29 m figure sculpted as a signed distance field, on its faceted 6 ft 6 in pedestal in its brick plaza. The 1913 lighthouse with its fog-signal building, lantern and red roofs, and the two keepers' houses, moved 1–2.5 m from OSM onto the lidar. Miller Hayashi's library (2004), brick and glass under five roof planes fitted to the lidar; the West Seattle run starts on Graham Street, off its north side (`west_seattle.py`) |
| King Street Station, Union Station, Amazon Spheres | Lidar; NGS SY4467 (the tower top); photographs; published facts | The station's hip roofs and campanile, its finial on the NGS station. Union Station's head house and great window. The three Spheres fitted to the full-density returns, with their pentagonal-hexecontahedron frame (`stations.py`, `spheres.py`) |
| Aurora Bridge, Fremont Troll | The lidar deck; the bridge's NRHP nomination (spans); NAIP (deck joints); photographs | The 1932 cantilever truss: its 800 ft main span, anchor arms, Warren spans and concrete approaches, with true-depth trusses on piers down to the ground. The troll under the north end, clutching its VW Beetle (`fremont.py`) |
| Gas Works Park, Ballard Locks | Lidar; OSM; photographs; published heights | The gas plant's generator towers, absorbers, piping and fence, and the Play Barn. The Locks' walls, five miter gates, the spillway dam with its six Tainter gates, the fish ladder and the lock buildings (`gasworks.py`, `locks.py`) |
| Bridges (969), piers (78 named) | OSM `bridge=yes` ways, `man_made=pier` polygons | Deck heights from the lidar surface; gaps in the returns are bridged, not dropped to the ground. A deck end that lands on the ground (within 1.5 m) or on the next way of the same bridge is eased flush with it over 15 m, because the exaggeration triples any step there |
| Trees (894k) | Lidar canopy height model + NAIP near-infrared (NDVI); the City's street and park tree inventories (species) | Watershed crowns on the CHM; NDVI ≥ 0.15 rejects cranes, masts and unmapped roofs; true height, crown radius from crown area. Snow-laden conifer or bare deciduous: inventory trees by species, the rest by a classifier trained on them (86 % held-out accuracy; 61 % deciduous city-wide). Trunks, and the boughs of conifers under 6 m, collide; both stream in round the camera (`36_tree_kinds.py`, `treekit.py`, `boughs.py`, `tree_collision.gd`) |
| Street spots: 942 rails, 807 stair sets, 420 ledges, 559 walls, 11 banks, 21 skateparks, 8 gaps, 3 wallrides, 1 bank to a wall, 637 roof drops | OSM steps, handrails, walls, plazas, roads, buildings and skateparks; the lidar ground and surface; full-density returns; NAIP NDVI | Stair flights chained across landings and streets into stairways (Blaine Street Stairs: 3 flights, 53 m). Profiles, drops and wall heights from the lidar, plaza ledges found on its full-density returns, with each spot's line in the Godot frame. Rails, ledges, walls and banks are in the game as colliders, measured on the engine ground, the ones the 3× relief made too steep flagged; the rest are markers (`56_street_spots.py` → `data/out/street_spots.json`, `spots.gd`; see Street spots) |
| Built features: the Lumen Field big air, Kinnear Park's three kickers and jib, Admiral Way's four berms, rollers and two jumps | `docs/GAME_LOOP.md`'s designs; FIS ICR 3102 and 5102; McNeil, Hubbard and Swedberg (2012) | Profiles sized by equivalent fall height with the game's drag, placed on the event courses' runs and on Lumen Field's pitch, built as colliders (`features.py` → `game/features.json`, `features.gd`; see Built features) |
| Mountains | USGS 3DEP 1″ DEM, 320 × 320 km | TIN of 1.5M triangles that keeps every ridge sample; Earth curvature and refraction in the shader |
| Water levels | NOAA tide station 9447130 (Puget Sound MSL 1.31 m NAVD88); lidar water returns for lakes | Lakes above the Locks pooled at 5.63 m. The Sound, the lakes, Colman Pool and Drumheller Fountain carry a skier fast enough to plane on them |
| Courses | Fall lines on the real terrain; twelve runs picked by hand | Steepest descent from every summit, with buildings as walls, then laid on the engine's ground clear of buildings, round cliffs and climbs (The fall lines, ridden). The hand-picked runs follow OSM streets and paths between waypoints, on the surface a skier rides in the engine. Where a run crosses a slope, the export levels the ground across its line (`51_runs.py`, `groom` in `50_export_engine.py`) |

Everything uses UTM 10N with NAVD88 metres.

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

## Playing

Open `game/` in Godot and press Play, or run
`/Applications/Godot_mono.app/Contents/MacOS/Godot --path game`. The run picker lists the twelve
hand-picked runs, then the three event courses (Built features), then the six fall lines: press 1–9 or 0,
or click one. Over the runs, **Ride on** puts the rider on skis, a snowboard, a splitboard or a snowskate (Rider profiles, below);
the pick is kept in `rider.json` beside the best times, and each rider's best times are kept apart from
the skis'. The title row's **Career** and **Free** switch, kept with the pick, says whether the goals close the ski areas'
buses and the other riders (Goals that open the next map, below); a new player starts in Career, on skis, in Seattle.
After a three-second count the clock
runs until you cross the finish banner. Every run starts on the snow, so the count ends with the rider standing on
it, and none falls or lands over 1.5 m EFH in its first 50 m (`test_runs.gd` fails a course that does). Pairs of red and blue poles every 25 m mark the line, and
every 100 m you pass is a checkpoint. Straying more than 60 m from the line or falling off the map puts
you back at the last one, and so does sinking, after two seconds in the water. Best times are kept per
run in `best_times.json` in Godot's user data folder. Above the runs the picker lists this map's events
(Events, heats and medals, below), the biathlon (Biathlon, below) and the zombie survival (Zombie survival,
below), then **Races**, a fold of the race down each of the first ten hand-picked runs, closed until you click it; each
other map's events are in a fold under its bus. Each run is recorded, and your fastest rides alongside the next as a
ghost, with the gap to it on the HUD (Ghosts and rivals, below). Beside each run a **Trick** button rides it for points instead of time (Trick runs, combos and boost,
below). At the top of the menu, **Free-ride** leaves out the course altogether (Free-ride and cross-country, below), and there
F takes you out of the bindings to walk and climb (Off the skis, below). A secret building you have found adds its run after the
hand-picked ones (Secret buildings, below). In Seattle, **Multiplayer**, beside the settings, races the Admiral Way cross against 1 to 5 others
on the same network or at an address (Multiplayer, below).

| Keys | Pad | |
|---|---|---|
| A / D or ← / → | left stick | steer |
| W or ↑ | right trigger | tuck; push (skate) when slow, step up a rise (in a free-ride, 10 m of height before skins are the way on) |
| S or ↓ | left trigger | brake (a skidded stop) |
| Space | A | jump; hold to charge it |
| Q | D-pad right | on a timed run or a cross: hold to spend the boost meter as thrust (it tucks too) |
| J / L | right stick ← / → | in the air: spin left / right |
| I / K | right stick ↑ / ↓ | in the air: flip forward / back |
| Shift | right shoulder | in the air: grab (with W the tips, with S the tails, else a safety grab; on the board a nose grab, a tail grab or an Indy) |
| E | left shoulder | hold to ride a wall you meet; let go to drop off it, or jump to kick off it (Wall rides, below). On a snowskate's pad the same button is the pop shove-it: held on the wall it does nothing, and pressed in the air before the wall it is a shove-it |
| A / D, W / S | left stick, triggers | on a biathlon's mat: aim |
| Shift | right shoulder | on a biathlon's mat: hold the breath |
| Space | A | on a biathlon's mat: fire |
| 1 / 2 / 3 | D-pad ← / ↓ / → | in a survival: take a level-up's choice |
| C | right stick, pressed | hold to shoot a web and stay on it; let go to fly off it (Web slinging, below) |
| T | D-pad down | on skis or a splitboard, stopped or nearly: change over to skins, then W walks uphill; again to ride. On a plain run or a free-ride, not in an event (Skins and the splitboard, below) |
| G | Back | in a free-ride: the map |
| H | D-pad left | in a free-ride: phone a heli (Phone a heli, below); Space skips its flight |
| R | Y | back to the last checkpoint; in a freeride, start again at the gate; in a survival, back to the last place on the ground, for 10 health; in a free-ride, to the nearest street or piste |
| P | | autopilot on or off; in an event it stays so for the next heat or run; in a free-ride it wanders |
| Enter | | after a run: ride it again; in an event, the next heat or run, or the event again |
| Tab | | free camera: right mouse looks, WASD/QE flies, Shift is faster |
| Esc | Start | pause, during a run; after a run, back to the runs; in a multiplayer heat, whether to leave it, the heat riding on |

The D-pad's left, down and right also take a survival's level-up choices. That reads them only in a level-up, in an event,
where the heli (free-ride only), skins (refused in an event) and the boost (races only) don't act, so the same button never
does two things. `test_ride_mode.gd` fails any other key or pad control two actions share.

**Pause.** Esc (Start) during the count, a run, a bout on the mat or a survival holds the whole tree with `get_tree().paused`
(`scripts/pause_menu.gd`, on the HUD's layer, which alone keeps running): the rider, the others, the zombies and the clock stop
where they are and take up from there, and a survival's slow time comes back as it was. The panel offers Resume (or Esc again),
Restart, Controls and Back to the runs. Restart rides the run again; in an event it rides the stage again, the same heat of
the same bracket, except that a biathlon or a survival is one long stage, so it starts again from the top. In an event Back to
the runs asks once more, since it ends the event, and Esc over a stage's result asks the same question. Esc while a heat's others
are still riding pauses them too. After a timed run, or an event that is over, Esc goes straight back to the runs. Tab opens the
free camera from the pause, and Tab or Esc comes back to it; opened from the ride, the free camera's Esc also goes to the pause, where
it used to end the run. In a free-ride Esc pauses too, and closes the map if it is open: Restart starts the same ride again from where
it started, with the clock and the distance at nothing, and Back to the runs goes to the runs with nothing to ask, since a free-ride has
nothing to forfeit. In an event ridden into at its gate the way out reads Back to the free-ride: it asks as any event does, then rides on
from where the rider is, and an event that's over goes straight back the same way. A multiplayer heat isn't held, since the others ride on: Esc
asks only whether to leave it, with the heat going on behind the question, and Tab's free camera is off.
A landing's line on the HUD can run out during a pause, because it counts physics frames, which go on while the tree is held.
The panel shows one view at a time (`pause_menu.gd`'s `View`): hidden, the panel, the question, the question alone over a stage's
result, the controls page in the panel's place, and the free camera opened from the panel, which Tab brings back to the panel.
`_go()` is the one way to each, and writes the panel's boxes and the tree's pause together; where the free camera goes back to is
`ride.gd`'s. Before task I6 four flags and the tree's pause stood for the six, and the panel kept the time scale it opened at in
a field that hung on one of them.

**Holding the rider.** What holds the rider still has a name in `ride.gd` (task I6): the run picker, the count, the free camera,
the mat, the heli, the pause, a put-back's wait, a shuttle's wait, the bus loading, the library's elevator and the walker out on
foot. Each owner takes its hold and lets it go, the five states' own come and go with the state (`enter()`'s table), and the
rider's physics is on only with none held, switched in one place, `_apply_holds()`. The walker and a heat's others ride on under
the elevator's hold and the walker's own, and stop under any other. Before, each owner switched the physics itself: the end of the
free camera switched it on under the elevator, which `secrets.gd` switched off again every frame, and the elevator read "physics
on" as "riding". `test_ride_mode.gd`, `test_free_ride.gd`, `test_survival.gd` and `test_secrets.gd` walk the pause, the count,
the mat, a put-back, the heli, the bus, on foot, a shuttle's wait and the elevator, and read the rider's physics against the holds
at each, and `test_ride_mode.gd` reads the scripts for one writer.

**The time scale** is written in one place too, `ride.gd`'s `apply_time_scale()`, worked out from the state, the pause and what
the mode asks for, and called on each change of them: the project's time in the pause, its controls page and the free camera, and
when the map is left; a survival's slow time while its level-up is ridden; otherwise the skins' lapse (Skins). A survival's slow
time comes back as it was after any of the three, and the first frame back from the free camera now runs slow too, where it ran at
full speed until the survival's next tick asked again.

**The ride's files** (tasks P3 and P4). `scripts/ride.gd` keeps the state machine (each `State` entered through `enter()` and its
`ENTER` table), the course, the rider, the checkpoints, the holds, the time scale and the drivers (`set_driver()`). The
formats, interface, input, setup, pause, HUD, picker and markers live beside it:

| File | Lines | What it holds |
|---|---|---|
| `ride.gd` | 797 (2,008 after P3, 3,268 before) | states, course, rider, checkpoints, holds, time scale, drivers and common start/finish transitions |
| `hud.gd` | 563 | riding labels, trick line and toasts, the find banner, heat places, free-ride, survival and biathlon lines, sight, and the menu's lines beside the picker; down under a page or the map |
| `run_picker.gd` | 602 | free-ride start, rider picker, event folds, runs, buses, settings and controls buttons |
| `markers.gd` | 137 | gate poles, slalom gates and banners |
| `ride_keys.gd` | 126 | InputMap actions, keys as the rider's driver, and input dispatch in its original order |
| `ride_setup.gd` | 111 | deferred setup, node insertion and signal wiring, secret-course listing and rider-pick persistence |
| `ride_pause.gd` | 80 | pause and controls wiring, Restart, Leave, Esc, and the panel's hold/time-scale callback |
| `ride_mode.gd` | 195 | the shared format interface, line-event defaults, and the rifle a biathlon and survival carry |
| `timed_ride.gd` | 98 | plain timed and Trick runs: results, finish wait, best times, HUD, ghost key and Restart |
| `biathlon_ride.gd` | 229 | loops, penalty laps, mat, bout, HUD, markers and result |
| `survival_ride.gd` | 204 | survival frames, level-up keys, shuttle, put-back, HUD and result |
| `race_ride.gd` | 388 | cross bracket and race field, racing lines, ground strip, rivals, places and results |
| `judged_ride.gd` | 128 | judged runs and their panel, timed-event and banked-slalom results |
| `freeride_ride.gd` | 99 | freeride gate, arch, reset, markers and descent HUD; delegates judging to the same panel |
| `free_ride_mode.gd` | 410 | free-ride session, put-back, skins lapse, map, walker, heli and its bus handling |
| `net_ride.gd` | 186 | a multiplayer heat as a format: lanes, the others' figures, sending the rider's state, the finish, places and results |
| `net.gd` | 756 | the multiplayer session over ENet: hosting, joining, the roster, the host's count, checkpoints, outs and order |
| `lobby.gd` | 203 | the multiplayer lobby: name, rider, address, host, join, the roster and Start the heat |

Every running format has a `mode`, including a plain timed run and its Trick variant; the menu leaves it null. The ride asks
its mode for the same steps at the same points: stage start, whole-frame handling, rivals, stage following, results, restart,
reset, input, HUD, markers, ghost key, scoring/watch, pilot, landing/fall callbacks, time scale, camera and cleanup. `_follow()`
still runs the free-ride's whole-frame hook first; then locates `s`, follows the others, resolves a waiting result, advances the
clock and ghost, follows the mode, passes checkpoints and gates, tests the finish, tests a heat's last rider, and handles sinking
or leaving the course. The timed format's extra hooks are the interface's existing no-ops.

`ride.gd` still holds `others`, the walker, `on_foot` and the heli flight because its count, holds and `State.HELI` switch them.
`best` and `new_best` also remain public: the picker and sound read them, while the timed format writes the same saved file.
The extracted files use public members; the tests and capture tools follow the moved paths. The field-reset check includes
all format objects and the pause controller. No new file reads another's private (`_`) members. Existing private reads elsewhere,
such as sound's rider/Maps state and builders' `Course._measure()`, are outside this split.

The startup helper inserts the same nodes and connects signals in the same deferred call and order. The pause controller calls
the existing state/hold/time-scale owners; its panel still lives under the HUD. The HUD, picker and markers need no ride review
when changed alone. The formats, input, startup and pause files do (`docs/OVERNIGHT.md`, Review).

The P4 game-mode trace, which keeps `ride.gd` active, matches all 87,358 lines before and after byte for byte on skis, snowboard
and snowskate. All 12 full-precision ride traces also match byte for byte: 840 rides and 50,980 recorded seconds across the
city and three resorts; all 840 result records are unchanged. The sound-on and sound-off traces each match their 1,381-frame
baseline. The 17 Game-mode steps preserve their deterministic gameplay figures, with renamed field owners in the reset check.
Timing, scratch paths and mixer sampling differ; the sound test samples wall-clock mixes while physics advances, so later
absolute frames and an incidental checkpoint sound can differ. The resort freeride judges use unseeded `randi()` scores
(45.50/46.25 before, 43.00/44.50 after at Crystal), despite identical ride figures. The PR records these raw-log differences
and the gate selected by `tools/gate_steps.py`; no assertion or baseline changed. Headless checks do not establish how the HUD
looks on a display.

**Controls.** The page (`scripts/controls_page.gd`), from the pause and from the run picker's Controls button, lists every action
in the InputMap that starts with `ride_`, 29 of them today, with its keys and its pad control, and under them the trick keys
of the profile the rider is on. The keys and pad controls are read from the InputMap each time the page opens, and an action
added later has its row, under its own name, before anyone describes it. What each action does is written by hand in the
page's `NAMES`. Known limits: keys are named by their US-layout position (`physical_keycode`), so on another layout W is still
called W; Enter after a run and the free camera's WASD aren't actions, so they have no row (they are in the table above); the two
key lines on the HUD and `hud.gd`'s `trick_keys_text()` are written by hand and don't follow the InputMap; Tab, P, Enter and B have no pad
control, so a pad alone can't reach the free camera. The first renders on a display (#72, 1920 x 1080) showed the two faults
task U3 fixed, below; headless, `test_ride_mode.gd` checks that the panel and the page are laid out on a 1920 x 1080 screen, centred.
The list is as tall as the screen allows to a whole number of rows (U3). Every row takes the tallest cell's height, 28 px (the
headings' 20 px font), and with the grid's 4 px gap a row is 32 px; the list ends 2 px into the gap under the last row it shows,
so its bottom edge falls between rows where it used to cut "Autopilot on or off" in half. At 1920 x 1080, and at 1280 x 720, which
the project's `canvas_items` stretch lays out the same, that is 28 of the 30 rows (the headings and 29 actions) on a 980 px page with
50 px above and below. The screen counts as 1,080 px at most, the project's height, so a taller window leaves more room around
the page instead of a page taller than the layout checks allow. A line beside Back reads "More below: Down, the D-pad or the wheel"
until the list is at its end, and Up, Down and the D-pad scroll a row at a time, to the next row's top, which keeps the edge
between rows. The trick keys keep the HUD's lines and no longer wrap: `trick_keys_text()` parts a key and what it does from the
next pair with a run of spaces, and word wrap broke inside a pair ("E ride a wall C" over "web"). Of the two ways the task offered,
rows like the grid's would repeat most of the grid (spin, flip, grab, wall and web have rows already) and need the HUD's prose
parsed into keys and actions, and non-breaking spaces would change the text the existing checks compare (the page's against
`trick_keys_text()`, and `"T skins"` in the skins check). Unwrapped, the page breaks lines where the HUD does, always between
pairs, and widens to the longest line: 836 to 838 px in a free-ride on skis and the boards, and 937 px on the snowskate, whose
deck line is the longest, from 800 before. The HUD shows the same lines unwrapped at 16 px, so its own layout check
(U1) keeps them short enough for the page. `test_ride_mode.gd` checks both on skis, the snowboard, the splitboard and the
snowskate in a free-ride (the longest trick keys each has) at 1920 x 1080 and 1280 x 720: each row wholly in the list or wholly
out of it at the top and after three Downs, the last row and the trick keys whole at the end, and each pair of the trick keys on
one line, read with `Label.get_character_bounds()`; on `main` before U3 both failed. Known limits: the mouse wheel and the scroll
bar scroll by their own amounts and can stop with a row across the edge; the line saying more below is words, since the
default font has no arrow (U+2193 and U+25BC are missing); nobody has looked at the new page on a display yet.
The page and the Settings screen over the run picker park the free camera, which went on flying behind either on WASD and QE,
since a page takes only key events (task I6); it flies again when the picker comes back.

**The HUD.** The ride's lines and bars stand in two stacks (`hud.gd`'s `_build_stacks()`, task U1), so a line that gains a
row pushes the rest along rather than printing over them. Under the clock, a column 1,000 px wide and centred, growing down from
y 64: the trick line, which wraps a long landing and keeps two lines' room (81 px) so what is under it stays put, then a survival's
pointer over its arrow, the bus prompt at a stop in a free-ride, a Trick run's score, and the spot line. On the bottom edge, growing up from 16 px above it: the legend, the
keys that work now over it (task U9, below; two lines' room, three on the snowskate), and over those, 8 px up, the bars' column, 800 px wide and centred: a
timed run's boost meter, the distance line, the XP bar and a survival's health bar. The corners keep their anchors: the clock top
left, the speed and the places top right, the count and a level-up's choices in the middle. At 1920 x 1080 on skis, a timed
run's XP bar is at y 965–981 (it was 1024–1040, in the trick keys' first row) and a survival's pointer at 149–183, its arrow at
187–227, under the trick line's 64–145. The bus prompt is the HUD's line too (`hud.gd`'s `_build_menu_lines()`, tasks U6 and U7): the Maps
autoload still works out which stop the player is at and words the line (`maps.gd`'s `prompt()`), and the HUD reads it each
frame, since Maps is kept across a bus ride and the Ride isn't; Maps' own label, at y 70 on a layer of its own, stays hidden
while a Ride is up. At 1920 x 1080 the longest the prompt can read, "The bus to Crystal Mountain or Stevens Pass opens with a
goal: the run menu lists them" (the two longest titles; the stop Mt. Baker's and Stevens Pass's buses share is the one real
pair), wraps to two lines at y 149–236 and pushes the spot line to 240–276. At the menu, where the riding layer is down, the
free camera at a stop reads it on the HUD's own layer, in the menu's column beside the run picker at y 64–151 (task U7, below).
The stretch (`canvas_items`, aspect `expand`) keeps the canvas at least 1920 x 1080, so a
wider window only spreads the stacks apart. `test_ride_mode.gd`'s `_hud_layout()` (`-- --layout` runs it alone, in 15 s) builds the
HUD on each of the four riders in a timed run, a Trick run, a free-ride and a survival, at 1920 x 1080, 1280 x 720 and 2560 x 1080,
with the trick line at its longest (the namer's longest chain, as two lines and as one string), the longest place name on the map
in the pointer, the three longest level-up choices and the longest spot found, and in a free-ride the bus prompt for the two
longest route titles at a stop planted under the rider, as B offers them and as the goals keep them closed. It fails when any of
its 20 parts (the find banner since U7) leaves the screen or covers another, or a free-ride's top column has no bus prompt, and
then checks the menu's prompt and find banner against the run picker and each other at each size, and under none of the pages. On `main` at af25a67 its four free-ride cases failed: Maps' own label at
y 70–112 under the trick line's 64–145, and its closed form running out of its 800 px box (x 560–1828) over the speed and the
places. On `main` at 26e4576 it failed all 16 cases: the health bar over the legend, the trick keys' second line over
the legend, the XP bar and the distance line in the trick keys, two lines of tricks over the pointer, its arrow and the spot line,
the spot line over the pointer, and a long landing running off the screen over the speed and the places. A free-ride's trick keys now carry its own line from the start: before, they
showed it only after the rider was picked again during the ride. Known limits: headless lays the HUD out with the same built-in
default font and text server (ICU / HarfBuzz) as a display, but nobody has compared it with a display's render yet; the heats'
places and the biathlon's lines aren't in the check.

**The keys that work now** (task U9). The line over the legend follows the rider (`hud.gd`'s `keys_text()`), where the HUD
used to list the snow's keys and the air's all the time:

| The rider | The keys listed |
|---|---|
| in the count | the snow's, and the air's under them |
| on the snow | steer, tuck, brake, jump, web; the boost where there is a meter, the manual on a snowskate, the skins and stepping out where they work |
| in the air, or holding the jump on the snow | spin, flip, the profile's three grabs, wall ride, web, and a snowskate's flips |
| on a wall, a rail, a web | hold on and kick off; lean and jump off; let go, spin, flip and grab |
| on skins, on foot, climbing | their own |
| down, sunk, changing over, on a biathlon's mat, finished | none |

Holding Space on the snow lists the air's keys, and the snow's line says so, so they can be read before the first takeoff. The controls page
still lists them all. The line changes once the rider has been in a state for 0.25 s, so a hop off a curb leaves it alone, and it keeps the room of its longest
text, so the bars over it stay put. The legend under it now has only the keys that always work: checkpoint, autopilot, free camera and
pause, with the map and the heli in a free-ride. `_keys_fit()` in the HUD's layout check puts each state's keys up on each rider, in
each mode and at each size, and `_keys_follow()` takes a rider through a hop, a held jump and an air. Known limits: the keys are the keyboard's, as before;
the autopilot's rider lists the keys a player would have; the mat's keys are in the trick line; and nobody has looked at it on a display yet.

**Under the pages and the map** (task U7). The display checks of 2026-11-23 (U2, U3, U4) and `capture_ride.gd`'s frames of 2026-12-06, both at
1920 x 1080, found the HUD reading through the controls page, the map's key line on the HUD's legend, the find banner over the
run picker, and picker rows wrapped inside a count. Each has its own fix:

- **The HUD's lines go down while a page or the map is up.** The controls page, the Settings screen, the multiplayer lobby and
  the free-ride map (G, and its pick for a free-ride's start or the heli) join the node group `hud_pages`. Each frame, `hud.gd`'s
  `covered()` asks whether one of them is showing under the HUD. While one is, the HUD hides `Lines`, the Control that now holds
  everything the riding layer showed, and the menu's lines with it. The pages stay translucent. An opaque page would also hide
  the ride, which the pause holds still behind it. With the lines down, the page reads over the snow alone, and the map's key
  line has the bottom edge, where the legend stood, to itself. On `main` at 2a8f436 the controls page covered the distance line,
  the XP bar and the trick keys. The map covered the clock, the speed, the places, the distance, the XP bar, the trick keys and
  the legend.
- **The you-are-here triangle reaches 7 px, not 13.** U4 places each name 2 px (`LABEL_GAP_PX`) past its own mark's symbol. A
  named run start's dot is 5 px, the least room any name leaves round its mark. So 7 px from the rider's point
  (`map_overlay.gd`'s `RIDER_PX`, `rider_polygon()`) is as far as the triangle can reach and still miss every name, facing any
  way, while the rider stands on a named mark, where a free-ride and the heli start. The triangle keeps its shape, scaled down.
  The names stay where U4 placed them. Clearing 13 px instead would push names out of Seattle's crowded middle or onto more
  leaders. At 13 px, at every root, the triangle covered a name 21 times on Seattle, "First Hill to Smith Tower" among them, and
  3 to 5 times on each ski area.
- **The find banner is the HUD's line.** Secrets used to show its own label: 34 px, two lines, on a layer of its own at 18 %
  down the screen (x 668–1252, y 194–291 at 1920 x 1080). It printed over the score, the spot line, a survival's arrow and the
  bus prompt in a ride, over the run picker at the menu, and over every page. Now Secrets sends `found`, and the HUD
  (`_on_found()`) shows "You found the Seattle Underground. It is on the run list now." (the longest name) as one line. The line
  is 30 px and 42 px tall, sits in the top column under the bus prompt, and stays up for 6 s (`FIND_S`, the old label's
  `TOAST_S`). It pushes the spot line down rather than covering it. At 1920 x 1080 on skis it is at y 149–191 in a timed run,
  and at 240–282 in a free-ride at a stop, under the bus prompt's two lines.
- **The menu's lines stand beside the picker.** At the menu the riding layer is down. The bus prompt and the find banner stand in
  a column of their own (`MenuLines`, `_place_menu()`), from 24 px right of the run picker to 24 px from the screen's right edge,
  at most 1,000 px wide and centred in that, from y 64. At 1920 x 1080 that is x 860–1860, with the prompt at y 64–151 and the
  banner at 155–197, beside the picker's x 40–800.
- **Counts stay whole.** `run_picker.gd`'s `whole()` turns two kinds of space into no-break spaces (U+00A0): the space beside
  every figure, and the spaces in "prone and standing". It covers the run, bus and event rows and the fold toggles. Godot's ICU
  line breaking never breaks at U+00A0, so a row wraps a word earlier. On `main` the rows broke as "spots 0 of / 2" on run 9,
  "spots / 0 of 5" on run 0, "153 / m" at Crystal and "prone and / standing" on the biathlon. U2 asked whether the panel should
  be 805 px. That keeps Seattle's rows on one line, but the biathlon reached by bus needs 875, and it would undo the 760 x 640
  that L4 fixed after #63's review. No-break spaces keep a count whole at any width and leave the panel as it is. The tests that
  compare the picker's text read it with the no-break spaces turned back into spaces (`_plain()`).

`test_ride_mode.gd`, `test_map_labels.gd` and the picker's layout (`picker_layout.gd`, run by `test_events.gd` and
`test_resort_events.gd`) check each fix at 1920 x 1080, 1280 x 720 and 2560 x 1080. Each check failed on `main` at 2a8f436.
Known limits:

- Only the four pages are in the group. The pause panel and a run's results aren't, and the HUD stays up behind them as before.
- The banner's 6 s run on physics time, as the old label's did, so a capture that stops physics keeps it up. The Suzzallo
  frames of 2026-12-06 kept the old label up over every inside view, and nothing headless has explained why. Those frames
  haven't been rendered again since.
- Nobody has looked at the frames on a display yet (`capture_ride.gd`'s Controls, map and picker views).

**Results.** A timed run ends with its time and category, the best it stands against and the difference: `1:02.34 clean   best 1:00.02   +2.33`, or
`0:58.99 clean   best by 1.02, was 1:00.02`, or `best!` the first time. A run that missed a slalom gate says so and doesn't count. Each is measured against its own category's best (Clean and assisted bests, below).

**Saved files.** `best_times.json`, `rider.json` and `career.json` are found through one static `Ride.save_dir`, `user://` in the
game. A test that keeps the Ride node points it at a folder of its own process (`tools/scratch.gd`), since picking a rider and
finishing a run both write. The folder starts with a `rider.json` in Free mode, where the goals close nothing, as every test
from before task Q2 rides; `test_progression.gd` asks for an empty one, a new player's. Until task P1 every gate run in the owner's Terminal left the owner's rider on the snowboard, the last pick
`test_ride_mode.gd` makes (the sandbox can't write `user://`, so an agent's gate didn't). `test_ride_mode.gd` now fails if any file
in `game/tools` names the user folder or keeps the Ride node without a scratch folder, and if `ride.gd` names the folder anywhere
but `save_dir`'s default.

**A save is always whole (task L3).** `FileAccess.WRITE` truncates first, so a quit or a crash before the close left a cut file, and a cut
career read as a new one, which the next save then wrote back. `scripts/whole_file.gd` writes a temp file (`career.json.tmp`) in the same folder,
reads it back, and renames it over the file. `Career.save()` only marks the career changed: it writes once, after the physics step, since a
grind's find comes inside the rider's tick, and two finds in a step write once. `Career.flush()` writes at once, and `ride.gd`'s `_exit_tree` calls
it, so leaving the map or quitting from any state reaches the disk. A career holding all 1,319 spots is 85.8 kB and took 1.6 ms to write
on the owner's Mac at a load of 26 (`test_career.gd` prints it each run).

| On loading | What happens |
|---|---|
| A career file that doesn't parse: cut at half, at one byte, at nothing, or not a career | Moved to `career.json.bad`, or `.bad.2` and on, so an earlier one stays. The career starts empty and the menu says so, in orange under its title, naming the file |
| A career file that won't open, or a cut one that can't be moved | It stays where it is. The career starts empty, the menu says so, and nothing is saved that session |
| A temp beside a good career, whole or partial | Ignored; the next save replaces it |
| No career and a whole temp | The temp is the save a rename was carrying, on Windows, and becomes the career |
| No career and a partial temp | The first save was cut, so nothing is lost: a new career |

**The rename on Windows isn't atomic.** That comes from reading the engine's source at the commit the game runs, `ed1daf0bf` (Godot 4.7.2), not from a test on Windows.
`DirAccessWindows::rename` (`drivers/windows/dir_access_windows.cpp`) deletes an existing target, then calls `MoveFileW`, so a crash between the two leaves no
file and a whole temp, which is why a load takes that temp back. `DirAccessUnix::rename` calls `rename(2)`, which replaces the file in one step. The engine does have a replacing call on Windows, `ReplaceFileW`, through
`OS.set_use_file_access_save_and_swap` (`FileAccessWindows::_close`), but its swap happens when the file closes, with no way to stop it, so a write that failed would replace the career. Writing is
buffered and `FileAccess` ignores what `fclose` returns on both platforms, so that failure reports nothing: under a file size limit, without the read-back, the save returned true and cut the career.

The best times, `rider.json`, the secret buildings and the settings go through the same helper, one line each. Of those, the best times and the secret buildings save inside a
physics step (a run's finish, a door found), and still do: only the career defers. The rider and the settings save from the menu.

Known limits:

- **A power cut can still cut a file.** `FileAccess` has no `fsync`, so the rename can reach the disk before the data does. A crash of the game can't do this: the data is with the operating system by then.
- **Only the career goes aside.** A best times, rider, secrets or settings file that doesn't parse still reads as empty or default, and its next save replaces it. `whole_file.gd` means the game can no longer cut one itself.
- **Ghosts write as they did.** `Track.save` uses `store_var`, which isn't one line through the helper, and it runs at a run's finish, inside the physics step. A cut ghost costs that one ghost: `Track.read` returned null for one cut at half, at 40, 3 and 1 bytes and at nothing, checked once by hand.
- **A temp beside a good career can be the newer save.** A crash after the temp closed and before the rename loses that last save, by the task's rule that a leftover temp is ignored.

The skier (`scripts/rider.gd`, on `riders/ski.tres`) weighs 80 kg with kit. Gravity pulls it along the slope against
gliding friction (μ 0.035, waxed ski on packed snow) and air drag (0.5 m² standing, 0.22 m² tucked).
Its edges take out sideways speed, and a clean carve hands most of that energy back as speed along the
skis, never more than the edges took, so turning costs little while skidding costs a lot. A set edge
also holds the skis against the part of the slope's pull that lies across them. The snow's push back
does no work along the skis, so it adds no speed, and a skier stands still across a slope as steep as
the floor allows. Only the brake, a skidded stop of 0.65 g, lets the skis slip down it. Pushing when
slow skates at 2 m/s² up to 6 m/s, or 6.8 m/s in a free-ride (Free-ride and cross-country, below); with the skis pointing up a rise the push can't hold, the skier
steps up it (herringbone or side-step) at 1 m/s, gaining at most 0.4 m of height a second, instead of
sliding back. Both paces are estimates, not measurements. Ledges up to 0.5 m (curbs, stair risers, the
lip of a deck) are ridden up, even met at a glancing angle; anything taller needs a jump. It tops out
near 30 m/s on the steepest blocks. The chase camera (`scripts/chase_camera.gd`) stands 6 m behind and 2.3 m over the soles,
looking back from the head (1.6 m), and pulls in front of anything between it and the rider. It sweeps a ball of 0.15 m back
to its spot rather than one ray, more than the 0.114 m its near plane reaches at its widest (90°) on a 16:9 display and the
0.138 m on 2560 × 1080, so the near plane never stands in a wall. Where that leaves it under 3 m from the head, half the 6.04 m
it keeps on open ground, it looks round: 30° and then 60° higher, then 45° and 90° to either side, then those sides 30° higher,
and takes the first spot clear all the way out, or else the one that reaches furthest. Rising comes first because it keeps
the view along the way the rider goes. Its easing towards the spot is swept too: the eased eye pulls in front of anything
the same way, and jumps straight to the spot when that leaves it under 3 m from the head. Once it looks round, it stays
round until the way straight back is clear all the way out (task W3). With the 3 m as its only line, down a pitch near 30°
the way back crossed it several times a second: on Baker's Gabl's the camera swapped between behind and 30° higher 50 times
in 75 s, 23 of them within 0.5 s of the last, and now 16 times, 1 of them that quickly. Within 60° of straight behind it looks 3 m ahead of the
rider, as before; further round, the look ahead shrinks to nothing at 90°, so a camera on a side, or catching up after the
way reversed, keeps the rider in view (task W2, Web slinging). The ball, the 3 m and the order are choices. Known limits: it
sees only what collides on layer 1, so a tree's crown, water and other riders don't move it, and trunks collide only within
192 m of the rider (`tree_collision.gd`). The jump to a clear spot is a cut, not a glide, and pulling in front of something
is instant. Down the six steepest runs at Baker and in the city, 343 s of riding (`tools/probe_chase_camera.gd`: Lower
Canuck's, Gabl's, Blueberry Chutes, the Interlaken ravine, the Kinnear Park slopestyle and the Highland Park fall line),
the eye moves over 1 m from the head in a frame 7 times. Three are cuts of 1.1 m, where the eased eye trailing 7 m out met
the snow under 3 m from the head. Three are pull-ins of 1.1–1.6 m in front of a crest of snow, and one is a pull-in of 4.5 m
in front of a trunk on the Interlaken ravine. Before W3 the eye moved over 1 m 51 times there, by up to 4.5 m: the sweep's
ball, resting on the snow behind the rider, read as touching it, and the camera cut to its spot. Before W2 it never moved
over 0.53 m, but the ray to the head was blocked in 9 to 71 frames a run. On these runs that ray is now never blocked, and
the eye never comes under 3 m. A frame takes two sweeps and two overlap tests at the head, and the look-round up to ten
sweeps more. A ray and an overlap test at the eye run only when the ball touches something at the head (W3). With W2's
rays and tests at the eye in every frame, it took 0.010 ms a frame downtown in the open and 0.038 ms looking round at the
foot of a wall, where the one ray took 0.001–0.002 ms (1,000 frames each, at a load of 10 on 12 cores).

**The camera down a hill (task U9).** Three things the rider does move the camera off that place, each eased. The numbers
are choices, all exported at the top of `chase_camera.gd` to tune after a playtest; the idea came from a post praising
another ski game's camera, and nothing describes how that one moves.

- **A fast tuck brings it low, close and wide.** From 9 m/s (32 km/h) to 22 m/s (79 km/h) in a tuck on the snow, it goes from
  6 m back and 2.3 m up to 4.6 m and 1.7 m, and adds 8° to the vertical field of view, which already widens from 70° by 0.35°
  per m/s; 90° is the most it reaches (84° before). It also trails less: its easing alone left it 2.2 m further back at 20 m/s,
  and now half that. Going in or out takes about 0.6 s. Down a slope, its way back tilts up by half the slope, or the
  snow behind the rider would push so low a camera into looking round.
- **A long air sends it back and up,** to 8.5 m and 3.2 m, so the trick and the landing are both in view. 0.1 s after the
  snow is gone it follows the flight by rays (up to 20, once an air) to the ground, and pulls back by how long the whole
  flight will be: not at all under 0.7 s, all the way from 1.2 s. A tapped jump on the flat flies 0.6 s, so hops, curbs and
  bumps leave it alone, and a tuck with it.
- **A landing over `EFH_CLEAN` (1.5 m) dips it once,** by 0.25 to 0.5 m by how hard it was, at its lowest after 0.1 s. The aim dips
  as well as the eye, since the snow behind a rider on a steep pitch can leave the eye no room to drop. Three landings at an
  EFH of 1.7, 2.0 and 2.6 m moved the rider 2.6°, 2.6° and 3.3° up the frame, back within 0.2° in 0.62–0.67 s.

On foot, on skins, on a rail, a wall or a web, and down after a crash, it stands where it did, and looking round goes by the
usual 6 m place. `tools/probe_chase_camera.gd` compares the two cameras. With `bomb` it holds W and never brakes, as a player takes a hill
and the autopilot doesn't. Down James Street from First Hill for 45 s that way (up to 147 km/h), the camera's middle place over
54 km/h went from 8.2 m back, 1.4 m over the snow and 77° to 6.0 m, 1.0 m and 85°; it looked round 2 times before and 0 now, and moved over
1 m in a frame 3 times before and 0 now. Down W3's six runs on the autopilot the swaps within 0.5 s of the last are as they were
(1 in all), the ray to the head is blocked in no frame and the eye never comes under 3 m, nor do they on the five bombed runs. On the slopestyle an air
of 1.2 s takes it from 6.9 m to 9.9 m from the head, and one of 2.4 s to 11.0 m; the landing was in the frame for all of each air, as it was before. Terrain3D
builds its collider round the camera, so the probe also hashes the rider's place and speed on every tick: all 11 rides are the
same to the bit behind either camera. Known limits: nobody has played it yet; the flight is followed without drag and only to what collides on layer 1, so an
air over water counts as a long one; and bombed down Blueberry Chutes the camera's angle crosses the probe's 20° line quickly
5 times where it did once, while it looks round 3 times rather than 4, so these are glides over the line, not swaps.

Water (the Sound, the lakes, Colman Pool, Drumheller Fountain) carries the skis while they plane on it, as in a spring pond
skim. Planing lift goes with speed squared times the trim angle, so the skis trim up as they slow; below
6 m/s (22 km/h) the trim they would need stalls them, and the skier sinks. Planing costs the lift tilted
back by the trim (g tan τ, 12° at 6 m/s) and skin friction on 0.2 m² of wetted ski, and there is no
pushing off water. From 10 m/s the skier skims about 20 m, from 13 m/s about 43 m, and from 14 m/s the
length of Colman Pool. The West Seattle run skims the pool on its way to the Fauntleroy ferry. Drumheller
Fountain's capstone stands 0.69 m over its water, too high to ride out over, so a skier can skim into the
pond but not out of it.

**The Sound reaches the whole map (task O1).** Its collider is a plane, a `WorldBoundaryShape3D`, which Jolt builds as a
square `physics/jolt_physics_3d/limits/world_boundary_shape_size` a side round its body. That is 2000 m unless the project
sets it, so the water stopped about 1 km from the map's origin, short of West Seattle, and a rider off Alki Beach or the
Fauntleroy dock went through it to the sea bed. `project.godot` sets 40 km, enough for the map's farthest edge, 16.4 km
south of the origin. In the Jolt that Godot 4.7.2 ships, a plane meets a shape, a cast or a ray by the plane's equation
alone (`PlaneShape::sCollideConvexVsPlane`, `sCastConvexVsPlane` and `CastRay`); the size sets only its bounds, and the
face it gives a contact is sized to the other shape. A box would have met the rider through GJK against corners 15 km
away. So inside the old square nothing moved. The city's ride traces are the same byte for byte on all three planks
(15 runs each, 10,953 s ridden), and a skim in Elliott Bay 900 m from the origin is 38.24 m long and sinks 239 ticks in,
under either size. `test_puget_sound.gd` sets a standing skier down at 13 m/s heading out to sea there, 300 m off Alki
Beach and 300 m off the Fauntleroy dock. At each it planes, slows every tick, sinks after 38.24 m in 3.98 s, and is put
back 2.02 s later. On the High Point run, set down beside the dock, it is put back at its checkpoint. Dropped 1 km and
4 km from the origin on one bearing, it meets the water at 3.9270 m both times.

The plane lies under all the land too, at the Sound's level, so ground under that level is water anywhere on the map, as
it was already drawn. 1.56 km² of the map stands within 1 m over it (on 10 m cells), almost all of it on the shore. Terrain3D
builds its collider only round the camera, so elsewhere a ray down goes through the ground to the plane. The three
readings that look down past the ground for water, the rivals' corridors (`rivals.gd`), the survival's spawns
(`survival.gd`) and the heli's landings (`heli.gd`), read a water hit at the Sound's level under ground that stands over
it as that ground (`Survival.CityWorld.sound_under`). A lake's or a pool's mesh is water wherever they meet it first, as
before. With the raised plane and without that rule,
the rivals' corridors closed along the low ends of 8 of the 12 hand-picked runs, and the survival turned down 52 more of
Alki's 1,500 spawn tries as water. With it, both read as before. Inside the old square the old plane had done the same
to two runs, First Hill to Smith Tower and Beacon Hill to the stadiums. Their rivals now take the corridor there as on the
other runs, and finish 1.5 to 4.7 s sooner (Ghosts and rivals). The survival and the free-ride counted a rider 1 m under
the Sound's level as sunk, since the water wasn't there to sink in. They now go by the body's own `sunk`: the rider's, and
on foot the walker's, in over the knees with 0.5 m of water over its soles. The walker looked for that water from its
head down, and a ray that starts under a surface doesn't meet it, so a walker off a dock's end, soon deeper than it is
tall, read dry again and was never put back. It now looks down from 800 m over its soles (`walker.gd`'s `SKY_M`), which
also holds for a walker deep in a lake, and `test_walker.gd` walks one off the end of the Fauntleroy dock: it goes 19 m
under and is put back for "sunk" 2.0 to 2.1 s after going in, as the look comes every sixth frame.

Known limits:

- **A new reading has to keep the rule.** A ray that looks down past the ground on the water layer meets the plane
  under the land wherever the terrain has no collider yet. The rider's own reading looks 0.3 m down where the camera is,
  and the autopilot keeps the higher of the ray and the terrain's height, so neither needs it.
- **Green Lake's water lies under its ground.** `20_merge_dem.py` fills the terrain from the shore where CUDEM has no
  bathymetry, and at Green Lake that left `lakes.glb`'s water (130.41 m) up to 5.5 m under the ground, so a rider
  stands on the terrain there while the readings above, where their rays reach the water, read it as a lake. That was
  so before; the rule leaves lakes alone so as not to change it, and `test_puget_sound.gd` checks they still do.
- **A fall line ends at the shore.** `40_courses.py` ends a trace on its first water cell, and until task F2 the Uptown
  fall line's last point was 1.26 m under the Sound's level. `51_runs.py` now ends each on ground at least 0.3 m over it
  (The fall lines, ridden): Uptown and Queen Anne, which share their end, 0.59 m, West Seattle 0.47 m. A rider who rides
  on past a finish can still reach the water and sink. Capitol Hill's ends 0.31 m over the Sound's level on Portage Bay's
  bed, 6 m outside OSM's shoreline, so 4.4 m under the lake's level: the lake is drawn only inside that line, and the
  rider finishes there on the ground, as it did before F2 at about that place.

### Tricks, landings and crashes

In the air, J/L spin the skier at 540°/s and I/K flip it at 360°/s; A/D still turn the skis at 230°/s
as before. Shift grabs, counted once held 0.2 s. A line under the clock names the tricks as they come
round: whole flips (Backflip, Double frontflip), then the spin in half turns (180, 360, 540 …), each once
it is within 30° of whole, then the grabs. The rates are choices, not measurements. At 540°/s a 1080 fits
in 2 s of air, about what the big air planned at Lumen Field gives: 16 m/s off its lip lands 30.5 m out
(`docs/GAME_LOOP.md`).

Every landing after 0.15 s in the air is measured. Its equivalent fall height (EFH) is v⊥²/2g, with v⊥
the speed into the snow at touchdown: the height of a vertical drop that meets the ground as hard
(McNeil, Hubbard and Swedberg 2012). Up to 1.5 m the landing is clean. That is the US Terrain Park
Council's limit, which McNeil et al. take as the most a young athlete absorbs with control. Over 3 m it
is a crash: McNeil et al. call 3 m "probably still too large", and a 3 m fall calls out a trauma team in
Germany (Moore et al. 2021). Between the two the landing is hard. The skier stays up but has lost
control, which the game models as the skis skidding through the impact. Every impact takes μ·v⊥ off the
speed along the snow, with the μ of what meets it: gliding skis (0.035) on a clean landing, a skid
(0.035 and 0.35, so 2.1–3.0 m/s off) on a hard one, the skier's clothes (0.3) in a crash. The landing
must also be lined up, within 30°:

- **The skis with the way the skier flew**, seen from above (when it flew faster than 2 m/s). A near-vertical
  drop lands as it likes, and the edges hold the slope after it. Skis within 30° of backwards are a
  switch landing: they are brought round at a cost of 30 % of the speed, as before; there is no riding
  switch on skis. A snowboard rides on switch at full speed (Rider profiles, below).
- **The body with the slope's normal.** Without a flip held, the body lines up with the snow under it in
  the air (a ray straight down, as a skier spots the landing), so a plain jump or drop onto a steep
  landing comes down upright. A flip turns the body about its side from there.

The charged jump still adds 3–7 m/s off flat or falling snow. Riding up a kicker or a rise (more than 6°
up, faster than 6 m/s), it pops at most 1.2 m/s square off the snow, the most McNeil et al. measured.
With the full 7 m/s, the Lumen Field big air would land every speed at 5.4–7.6 m EFH (`docs/GAME_LOOP.md`).

Off a built corner with no snow past it, the rider flies on as it rode (task I13). The body's contact with a corner
reads as a floor up to 55° round it, and the rider keeps its speed along the floor it reads. So off a 2 m ledge, a box
on the terrain's layer as the city's decks, roofs and stairs are, the frame the body spent over the corner decided the
landing: at 14 m/s it left 53.8° down, and of 43 speeds from 3 to 24 m/s, 42 left 2.8–55.5° down. Godot's own floor
snap did it going level (the rider's rule for a kicker's lip only ever applied going up), and so did the 2 cm safe
margin, which reaches the corner from a body a few centimetres short of the edge or past it, even with the snap's
length at 0. Now, on something built, a frame lets go before its slide when no snow is within the snap's reach under
where the velocity takes the soles in two frames (0.62 m: the 0.6 m snap and the 2 cm margin Godot grows the body by
for it), the look-ahead a kicker's lip already had, and the flight's first 0.15 s, too short to count as a landing, has
no floor to find while that stays so. Every one of the 43 speeds now leaves
level and lands on the slope, at 1.78–4.46 m EFH, on each profile (`test_rider_physics.gd`), and the autopilot's flights
land within 0.01 m EFH of the rider's off the ledge at 13.8 and 19.7 m/s (`test_contracts.gd`). The snow is found with a
1 cm ball dropped through that reach, not a ray: Jolt's rays miss a heightmap within micrometres of its grid lines, and
a course straight along a cell's edge then read every slope as a corner. The ball starts 0.5 m (`STEP_UP`) over the
higher of the soles and the look-ahead, since it meets nothing it starts under or inside: started from the look-ahead,
it began under the snow when the velocity pointed into it (on the snow beside a model, Volunteer Park's board went
from 17 to 12 m/s in a tick), and inside a riser the rider would step up, so the rider let go and hit the riser as a
wall (I13's ride review). "Built" means neither the body's nearest contact under it nor what lies straight under the soles' centre within the
snap's reach is the terrain or a feature (Jolt's overlap query meets no trimesh, so that too is found with the ball). Down
a 40° model onto level snow at 15–25 m/s the rider now stays on the snow and keeps its speed as before, and it steps up
risers of 0.25–0.48 m at 6–25 m/s as before, start for start (`test_rider_physics.gd` and the review's probes). Its
known limits:

- **The terrain and the features hold.** On Terrain3D's ground the snap holds the rider down as before, over the crests
  nobody built, the rollovers the autopilot read as lips until I18, and steps the snow under the line can't tell from them. Letting go there too threw
  riders off steps they had ridden down, on Capitol Hill and Pike Street and at Crystal's Neanderthal, and added five
  falls. So it does on every built feature (Built features, above): a takeoff keeps its own rule for its lip, and a
  berm, a roller or a race's bank is shaped snow. A rider who rides up a berm's wall meets its top going up and away from
  it, and letting go there threw the Admiral Way cross's riders off at up to 20 m/s upward: in `test_events.gd`'s
  bracket the player qualified 16th, not 1st, and a rival hit a building at 14.1 m/s.
- **A riser of up to 0.6 m keeps the snap's hold.** With snow in reach past a curb or a stair, the snap holds the rider
  down onto the corner as before (no let-go off a 0.59 m riser at 3–24 m/s, `test_rider_physics.gd`). The Salish
  Steps' 0.5965 m risers are within it by 3.5 mm: `market.py` builds them to at most `FLOOR_SNAP`, and
  `tools/check_copies.py` now holds that number to the rider's. A flight of such risers rides as a slope (next).
- **Slow, the corner still turns it.** Under 3 m/s two frames' travel falls short of the 0.11 m round the corner that
  the safe margin reaches: at 2 m/s the rider leaves 3.8° down, and at 1.5 m/s 23°. Under √(g r) = 1.7 m/s a 0.3 m body
  rolls over a sharp edge rather than leaving it.

Down a flight of built steps the rider rides the slope through the nosings (task I19), as it rides the city's other
stairs, which the terrain's 2 m grid already draws as slopes. A body 0.3 m round reads a nosing as a floor of 0 to 55°,
and from 0.25 m past the corner it meets no floor at all until the next tread, so which frame met which corner decided
the speed: down 24 of the Salish Steps' 0.5965 m risers on 0.62 m treads, from 16 starts 1 cm apart, the board's speed 1 s
past the edge lay 2.3 m/s apart at 3 m/s, 8.2 at 5.15 m/s with 5 falls, and 9.3 at 8 m/s with 14. Now rays find the
nosing behind the soles and the next one ahead, the body's round end keeps to the plane through the two, and the pull, the
edges and the landing read that plane's normal. From the same starts the speeds lie 0.11 m/s apart: 8.84–8.95 m/s from 3,
11.08–11.18 from 5.15 and 13.82–13.92 from 8, with no fall, on skis and the board alike (`test_rider_physics.gd`). Across
the steps, 75° off their fall line at 15 m/s, they lie 0.04–0.05 m/s apart: the riser is looked for beside the rider as
well as behind, since behind alone its reach shrinks with the angle and left them 1.7–1.8 m/s apart (I19's ride review). Let go
0.3 m over the flight at 4 m/s, from 12 places, the rider lands clean at 0.36–0.61 m EFH; before, at 0.20–3.87 m, and 9 of
the 12 crashed. The tilt of such a landing is read off the tread, which is level, not off the nosing's corner: a fall at
0.05 m EFH was one only by the corner's normal. What counts as a flight, and its known limits:

- **Risers of 0.1–0.62 m and treads of up to 0.95 m, level within 3.6°, down a slope of at most 55°.** The least riser is
  the building code's (4 in, IBC 1011.5.2), under which a seam in a deck would read as a step; the most is the floor snap's
  reach, for the next riser down (the one just passed may be 0.65 m, as Savery Hall's 0.63 m is). The deepest tread is a
  choice: a landing deeper than that is ridden as the level floor it is. Past 55°, the steepest floor the rider stands on,
  the steps ride as before. A tread that ends at a wall, as between two low sides, is a channel and no flight.
- **Thirteen of the city's landmarks have such steps on a narrow level top** (156 places in a scan of their collision):
  the Overlook Walk, whose Salish Steps these are, the waterfront piers, the Colman Pool slide, Savery Hall and others. Both
  riders ridden across 50 of them, down, up and along at 4 and 10 m/s with nobody driving, fall 208 times in 522 starts on
  skis where `main`'s fell 231 times, and 207 on the board (227): fewer at Pier 54, Pier 57 and the slide, and one more at
  the Salish Steps' foot, which was a drop when I19 counted these (2026-12-18; below). The Bainbridge ferry's places are under the caps of its bulwarks, where no rider gets.
- **Steep steps are fast.** The Salish Steps lie at 44°, and the rider gathers speed down them as down 44° snow, with no
  loss at the nosings: nothing published says what a nosing takes off a ski.
- **Braked, it stops on them.** A plank skidded across the fall line lies along one tread, which is level, so the pull down
  the flight is left out while the brake is on: 5.15 m/s at the top and braked a metre past the edge, the rider stops on
  the flight (`test_rider_physics.gd`). Standing across it without the brake, the edges hold it as on any slope.
- **Up the steps**, on skins they are climbed as before, tread by tread (`STEP_UP`). A rider who turns round on the flight
  rides on up its slope, past risers higher than `STEP_UP`'s 0.5 m; up the Salish Steps' 15 of 420 frames jumped
  0.16–0.29 m, with no fall, where `main`'s rider fell. From the foot they are met as before.
- **It costs 12 µs a physics frame on the snow, 17 on a deck and 47 on the steps**, for its rays, at most 0.3 % of a
  60th of a second (measured on the owner's Mac in the city's own collision).
- **A last riser higher than the snap reaches is a drop.** The Salish Steps ended in one until task F5 (2026-12-19),
  1.32 m over the plaza's snow on Pike Street's line. Their treads run north-south, and the west end of the walk's OSM
  outline (way 1256939020) lies 20° off them, so it cut the two lowest away on the line and four at its south end, 2.4 m
  up. The real steps run on past that outline, 27 m down to the plaza (OSM ways 1320933922 and 1320933923), and
  `market.py` now carries the lowest treads whole out to its westmost corner, 11.4 m² more. On the line they come down
  8.42, 7.82 and 7.22 m to snow at 7.16 m, a last riser of 0.06 m (rays 5 cm apart in the built scene's collision), and
  along the rest of that west face it is 0.35 m at most; the export stops if it would pass `FLOOR_SNAP`. With nobody
  braking, from seven places across the deck, 7 of 21 starts on skis and 8 of 21 on the board fell at the old foot, and
  none at this one (F5's ride review). The autopilot takes the lip of such a drop by its landing, at 4 m/s there
  before F5: it had read the pitch across the drop, 53° on level snow, and passed a fall at 8 m/s as soft. Off a model's
  edge it reads the snow at the foot; off the terrain's own faces, where that moves the lips of 37 more courses, it reads
  it as before (task I29).
- **The foot of a flight isn't judged.** The rider keeps to the snow from the last nosing onto the plaza, so no landing is
  counted, as at the foot of any slope it rides down. With no drop to brake for, the autopilot meets the plaza at 16.5 m/s
  on skis and 16.4 m/s on the board, 11.3 m/s of it downward, and is still at 15.4 m/s 2 m on. Landed from the air, that
  would be about 6.5 m EFH.
- **The corner F5 filled has a south side.** It stands 1.0–2.1 m over the plaza, 3.5 m south of the line. A rider crossing
  there northward at 10 m/s hits it and falls, where they slid along the outline's slanted end before. No course does.

A wall is met like a landing. Faster than 7.7 m/s into it, the speed of a fall from 3 m (and about the
8 m/s the ride test has always counted as a crash), the skier crashes and stops where it hit. Slower,
the wall takes only the speed into it, as before. Ski helmets are tested at 5.42 m/s (EN 1077) and
6.2 m/s (ASTM F2040), between the clean and the crash speeds.

A crashed skier is down and ignores the keys. It slides 0.5 s on its clothes (μ 0.3: Nachbauer et al.
2016 measured 0.19–0.48 for ski fabrics on snow, and only the roughest enough to stop a sliding skier on
beginner and intermediate slopes). Then its skis come round below it, across the slide, and the edges
stop it as they stop a skid. 0.8 s after it is under 1 m/s, and at most 2 s on the snow after the crash, it gets up
facing the way it slid and rides on. The 0.5, 0.8 and 2 s are estimates. The 0.5 s and the 2 s count only the time on the
snow (the owner's calls on 2026-11-06, tasks I4 and I5): a rider that crashes into a wall 44 m over flat snow falls 3.00 s, lands down,
and gets up 0.78 s later, where before the 3 s in the air counted and it got up the frame it landed. Over a 30° slope the same
crash lands at 13.5 m/s and slides 0.50 s on its clothes before the edges dig in, where before they were in 0.02 s after it
landed. The HUD's trick line says how
each landing went: "Landed", "Hard landing", "Stumbled" or "Crashed", with the EFH and why.

**Trick keys at GO.** A rider starts 0.15 m over the snow, which is 0.18 s of air, too short for any trick. So trick keys count for
nothing until it has come down (task T7, the owner's choice on 2026-11-04), and a key held across the touchdown stays dead until it is let
go: a player presses again. This holds on every start, since all of them go through `place()`: a first start, Restart, R, a free-ride's
put-back and a bus trip. Clicking back in from the walker puts the rider on the snow with no drop, so it has nothing to hold back. What the keys do in that drop without the gate, read from `rider.gd` and measured on `main`:

| Input | In the drop, ungated | Gated | Why |
|---|---|---|---|
| Flip | 66° of body, past the 30° a landing allows: a crash at the gate | Yes | The crash the owner asked to stop |
| Kickflip, heelflip | The deck comes down off the feet: a crash | Yes | The same crash, through the deck |
| Shove-its | The deck comes round in the drop: a "Pop shove-it" paid at GO | Yes | A trick nobody did |
| Spin | 99° round and no crash, since a drop with no travel lands as it likes, but the rider faces off the line at GO | Yes | The owner named it |
| Grab | Counts from 0.2 s, which the longer starts reach; on a deck, a manual once it's moving | Yes | The owner named it |
| Steer | Up to 41° round, no crash | No | Not a trick, and every bot steers in the drop, so gating it would move every ride |
| Tuck, brake | Name the grab and set the drag in the air; no crash | No | They work on the snow the rider is about to meet |
| Jump | Charges and pops on the snow only, and a pop from rest lands upright | No | The crash doesn't come through it |
| Wall key | Rides at 5.6 m/s or more, and a start has no speed | No | Can do nothing here |
| Web | Can pull the rider away, no crash in the drop | No | Not a trick; taking one ends the gate (below) |
| Skins | Change over only on the snow, and on skins every trick key is off anyway | No | Can do nothing here |

"Come down" means the first touchdown. A start can't roll off a lip before it: `place()` leaves the rider no speed and nothing in the air
gives it any, so it falls straight down, and rolling takes a touchdown first. Placed as `ride.gd` places it, it meets the snow within
0.233 s at all 274 run starts (Winnie Chute 2, after 0.25 m) and within 0.50 s at all 1,667 starts and 100 m checkpoints (Sticky Wicket at
400 m, after 0.96 m), read by a scratch probe that placed a rider at each and let it fall. A key pressed in a fall that long is ignored
like any other, which costs at most half a second of air with no speed in it.

Two real airs come before any touchdown, and keys count in them. A web taken in the drop ends the gate as it takes hold, though a key held
since before then still has to be pressed again. A heli's door (`drop_for_real()`) is 1.2 m and 0.49 s of air, room for a 180. By the same
rule, the owner's on 2026-11-04, a key already down when it opens stays dead until it is let go, so a flip held through the door lands clean
with no trick, where it used to turn the body 176° and crash it. A key pressed after that counts at once, and the fall stays a real air: a
flip pressed in it and held on still crashes. The gate sits between a driver and the rider, so a test that sets the fields by hand, with no driver, flies as it asks.

Known limits: a key first pressed on the tick of touchdown or the tick after, or on the door's first tick, reads as held, so it needs pressing again. A stick pushed from
half to full the same way is the same press, and only coming back to the middle or going the other way makes a new one: that follows from the
code, and no test drives a pad's axis.

**The rider's mode.** `rider.gd`'s `mode()` reads what the rider is doing from its flags, in the order its physics frame
applies them (task I4): down, sunk, changing over, on skins, on a wall, on a rail, on a web, then on the snow or in the air.
Down comes before sunk because a fallen rider's frame is its slide, which sinking only slows; a crash onto water is both.
Stepping out of the bindings, the boost, a change-over, the web, a rival's touch and hunt, and the HUD's trick line all read it,
each with the same result as the flags it replaced in every state a ride reaches. The HUD differs where two held at once: a
rider sunk on skins used to read "On skins" until it was put back, and one that crashed on a web "Web" for that frame. The
figure keeps reading its pose's own flags, since the walker, the ghosts and the captures pose it with no rider behind them.
`test_rider_physics.gd` reads `mode()` in each state and for each pair of flags in its order, set by hand.

Entering a mode from outside: a knock from a rival (`knock_down()`) on a rail or a wall ends the grind or the ride first,
with "knock", and a crash lets go of a jump being charged, so a rider knocked down mid-charge on a rail no longer pops off
it at 3 m/s. The lock onto a rail asks the same crash tests as a landing on the snow, from one function (`_crash_why()`).
When P hands the rider to the autopilot, the autopilot holds the spin, flip, grab and the deck's flicks at nothing, so a key
held as P is pressed lets go instead of flipping every later air into a crash.

For the scoring and the judges (Trick runs, combos and boost; The judges) the rider emits `landed(landing)` after every landing: the
EFH and v⊥, the result (clean, hard, stumble or crash) and why, the skis' and body's angles off, whether it was
switch, the spin and flip in degrees, the grabs held and the trick names. It emits `crashed(crash)` for
landings and walls. Both are kept since the last placing in `rider.landings` and `rider.crashes`.

Sources: McNeil, J. A., Hubbard, M. and Swedberg, A. D. (2012), Designing tomorrow's snow park jump,
*Sports Engineering* 15(1):1–20, https://doi.org/10.1007/s12283-012-0083-x. Moore, J. K. et al. (2021),
engrXiv preprint, https://engrxiv.org/preprint/download/1585/version/2410/3268/2398. Nachbauer, W.,
Mössner, M., Rohm, S., Schindelwig, K. and Hasler, M. (2016), Kinetic friction of sport fabrics on snow,
*Lubricants* 4(1):7, https://doi.org/10.3390/lubricants4010007. The helmet test speeds as Sweet Protection
states them: https://www.sweetprotection.com/eu/en/certifications-and-decelerations-of-conformity/about-certifications

### Wall rides

Hold E and meet a wall at a shallow angle, and the rider goes on to it instead of being stopped by it. It
takes a face within 15° of vertical on a built thing that stands at least 2 m over the soles (a `wall` spot,
a building, a model), crossed at 5.6 m/s or more and no more than 45° off the wall, at 1.5 m/s or more into it
(7° at 12 m/s, so a brush along a wall is not a ride), with the plank lined up as a landing must be (30°). The 2 m and the 20 km/h are the lower ends of the wallride row in
`docs/STREET_SPOT_REFERENCE.md`, which are estimates; 15°, 45° and 1.5 m/s are choices. Faster than 7.7 m/s into
the wall it is still a wall met, and a crash. A wall is something built, a `StaticBody3D`, to get on and to stay on: streamed tree trunks and boughs and the terrain are not ridden, and a ride that meets one leaves the wall at the end of what was built (`test_rider_physics.gd` holds E at a wall whose collider is a plain node, as theirs are; before this check a held E rode them). A trunk standing in a wall's face is ridden past along the wall, and one met at over 7.67 m/s into it is a crash.

Going on to the wall, the plank turns up it and hands 75 % (the profile's `carve`) of the energy of the speed
into the wall to speed up it, as a carve hands speed back along the skis. Met going down a street, that speed
takes from the fall instead of turning it round: at 15 m/s down a 15° street, 10° towards the wall, the rider goes
from falling 4.16 m/s to falling 1.61 m/s, and comes back to the street clean. It takes μ·v⊥ off the rest, as a
clean landing does. So the wall never adds speed. After that nothing presses a plain wall against the plank:
only gravity and drag act, and the rider flies along the wall as it would beside it. The share of energy turned
up the wall is a choice, and the snowskate's lower `carve` (40 %) gives 6.39 m along and 0.46 m up in the same test. Nothing here was measured from a real wallride, and a real rider's legs and a real wall's
foot decide it.

| In at 12 m/s, off the wall | Into it | Up the wall | Along it | Time | Landing |
|---|---|---|---|---|---|
| 25°, the test wall (predicted 8.79 m, 0.87 m) | 5.1 m/s | 0.87 m | 8.78 m | 0.85 s | clean, 0.85 m EFH |

More height takes more speed into the wall, a jump or a bank. A full jump first (7 m/s) goes 2.2 m up a 3 m
wall and over its top, which it stands on. A 30° bank running into the wall at 14 m/s goes 0.80 m up the wall
from the bank, where the same speed with no rise goes 0.55 m. The height is paid for on the way down: a landing
is measured as any other, so a drop of more than 1.5 m onto flat ground is hard and of more than 3 m a crash, unless the rider
has kicked off onto something else or gone over the top. Barely reaching the top, the soles catch the wall's edge, at
a contact far more than 30° off the body. That is a stumble and not a crash, as is a steep roof that starts at the wall's top, whose pitch the body hasn't lined up with yet: the rider stays up, pays a hard landing's
friction and keeps 70 % of its speed (a choice). At a 3 m wall on skis or the board it takes rising at 6.8–7.2 m/s,
where 7.3 m/s lands clean on the top. At 6.8–7.0 m/s the rider then drops back off the edge, a landing of its own at
the foot of the wall; at 7.1–7.2 m/s it ends up on the top. On the snowskate the stumbles run from 6.9 to 7.4 m/s. A stumble needs the first touchdown since the top, within 0.5 m of the height the
rider left the wall, with no flip past 30°. Flipped on the way over, it crashes on the same edge. A jump let go on the wall kicks off it at the jump's
3–7 m/s, square off it, and the skis turn to the new travel; 3 m across, the next wall can be ridden in turn.
Letting go of E drops off the wall, and a wall that bends away by a little is followed round the bend. An outside
corner ends the ride, and an inside one is met like any wall. Over a `wall` spot, which S2 also counts as a ledge, a rider that comes down on the coping within 30° of its line locks a grind (at 7.5 m/s, 0.22 m EFH on skis) instead; rising past a wall spot's top doesn't lock it.

The rider emits `wall_rode(ride)` as each ride of 0.15 s or more ends (the air a landing counts from) and keeps
them in `rider.wall_rides`: its name (on a board,
frontside with the chest to the wall and backside with the back to it), the speed in and into the wall, the
distance, the height gained, the time, what it hit and how it ended. The scoring pays it from those (Trick runs, combos and boost). The HUD's trick
line says "Wallride", then the distance and height. The autopilot never rides a wall.

Known limits: the capsule stays upright and only the figure leans out from the wall, so the view is unchecked
headless (`capture.gd` has no wall ride view yet; a person should look at the lean). No run or event asks for a
wall ride, and S8's finder marks only 3 walls with a run-in (Street spots).

(Its facades are scanned every 150 horizontal metres of a run, as a course measures it, so grading a run's ground doesn't move them. The count is of where that scan lands, not a property of the ground: a change to a run's route can still move it.)

Of the sites `test_wall_rides.gd` tried in the city, 8 of 32 were set aside on every profile: on 5 the ground at the
start of the run-in wasn't near level, and on 3 something stopped the rider before the wall. The test allows at most 12 of
a set (now 3 and 5), and at most 3 of a set to the ground coming up (now none). Steep Seattle makes many a fall: 2 of
the 24 rides end in a crash on every profile, 1 of each set's 12, where the test allows at most 3: into the wall at spot 2241 and on a Pike Street facade.

S8 fixed two faults in this test. It read `on_snow` six frames after placing the rider 5 cm over the floor, but on the flat
the rider touches at the 6th frame and is on snow at the 7th. So it set aside about half of all sites as having no floor,
when all 85 wall spots that got that far read on snow within 8 frames, and 38 of the 43 it had skipped then rode the wall.
And it took walls by `spot_id`, a place in a list sorted by height, so the count followed which walls came first. S7's
spots read 31 against the limit of 25, and the pre-S7 spots that main's checkout still holds read 10, on the same code.
About half of the sites in each read false at the sixth frame (48 % and 51 %), but pre-S7's tallest walls were over-reads on
hillsides (the first 20 stand on a median of 13.2°, 20 % caught) and S7's honest heights put walls on the flat first (5.8°,
80 % caught). From each wall's own score, random orders of the same walls ranged from 9 to 37.

The test now waits for the floor, up to 9 frames, and takes walls in OSM way order, with F1's facades scanned in horizontal
metres, so a rebuild rides the same ones. No wall rule changed. In 20,000 random orders set-aside reaches 16 at most, but the sample still
matters for crashes: 13 of the 73 walls with a clear run-in on skis end in one, so about 13 % of random orders on skis and
the board would go over the limit of 3. Way order and the old order both pass. The owner lowered the limit from 25 to 12 on 2026-11-03, one set-aside for each site
ridden, once F1's and S8's fixes together read 3 and 5. A stumble's tall-wall case is a plain fall: dropping back off the edge of a wall over 3 m is a crash.

### Rider profiles: skis, the snowboard, the splitboard and the snowskate

What the rider stands on is a resource, `scripts/rider_profile.gd`, with one file per plank:
`riders/ski.tres`, `riders/snowboard.tres`, `riders/splitboard.tres` and `riders/snowskate.tres`. The body stays in `rider.gd` (its 80 kg, the jump, the
spin and flip rates, the landing rules, the fall and the getting up); the profile holds the plank's
friction, drag areas, edge grip, carve share, turn rates, push, planing numbers, how a switch landing
is taken, and the stance. The autopilot plans with the profile's brake and push, so it rides either.
The run menu lists them. Skis and the splitboard each have a second profile, for the walk up (Skins and the splitboard, below).

| | Skis | Snowboard | Source |
|---|---|---|---|
| μ gliding, braking, skidding | 0.035, 0.65, 0.35 | the same | the same P-Tex base on the same snow (Playing, above) |
| Drag area standing | 0.5 m² | 0.5 m² | a boarder stands sideways but with the shoulders open; taken as the same, an estimate |
| Drag area tucked | 0.22 m² | 0.35 m² | the world records on the same Vars track (Chabrières): skis 254.958 km/h (Ivan Origone, 26 March 2016), snowboard 203.275 km/h (Edmond Plawczyk, 3 April 2015); on one slope the terminal speed squared goes with 1/drag area, and (254.958/203.275)² = 1.57 times 0.22 m² is 0.35 |
| Edge grip, 1/s | 10 both edges | 10 toeside, 8.5 heelside | the heelside edge is held through the highback with less range than the ankle gives the toeside; the 15 % is a choice, not a measurement |
| Carve share, turn rates, push | 0.75; 2.6 and 0.85 rad/s; 2 m/s² to 6 m/s | the same | no figure found to tell them apart; a skateboard-style push is taken as a skate |
| Landing backwards | skis brought round, 30 % of the speed lost | rides on switch at full speed | a twin-tip board is symmetrical; the rider's chest now faces the other edge |
| Planing stall speed | 6 m/s | 5.3 m/s | lift goes with the base area times v² at the stall trim: a 156 cm board of mean width 27 cm (a Burton Custom 156: 25.2 cm waist, 29.4 cm nose and tail) is 0.43 m², two 170 cm skis of mean width 10 cm (128–84–112 mm) 0.34 m²; 6 m/s × √(0.34/0.43) = 5.3 |
| Wetted area while planing | 0.2 m² | 0.2 m² | Savitsky's planing lift gives a wider beam a shorter wetted length at the same lift, so the board's is no larger; taken as the same |
| Stance | facing forward | regular (left foot forward, chest to the right edge), shoulders 25° open towards the nose | the figure, and which edge is which; goofy is `stance = -1` |

The board rides sideways. Its edges are heelside and toeside rather than left and right: a sideslip
towards the chest's side is held by the heelside edge and the other way by the toeside, so a heelside
skid or turn sheds its sideways speed at 8.5/s against the toeside's 10/s, and from 12 m/s, 6 s of
turning on the heelside ends at 5.90 m/s against 6.15 on the toeside and 7.70 straight. A landing
within 30° of backwards leaves the board riding switch: the heading turns to the travel at no cost,
and the chest faces the other edge, so heelside and toeside swap, and so do frontside and backside.
Spins are named for the body: frontside when the chest leads the rotation round (a regular rider
spinning left, counter-clockwise from above), backside when the back does, and "Switch" in front when
the air was taken riding switch; flips are flips on either plank. The grabs are named for the board:
with W a nose grab, with S a tail grab, else an Indy. A 180 lands switch at full speed; a second one
lands regular again.

What a board rider gets from these numbers: 4 % slower down a 20° plane after 6 s tucked (18.3 against 19.1
m/s), the same terminal speed standing, a skim that stalls at 5.3 instead of 6 m/s but costs more air drag
tucked, and a 180 that rides away rather than costing 30 % of the speed. On the gate's rides it comes off Colman
Pool at 8.6 m/s and the skis at 7.7, as the bluff path's knee sends them (Known limits). The autopilot rides every run on it: the city 21/21, Baker 45/45, Stevens
75/75 and Crystal 139/139, with 9, 6, 0 and 2 falls (skis: 7, 4, 1 and 4), all listed in Falls the autopilot
still takes and The fall lines, ridden. Known limits: the heelside figure is a
choice, and the push and turn rates are the skis'.

Sources: the speed records, https://en.wikipedia.org/wiki/Speed_skiing_world_records, with the days from the
reports of each meeting (Euronews, 26 March 2016, https://www.euronews.com/2016/03/26/video-italian-duo-break-speed-skiing-world-records;
AFP in The Local, 3 April 2015, https://www.thelocal.it/20150403/italys-origone-sets-new-ski-speed-record); the
board's widths from Burton's Custom size table as retailers print it (Blue Tomato, Custom 156: nose 29.43,
waist 25.2, tail 29.43 cm, https://www.blue-tomato.com/en-GB/product/Burton-Custom+156+2023+Snowboard-680053);
Savitsky, D. (1964), Hydrodynamic design of planing hulls, *Marine Technology* 1(4):71–95,
https://doi.org/10.5957/mt1.1964.1.4.71.
### Grinds

Land on a rail or ledge, or ride into its end or side, with the travel and the plank within 30° of its
line, and the rider locks on the frame the body touches it (`rider.gd`, `_try_grind()`), never before; 45° off misses, and the spot stays a wall or
a floor as before. Only spots S1 marks rideable lock (40° or less on the engine ground; 310 rails), and
not a retaining wall's 5 cm coping, which is the ground. A landing that would crash on snow, too hard
or tilted, misses too; one that locks is judged like any other landing.

On the line the rider slides under gravity, friction and air drag, m v' = -m g sin θ - μ m g cos θ -
½ ρ CdA v²:

| | μ | Source |
|---|---|---|
| Base on a steel rail | 0.2 | polyethylene on clean, dry steel in the [Engineering ToolBox friction table](https://engineeringtoolbox.com/friction-coefficients-d_778.html). A ski base is sintered polyethylene. The table cites no source of its own, and its value could not be pinned to the static or the sliding column, so this is a handbook figure taken as sliding |
| Base on a concrete ledge | 0.3 | a choice, not a measurement: no bench figure for polyethylene on concrete was found, and the slab-on-sheeting values of 0.5–1.0 are not for a sliding base |

All three planks carry the same two numbers (`mu_steel`, `mu_concrete` in the profile): skis and the
snowboard have the same base, and the snowskate's channelled base is taken as the same plastic. From 8 m/s on a level steel rail the rider stops sliding after 15 m, and at 20°
it speeds up, since tan 20° is more than 0.2.

A/D lean. Balance is lean' = 1.2 lean + wobble + 1.0 steer (rad/s), and the HUD shows the lean. The
rates are tuned for play, not measured: the fall is at 35°, full steer saves a lean up to 26° even
against the wobble at its peak, and with hands off the rider is gone in about a second. The approach angle and each bend in the line add half
their angle to the lean. A lean past 35°, or under 1 m/s, drops the rider off the side on its feet with
no crash, and the same rail won't lock again for a second. Only the drop's own height can make that a
crash. The end of the line sends the rider on with its speed; so does a corner sharper than 30°, where
it flies straight on. Space jumps off. `rider.grinds` and the `grinded` signal report each one.

Known limits:

- The line is OSM's, the middle of the stair, so a rail's bends are the mapper's. 84 of the 310 rideable
  rails have a corner sharper than the lock and end there.
- A model or wall standing on the line ends the grind (`blocked`), and the rider meets it as any wall,
  a crash above 7.67 m/s. Another rail doesn't: OSM often has two handrails on one stair, closer than
  the 0.3 m body, so the rider passes through the second bar for the rest of the grind.
- Rail friction leaves out what a bend adds to the normal force, and the rider never leaves the line
  over a crest, however fast.
- The 3× relief makes rails steep, so most of them speed the rider up where the real rail wouldn't.
- The autopilot balances if it happens onto a rail, but doesn't seek one out, and on the 13 city courses
  it never locks on one.
- The lock needs the body to touch the spot, so a rider coming down has to fall on the bar. A capsule's
  round bottom makes that about 0.3 m either side of the line; the side and end of a rail or ledge lock on
  contact. A ledge's side has no check of its own in the gate.
- Nobody has played it yet: the balance rates want a person's hands.

`tools/test_grinds.gd` drops the balancing rider at 8 m/s on the higher end of the 309 rideable rails over the
Sound's water (20 s in the gate). 205 reach the end of their piece, 84 stop at a corner, 13 are blocked, 6 run out of
speed and 1 loses its balance. Of the 201 with no corner sharper than the lock and a drop that pays their
friction, all lock and 183 are slid end to end. The 310th, rail 128 on the waterfront at (−1264, −1572), lies 0.6 to
11.2 m under the Sound's level in `street_spots.json` (its placed top at −1.63 m). Since task O1 the water takes a rider
dropped over it, who sinks, which the test checks; until then the rider went through the drawn water onto it and was
blocked 1.8 m on. The longest whole one is rail 266 (OSM ways 51480299 and
48786854): 52 m, 8.1 to 14.1 m/s. The test takes the rails longest first, and two of one length by `Spots.key_of`, which a
rebuild keeps, as `test_spot_book.gd` does (task G7): Godot's sort isn't stable, and the group's order follows `spot_id`. The 310
have 310 lengths today, so no tie arises and no order moved.

### The snowskate

A snowskate is a skateboard-sized deck on a ski base, ridden with no bindings. `riders/snowskate.tres` is the
single deck (one plank); a bi-deck, which stands the deck on a short ski, isn't modelled. It stands like the
board: sideways, chest to one edge, frontside and backside spins, and switch at full speed.

| | Snowskate | Skis, for comparison | Source |
|---|---|---|---|
| Deck | 21.6 × 82.6 cm, 0.178 m² | 0.34 m² of base | Ambition's 8.5" × 32.5" deck, as retailers list it |
| Planing stall speed | 8.3 m/s | 6 m/s | D1's rule: 6 m/s × √(0.34/0.178) |
| Wetted area | 0.178 m² | 0.2 m² | its whole base, the most it can wet |
| What the edges hold, share of the load | 0.35, so 19.3° across a slope | no limit | no steel edge, only channels in the base; a choice, not a measurement |
| Braking μ | 0.35 | 0.65 | the same friction across the base as the hold; a choice |
| Edge grip, carve share | 4/s, 0.4 | 10/s, 0.75 | "little edge grip"; choices |
| Push | 2 m/s² to 3.9 m/s | 2 m/s² to 6 m/s | 14 km/h, the fastest pace Crockett and Jensen (2007) tested skateboarders pushing at; the 2 m/s² is the skis' |
| Everything else | the board's | | |

**The edges let go.** Skis and the board have steel edges, which this game treats as holding any floor. The deck's
hold is `edge_hold` × the load. It holds a stopped rider across 16.3° and slides out across 22.3°. The plank also turns
no faster than its edges can bring the speed round, v·rate ≤ what they hold, so from 12 m/s, 6 s of steady steer ends at
4.81 m/s where skis end at 6.15. An edge that has let go gives only its hold, with no skid friction on top. The rider
keeps each slide of 0.3 s or more in `rider.slides`, and `test_runs.gd` prints them and writes them to its JSON. A catch of
under 0.2 s carries a slide on; a jump or anything else off the snow for longer ends it, so a slide before a hop and one after
it are two records.

The autopilot plans the deck's turns at 0.8 of what its edges hold (`Autopilot.EDGE_SHARE`, task I17): 2.7 m/s² on the
flat where skis and the board turn at 6. At all of it the steering, which turns the deck no faster than the edges hold,
had nothing left to take back its lag, and ran 1.45 m outside a 60 m turn on flat snow (`test_contracts.gd`). By share
it ran 0.26 m outside at 0.9 and 0.22 m at 0.8. On a plane falling 2° to the outside of the turn where it enters, it
ran 0.21 m outside with no slide at 0.8, against 0.46 m and a slide at 0.9 and 3.54 m at all of it; I17's ride review,
on a cone falling 2° to the outside all the way round, found 0.22, 0.57 and 5.21 m. Its turns are 89 % (√0.8) of the
speed all of it gives. These are at the plan's speed, as `test_contracts.gd` holds the rider to it with the boost. The
autopilot brakes only from 1.5 m/s over that speed (`BRAKE_SLACK`), 12–20 % of the snowskate's turn speeds, so down a
slope it comes into a tight turn faster and still runs wide: in the review's rides, 2.30 m outside a 20 m turn and
2.13 m outside a 40 m turn at the foot of an 8° ramp (5.43 and 8.20 m on `main` before I17), 0.29 m outside a 60 m one
(3.62 m). Task I23 has the slack.

**The deck turns apart from the rider.** In the air U is a kickflip, O a heelflip, M a pop shove-it (a half turn under
the feet) and N a 360 shove-it; on a pad B, X, the left shoulder and d-pad up. They add up: U and N together are a 360
flip, U and M a varial kickflip. A flicked deck turns at 900°/s, a choice that puts a kickflip in 0.4 s, inside the
0.65 s of air a tapped jump gives on the flat. The rider's heading holds while it turns. The landing is clean when the
deck has come round base down within 20° (task D3) and its long axis is within 20° of the feet, either way round, since
the deck is twin-tipped. Otherwise the rider lands off it, with `why` "deck", and S3's crash follows. A plain jump is
named an Ollie. Flipped decks are named once within 20° of a whole turn, so a bail names no trick.

**Manuals.** On the snow, Shift held above 2 m/s is a manual, and with W a nose manual. It counts once held 0.5 s, and
the end in the snow adds μ 0.05 (a choice): from 10 m/s, 2 s ends at 7.72 m/s against 8.64 coasting. It is lost when the
snow's angle changes by 15° from where it began, or at a crash. It takes a new press after that. Each is kept in
`rider.manuals` and emitted by `manualled`, which the scoring pays (Trick runs, combos and boost).

**The autopilot rides 9 of the 13 city courses on it** (skis and the board ride all 13). Phinney Ridge, Red Square and
Admiral to Alki ride since I17 planned its turns inside its edges (the snowskate's traces on 2026-12-08):

| Course | Result | Why |
|---|---|---|
| Lumen Field big air, Admiral Way cross, First Hill to Smith Tower, Queen Anne to the Needle, Beacon Hill to the stadiums, Volunteer Park to Lake Union, Phinney Ridge to Gas Works, Red Square to Husky Stadium, Admiral to Alki Beach | rides | 10.3–559 s, with 0–14 slides |
| Kinnear Park slopestyle | times out | it falls into a building at 628 m at 8.1 m/s and stays pinned there, with 71 hits and 33.5 m off the line at worst (76 hits and 15.5 m on F3's ground, 55 before I17). Since task R7 graded 7th Avenue West's sidewalk it leaves the sidewalk faster and slides out for 7.9 s on the 41° pitch below it at 289 m, which takes it wide, then gets round the bend to the same building |
| Kinnear Park to Elliott Avenue | times out | the same line and building, 127 hits and 33.5 m off the line at worst (131 and 15.5 m on F3's ground, 110 before I17) |
| Pike Street to the piers | 12.5 m off the line | falls into the overlook walk at 8.5 m/s |
| High Point to the Fauntleroy ferry | off course at 3069 m | it slides out at 3056 m on a 49° pitch, 44° of it across the plank, where Lincoln Park's bluff path dips (task F3, Vertical exaggeration), and falls down the bluff; before F3 it came to the pool at 3.9 m/s and sank at 3343 m |

Before I17, planned at all of its edge, the three rode wide of their turns: Phinney Ridge slid out of a turn and stuck at
804 m against a steep bank, 7.7 m off the line, Red Square ran 17.6 m off the line with a fall, and Admiral to Alki 14.5 m
with a fall; since, at most 8.5, 4.5 and 4.1 m. Over all 21 of the city's runs it passes 10, against 8 before, and falls
17 times, against 15. Highland Park fall line, which passed, now runs 13.8 m off the line (9.2 before) with 2 falls. The
gate rides no run on the snowskate, so nothing holds these counts.

Across the 15 courses it slides out 622 times (the gate's traces on 2026-11-06, after task I4). In 547 the slope took the
edge: on pitches of 19.8–55.5° (median 36°), with 19.7–54.5° of that across the plank, against the 19.3° it holds. One is at
19.8°, ten at 20–25°, 13 at 25–35°, 508 at 35–40° and 15 steeper. 512 of the slope's slides are the two Kinnear Park runs pinned
on one 36° pitch at the building, so they count one place many times. A slide ends at anything off the snow's riding for over the
0.2 s a catch may last (an air, a grind, a wall, a fall, a change-over), and the hits there throw the rider off the snow every
few seconds; before I4 a slide went on through those, and the 15 courses slid out 258 times, 152 of them those two runs', with the
same 209 s of sliding on the slopestyle. In the other 75 a turn took it, at a median pitch of 15°. The autopilot still steers as it does on skis, so
some of those are its own line, and a rider choosing a wider line would do better. These four failures are
reported rather than passed: the limits weren't loosened, and the snowskate has no
baseline in `tools/validate.sh`, so a later rider change can move this count without failing the gate.

Known limits: a spin or a flip of the body carries the deck with it, as if held, where a loose deck might leave; a bailed
deck is back under the rider when it gets up. A manual has no balance to keep beyond the 15° rule.

Sources: Ambition's decks (8.5" × 32.5", channelled base) as SkatePro lists them, https://www.skatepro.ca/en/327-33521.htm;
Crockett, K. and Jensen, J. (2007), Kinematic analysis and muscular activity of skateboard propulsion in experienced
participants, ISBS proceedings, https://ojs.ub.uni-konstanz.de/cpa/article/view/555.

### Skins and the splitboard

Skis and a splitboard can walk uphill. T (D-pad down on a pad) changes over: the rider stops, the plank comes round across
the fall line, and after a few seconds the rider stands on `riders/ski_skins.tres` or `riders/splitboard_skins.tres`,
where W walks, A and D turn the plank and S stops it. T again changes back. A solid snowboard and a snowskate have
nothing to walk on, so T says so. `riders/splitboard.tres` is a choice on the menu, with the snowboard's riding numbers
exactly: no figure was found to tell a splitboard joined up from a solid board, so it rides the same runs the same way.
The gate rides the board and not the splitboard, and `test_rider_physics.gd` fails if their numbers part.

The pace is the Munter method, a guides' rule for planning a tour: time in hours = (km of distance + m of height / 100) /
rate, with a rate of 4 going uphill (Carpenter 2022). Over a metre along a plank pitched θ that gives
4 / (cos θ + 10 sin θ) km/h, which is walking pace on the level and falls as the plank steepens:

| Pitch | Along the plank | Height gained | |
|---|---|---|---|
| Level | 4 km/h, 1.11 m/s | none | a walk |
| 20° | 0.92 km/h, 0.255 m/s | 314 m/h, 5.2 m a minute | "most people can average 1,000 vertical feet an hour for a long day of touring" (Roth 2014), 305 m/h: 3 % under |
| 30°, the steepest it climbs | 0.68 km/h, 0.19 m/s | 341 m/h | |

| | Skis on skins | Splitboard on skins | Source |
|---|---|---|---|
| Pace | Munter's rate 4 | the same | Carpenter 2022; nothing found to tell the two apart |
| The most the nap holds | 30° | the same | a choice: no measured slip angle was found, only reviewers ranking skins, and it depends on the snow |
| μ going forward | 0.2 | the same | a choice, for the same reason. It only sets where a plank starts to glide pitched down (11°) and how fast it stops, not the climbing pace |
| Stride builds at | 2 m/s² | the same | the skis' push |
| Turn | 1.5 rad/s, a kick turn in 2 s | the same | a choice |
| Changing over | 2 s | 5 s | a choice, as seconds of play. The splitboard's is longer since the board has to come apart or together, with its clips and bindings as well as its skins (Grant 2015) |

**On skins** the nap grips backwards and slides forwards. Pointing up a slope under 30° with nothing held the plank
stands still (0.000 m in 5 s at 20°); past it the plank slips back, 14.2 m in 5 s at 35°, however hard the rider walks.
The same 35° on a traverse, 45° off its fall line, is a plank pitched 24°, and climbs: 0.88 m in 10 s. That is what a skin
track does, and steep ground asks for it. The edges hold across the plank as they do riding. There is no jump, spin,
grab, grind or wall ride on skins, and a walk into water sinks.

**Real ground at a walk.** A walk moves 0.004 m a frame, which is small beside the body's 0.02 m safe margin. At the
crease between two cells of the terrain, the recovery and the floor snap outran it, and the rider stood vibrating on a 26°
cell of First Hill while its velocity still read 0.22 m/s. So on skins the margin is 0.002 m (`WALK_MARGIN`), and riding it
goes back to 0.02 m. Walked with W held and steered up the line, 40 s each:

| Where | On | Snow's pitch | Height gained | How it ends |
|---|---|---|---|---|
| First Hill to Smith Tower, from 400 m | splitboard | 21–29° | 326 m/h | after 26 s, a cell pitched 30.5° along the plank: it stands there until steered across |
| Queen Anne to the Needle, from 300 m | skis | 25–31° | 324 m/h | after 21 s, a cell past 30° along the plank: the same |
| Skyline, Stevens, from 800 m | splitboard | 15–18° | 297 m/h | still walking |
| Bobcat, Baker, from 600 m | skis | 10° | 259 m/h | still walking |
| Heather, Baker, from 400 m | splitboard | 6–13° | 248 m/h | still walking |
| Queens, Crystal, from 900 m | skis | 6–10° | 214 m/h | still walking |

A walk also looks further ahead for a curb than a ride does (0.06 m, against a frame's move, under the 5 mm the step-up
needs). It steps up a 0.2 m curb on the level, and across a 20° street, where skis stepping up on W stop at it.

**The change-over** has no speed jump, because the rider isn't moving when the profile changes. From a walk or from a
ride of up to 2 m/s (a choice; faster, the HUD says to stop), the speed falls at a brake's rate and never rises. It is
0.000 m/s either side of the change, and no frame moves the rider further than its walk did. The plank comes round
across the fall line first, as a rider stamps out a platform across the slope (Grant 2015), so the riding profile finds
it held on its edges: it slides 0.000 m in the next 2 s, and steered down the fall line it builds speed from rest at no
more than 0.05 m/s a frame. W held all through a change-over back to riding counts only once it is let go, since across
the slope the riding plank's W would step up at 1 m/s at once, on a pitch of nothing. A fresh press of W there does that,
as it does on any rise, from any stop. Changing to skins, W held starts the walk, its stride building at 2 m/s².
`place()`, and so R or a fall off a timed run's course, puts the rider back on its riding plank.

The change-over is one state in `rider.gd`, `tour`: riding, on its way to skins, on skins, on its way back (task I8).
`change_over()` starts one and `_finish_change()` ends it on the other plank. Anything else that sets `profile` (the
menu's pick, an event's start, a free-ride's start, a put-back) ends a change-over under way on purpose: the rider stands
on the plank set, and the countdown, the plank it was going to, the plank the skins went on over, the stride and W held
back all go with it, so the HUD's line is that plank's at once and nothing finishes the change-over later. Before I8 the
setter zeroed only the countdown and left the rest.

**In a free-ride (task D4)** T works as on a plain run, and the ride can start on skins, "from the bus stop up to runs no
lift reaches". **On skins**, beside **Free-ride: pick a start on the map** on the menu, picks a start the same way and
sets the rider down there on them; it is offered on the skis and the splitboard. A bus boarded on skins sets the rider
down on them at the stop it comes in to. Both go through `free_ride_mode.gd`'s `tour_from()`, which places the rider, settles the event
gates round it, so a start on skins in a gate doesn't start its event, and puts the skins on. The map's edge, a sinking
or R puts a rider on skins back on the nearest street or piste still on them, and the HUD says "Back on the street, on
skins"; one put back while changing over to skins stands on its riding plank, and the HUD says the change-over stopped.
An event ridden into from the ride is ridden as any event, with no skins and none of what follows.

**The step-up's budget.** In a free-ride W steps up a rise at T1's pace, 1,231 m/h on 20°, for 10 m of height, and past
that it only holds the rider where it stands: the HUD says "No step-up left: T for skins" (on the solid board, "F to
walk"), and the free-ride's line counts down the metres left. So a short rise is still crossed on W and a long climb
is the skins'. What the rider gains at walking pace or slower (1 m/s along the plank, `WALK_V`) pointing up a rise
spends the budget, whether the step-up, the push or a coast lifts it, so tapping W can't buy a free coast; speed
carried up a rise faster than that costs nothing, since it was paid for coming down. Riding down gives the budget back
metre for metre, up to its 10 m. A put-back, clicking back in, a change-over and the heli leave it as it is, and a new
free-ride, the bus to another map and the ride on after an event start it full. 10 m is a choice: the guides found
describe the herringbone and the side-step for short pitches and skins for a sustained climb, and none gives a height
between them. The free-ride sets `ride.tour_allowed` as it starts and clears it as it ends, and the budget goes with it
(`climb_budget` in `rider.gd`, `STEP_UP_M` in `ride.gd`). Every other mode, and `test_runs.gd`'s rides, which ride the
rider alone, have none (`INF`, the rider's default), so nothing a gate ride does moves: `tools/ride_trace.sh diff` showed
all 822 runs on the three planks the same byte for byte.

**The time lapse.** Walking straight on skins with W held in a free-ride, time runs faster: twice as fast after a
quarter of a real second, and doubling every quarter after that up to 16 times (`LAPSE_MAX`), and the HUD shows it
("On skins   314 m/h up   x16"). The physics doesn't change. In Godot 4.7, `Engine.time_scale` alone lengthens each
physics step (at 8 it made each tick 0.1333 s, measured headless), which would walk the plank 0.07 m a frame across a
safe margin of 0.002 m. So the lapse raises `physics_ticks_per_second` by the same power of two, which keeps each step
1/60 s bit for bit, and only runs more of them in a real second (and lets up to twice as many run in a frame,
`max_physics_steps_per_frame`). The pace stays Munter's in simulated time, and the free-ride's clock counts simulated
time: 100 m of height up a 20° plane reads 19:06.0 on the clock and takes 72.2 s of real time, at 314 m/h. Steering,
S, letting go of W, leaving the snow, a change-over, the pause, a put-back, the heli, the bus and anything off skins come
back to real time at once, so a kick turn turns at the speed it is steered and a walk off a ledge falls at its own. The cost, headless on the shared machine: 0.375 ms of physics a tick in the lapse at a load of
12 and 0.722 at 26, so 6.0 to 11.5 ms of a 16.7 ms frame at 16 times, where stepping up at real time took 0.338 and
0.449 ms a tick.

Known limits:

- **The lapse runs everything at its pace.** The heart and whatever else is timed in simulated seconds runs up to 16
  times as fast in real time. A HUD line is timed in physics frames at the rate it was shown at. A put-back drops the
  lapse first, so its line has its 2.5 s, but with W still held as the walk goes on the lapse comes back up under it,
  and the line goes in about a second.
- **A slow machine lapses less.** Past twice the ticks a frame needs at 60 frames a second, Godot stops catching up and
  the simulated time slows; nobody has measured the cost on a display, where drawing the frame comes on top.
- **The budget is the legs alone.** Nothing else tires, and resting on the spot doesn't bring it back.
- **The walker isn't budgeted, and climbs faster than skins in simulated time.** Out of the bindings (F) the walker goes
  at Tobler's pace for the true grade (Off the skis, below), and skins at Munter's for the engine's, so on Seattle's 3×
  relief a 20° slope is walked at 900 m/h up (the ride review's ride) and at a ski area it would be 383 m/h, against
  skins' 314. In real time skins are the quicker, in the lapse: 100 m in 72 s, against the walker's 6.7 minutes in
  Seattle. On the solid board the walker is the only way up, which is why the HUD offers F there. Whether the walker
  should spend the budget, or skins go by the true grade, is the owner's call.
- **The push isn't budgeted either.** Up to 9.8° the free-ride's push of 2 m/s² outruns gravity and gliding friction
  (g (sin θ + 0.035 cos θ) = 2 m/s² there), so W skates up faster than `WALK_V` and spends nothing. By those numbers an
  8° climb is skated at the free-ride's 6.8 m/s, 3,400 m/h up, against skins' 234 (worked, not ridden). It is R2's
  skating, as it was, and whether skating up a climb should tire is a question of its own.
- **Snow doesn't change the pace.** Breaking trail, ice and a skin that has lost its glue all walk at the same speed,
  and nothing tires: B1's heart rate doesn't rise on skins.
- **The autopilot doesn't walk.** P does nothing on skins, and T does nothing under the autopilot.
- **Nobody has looked at the skins H2 added** at a real display. #72's frames (`capture_ride.gd`'s `ride_skins_*`) showed
  nothing of the skins from the chase camera, since the plush is under the base; H2 put the tip loop and the tail clip on
  the top of the ski (The rider's figure, below), checked by `test_rider_figure.gd` and `tools/figure_preview.py`'s
  CPU drawings.

Sources: Carpenter, S. (15 March 2022), How to Calculate Your Backcountry Touring Time Based on Distance and Elevation
Gain, Backcountry Access, https://backcountryaccess.com/de-at/blog/p/how-to-calculate-backcountry-touring-time-based-distance-elevation-gain.
Roth, D. (20 October 2014), Mountain Skills: Get the Most Out of the Uphill, Backcountry Magazine,
https://backcountrymagazine.com/stories/skills-get-uphill/. Grant, C. L. (8 October 2015), The Complete Guide to Improving
Your Splitboard Transitions, Teton Gravity Research,
https://www.tetongravity.com/complete-guide-to-improving-your-splitboard-transitions/.

### Web slinging

Hold C, or press the right stick, and the rider shoots a web at a built thing in a cone 30° wide: the highest place within 8 m
of the nearest, since the nearest alone is low on its wall and the arc runs into that wall under the anchor. The
cone is centred 30° over the skis' heading, so it covers 15–45° up, reaching 130 m and only to places at least 10 m
over the soles. Its 160 rays run against layer 1 and stick only to a `StaticBody3D`, so they go through the terrain
and the streamed trunks. A miss changes nothing, and with the key still down the shot is tried again every 0.1 s.
A yellow dot marks where a shot would stick, a white line shows the web, and the HUD gives its length. The cone's
width and the 10 m are the task's game values, the 130 m and the 8 m are game values the owner chose on 2026-11-03, not measurements of anything (130 m so that a shot from the ground reaches T-Mobile Park's and Husky Stadium's roofs at the cone's steepest), and the aim, the 0.1 s and the dot are choices. Spider-Man 2 (2004) is
credited with this: in its console versions he could "shoot webbing at an actual building, unlike previous games where
he shot webbing up into the sky", with ray casting finding the places (Wikipedia, below). That is why a web here needs a building.

Where a shot sticks depends on the height around it. From every 25 m of the hand-picked runs, looking along the run:

| Run | Places | A shot sticks | Median rope (m) |
|---|---|---|---|
| First Hill to Smith Tower | 51 | 71 % | 52 |
| Pike Street to the piers | 85 | 61 % | 53 |
| Queen Anne to the Needle | 67 | 37 % | 57 |
| Beacon Hill to the stadiums | 108 | 69 % | 47 |
| Phinney Ridge to Gas Works | 135 | 19 % | 39 |
| Red Square to Husky Stadium | 54 | 24 % | 63 |
| Volunteer Park to Lake Union | 108 | 2 % | 38 |
| Admiral to Alki Beach | 83 | 7 % | 93 |
| Kinnear Park to Elliott Avenue | 66 | 21 % | 61 |
| High Point to the Fauntleroy ferry | 196 | 7 % | 27 |
| Discovery Park to Lawtonwood | 65 | 0 % | - |
| Interlaken ravine | 26 | 12 % | 59 |

The aim came from the same count at the first 60 m of reach: 25°, 30°, 35° and 40° stuck at 53, 51, 45 and 43 % of First Hill and 59, 54, 49 and 44 %
of Beacon Hill. 30° is the highest of them within a few points of the best, since a lower aim takes
lower anchors further off, which lift the rider less. A shot costs 0.3 ms on average, and at worst under 5 ms at a load of 4–8 on 12 cores, and the dot spreads its rays
over 8 frames.

**The swing.** The rope takes the speed along itself and nothing else, so it is at right angles to the motion and does no
work (OpenStax, below, Example 8.7, for the string of a pendulum). What is left is ½v² + gh, falling only by the rider's own air
drag, ½ρ CdA v³/m a second: 0.5 m² standing, and tucked 0.22 m² on skis and 0.35 m² on the board and the deck (Rider
profiles, above). So a tuck on the rope carries further. On a 20 m rope from level, with no drag, the speed at the bottom is
19.81 m/s, the drop's to 0.01 %, and the far side comes back to the height it fell from. With the drag it is 18.32 m/s (18.34
integrated by the test), so one swing costs about 14.5 % of its energy. Each frame the velocity is
turned with the rope rather than cut back to it, which keeps the speed exact. The skis take no steering on the rope and go
the way it travels, at 4 rad/s, unless the rider is spinning them; flips, spins and grabs work as in any air.

The rope only ever shortens: flying towards the anchor it takes up its own slack at no cost, and comes taut at the closest
approach, where the speed along it is nought and nothing is lost. A web shot ahead costs no speed. That is a choice, as a real slack
rope would come taut further on with a jerk. The one jerk left is a shot already moving away from the anchor, when the rope
takes that speed in a frame.

**On the snow** the web only pulls, at 6 m/s² along itself until the speed along the snow towards the anchor is 7 m/s. Only cos(the rope's angle to
the snow) of that moves the rider, and a pull across the skis meets their edges as any sideways speed does, though a rider
slower than its push has its skis brought round to the rope at 2 rad/s. 6 m/s² climbs up to 36° and can't lift a body; 7 m/s
is under the 7.67 m/s of a wall crash, so a tow can't crash the rider into its own wall: towed across the flat it meets the wall at 7.09 m/s. All three are choices. From a stop on
a 20° slope, at a wall 40 m out and 20 m up, it is 2.53 m up and going 5.76 m/s after 2.5 s (2.47 and 5.67 integrated
by the test). Past the anchor the rope comes taut and lifts the rider off the snow into the swing: riding at it from 60 m away at 20 m/s,
it comes off the snow under the anchor at 14.7 m/s and rises 10.0 m of the 11.0 m that speed is worth, with no energy gained in the air.

**The release.** Let go and the rider flies with its velocity, and the landing is measured like any other (Tricks, landings and
crashes). On a 20 m rope from 60°, let go at the bottom 1 m over the snow at 13.3 m/s, it lands clean at EFH 1.00 m and rides on at 12.8 m/s;
let go high on the far side, it falls to an EFH of 8.75 m and crashes. A wall met on the rope is met like any wall, so over
7.67 m/s into it the rider crashes, and a wall ride or a grind takes over from the web. `rider.swings` and the `swung` signal
report each one. The autopilot never shoots, and a ride that never presses the key runs none of this.

A rope that lets go by itself with the key still down, standing higher than its anchor, within 2 m of it, at a wall ride's or
a grind's start, or in a crash, leaves the key dead until it is let go: a player presses again, as for a trick key held
across a start (the owner's call on 2026-11-06, task I4). Before, a key held there shot again in the same tick, or, off a
wall or after getting up, as soon as it could. Letting go of the key also clears a miss's 0.1 s wait, which used to carry
into the next press, so that press shoots on its first frame. `test_rider_physics.gd` holds the key through each release
with a wall in the cone, and on `main` before I4 each one shot again.

Downtown, `test_web.gd` starts a rider at 24 m/s on First Hill with the key held, and lets go as a player would judge it: on
the first frame whose flight comes down clean on a building's roof with a metre of it all round. On skis it lets go after 3.03 s on a 32 m rope
at 15.2 m/s, lands clean (EFH 0.14 m) on a roof 13.5 m over the ground at 11.9 m/s, rides 81 m and goes off the far edge at 7.1 m/s. The board and the
deck do the same within 4 m of that ride. The fall off the edge is a crash, an EFH of 29.5 m, as any fall from that height is, and another web would catch it.

The landmarks a player will try first are all in reach, some from few places. From the ground, on a 20 m grid round each and looking four ways:

| Landmark | Shots that stick to it |
|---|---|
| Space Needle | 27 of 196 |
| Great Wheel | 23 of 168 |
| Lumen Field's roof | 10 of 1,088 |
| T-Mobile Park's roof | 63 of 600 |
| Husky Stadium's roof | 8 of 1,020 |

Those last two roofs start 72 m and 90 m over the ground, stretched as towers are. At the cone's steepest 45°, 130 m reaches 92 m up from flat ground, where 95 m reached 68 m and neither stuck from the ground (0 of 600 and 0 of 1,020), and `test_web.gd` fails if a shot from the ground sticks to neither. T-Mobile Park's ropes run from 102 m to the full 130 m. Husky Stadium's is the tight one: its grid's ground runs from 14 m to 43 m, its roof starts at 104.6 m, and all 8 shots start on the high side, on ground 36–43 m up to the stadium's west, on ropes of 109–129 m, 4 of the 8 under open sky. From its lowest ground the roof is the 90 m, and 130 m at 45° clears that by about 2 m, so no shot on this grid sticks from under 36 m.

A roof is a hard target from the street. Holding a web used to end against a wall by default, 116 of 168 at 18 m/s and 156 of 168 at 24 m/s, so the owner asked for two rules on 2026-11-03: the higher anchor above, and a web asks for no key to ride a wall it meets under the 7.67 m/s of a crash. From every 10 m of First Hill and Pike Street, heading along the run,
not steering, and holding on for up to 7 s unless a flight to a roof turns up:

| Speed | Places | A web sticks | Crashed into a wall on the web | The same starts with no web: crashed |
|---|---|---|---|---|
| 18 m/s | 341 | 220 | 46 | 20 |
| 24 m/s | 341 | 220 | 95 | 30 |

The anchor is on a wall, so the arc can still reach that wall about a quarter of a swing after the closest approach, and faster than the crash. The rest mostly end riding the wall, or hang on with nothing in reach. Turned toward the buildings it stays a wall: at 30° off the line 241 of 276 at 18 m/s and 253 of 276 at 24 m/s crash. Let go before then and the rider flies on. Over five headings (the line, and 15° and 30° to each side), 3 of 1,216 swings at 18 m/s and 14 of 1,216 at
24 m/s reached a roof and rode off it; those are the test's sites. These count a rider that never lets go early, so they say nothing of how often a person would crash. The longer reach hardly moved them: at 95 m the table's rows were 47 of 210 and 93 of 210, and the 30° figures were the same.

**The views of a swing.** The first renders of webs at 1920 × 1080 (W1, #72, on Windows) showed two views that missed the
swing: a trunk filling the view from beside at 1.2 s of the first site's swing, and the chase camera against a wall after the
second's. The first is `capture_ride.gd`'s own camera, 9 m to the rider's left and 1 m up, which a player never sees. The
second is the game's chase camera. Held for 4.5 s as the capture holds it, the second site's swing
crashes into the west wall of a downtown tower (`tall_5_6`) on the rope, falls 20 m down it and stops at its foot. Under
4 m/s the camera turns to the rider's heading, and its one ray met that wall 2.35 m behind the head, which left the camera
0.4 m from the wall and 1.96 m from the head when the frame was taken (1.81 m at the closest). Now it stands there 6.08 m
from the head, 45° round from behind, with the head and the feet in view.

`test_web.gd` follows each of its six sites' swings on skis with the chase camera, let go both as its roof swing judges it
and after the capture's 4.5 s. For 3 s after letting go, every physics frame must have the head in view on a 16:9 display
along a clear ray, from 3 m or more, with nothing as near the eye as the near plane's corners (0.087–0.105 m as the view
widens). On `main` before W2, 7 of the 12 swings failed. The held second site failed in 138 of its 180 frames, coming
within 0.09 m of the head, and its ray straight back met that wall 0.39 m out. Most of the rest failed where the camera's easing,
up to 2.9 m behind its spot at 24 m/s (its 0.12 s lag), cut behind a building its ray never reached. Now all 12 pass,
with the nearest frame 3.53 m from the head.

The view from beside took two passes. The first (2026-12-03) moved the eye until one ray to the chest was clear, and on a
display (2026-12-06) a trunk still filled the middle of a frame with the rider at its left edge, and another frame showed the
rider in the wall with no web. The eye was chosen for one tick, and the picture was drawn at least three frames later. Run at
12 frames a second, the rider was 4.07 m past the point the camera looked at by then (1.11 m at 60), in a frame that reaches
5.2 m to each side, and the second site's web had let go. Now the game stops from the choice of the eye to the picture, so
the frame checked is the frame saved, and `capture_ride.gd` picks the same eyes at 12 and at 60 frames a second.

The whole frame is checked too, by the secret buildings' test (`_framed()`; see "Windows"). The figure's head, chest and
shins and the first 2 m of its web from the hand must be in the frame, each on a clear ray both ways: walls have one side, so
a ray out of a building meets nothing. Whatever stands nearer than the figure, other than the ground, may fill 10 % of the
frame and 10 % of its middle half. A view tries up to 40 eyes: both sides, each swung round 20° and 40°, then all of them
1.5, 3 and 6 m higher. With none clear it isn't saved, and with no web holding the rider it is skipped; the run says which.
Headless, all 16 views from beside in the ghost, web, skins and walk sections are clear, 14 at the first eye. The web's at
1.2 s of the first swing moves 20° round from a trunk, and the Blaine Street Stairs' takes the other side of a tree. Looked
at every 0.1 s while a web held, the two swings had 8 or more clear eyes of the 40 until 2.8 s of the second. At 3.1 s, with
its rider against the wall, it had none, so that swing is now seen at 1.2 and 1.6 s instead of 1.2 and 3.0 s.

Known limits: the web passes through whatever comes between the hand and the anchor, and doesn't wrap a corner. It takes
the highest of what is near in the cone, not the best for a swing. The 160 rays stand 2.2 m apart at 60 m and 4.8 m at 130 m, so a thin tower far off can fall between them. A rope can't add energy, so there
is no pumping, and a chain of swings only lasts while the rider has height or speed to spend. The tow's lift doesn't unload the
snow's friction, which is under 0.2 m/s² at the most. The physics swings from a point 1 m over the soles; only the figure tilts, about that point, and its hand is about
1 m higher. On a timed run, more than 60 m off the line still resets the rider, so a long swing can be cut short. Webs work in events too. Standing higher than its anchor, as on a roof it swung onto,
the rider's web lets go. A key let go on the tick a rope lets go by itself, and pressed again on the next, reads as still
held and needs another press. A person should try: whether a rope of over 100 m to a stadium roof is fun to swing on, the key and the stick's press, whether the dot shows on screen at 15–45° up, the tow's pull, whether a held web ending in a wall
is now fair, and whether the last two limits need a rule.

Sources: OpenStax, *University Physics Volume 1*, section 8.3, Example 8.7,
https://openstax.org/books/university-physics-volume-1/pages/8-3-conservation-of-energy. *Spider-Man 2 (2004 video
game)*, Wikipedia, https://en.wikipedia.org/wiki/Spider-Man_2_(2004_video_game), which credits the swinging to Jamie Fristrom and the ray casting to him and
Andrei Pokrovsky, and notes that the Windows version attaches to glowing orbs instead.

### The rider's figure

What the player sees of a rider is `scripts/rider_figure.gd`, a jointed body built from primitives, on skis with
poles, a board or a deck. `rider.gd` keeps the capsule and the physics, and each physics frame hands the figure a
`Pose`, a plain copy of the state it needs. The figure holds no reference to the rider, has no collision, and casts
shadows; the chase camera's ray and every contact stay on the capsule. Work on the figure stays off the physics, so it
needs no ride review.

The body is 1.75 m, with its segments from Drillis and Contini's fractions of stature, as Winter prints them:

| Segment | Fraction of H | m |
|---|---|---|
| Head, chin to crown | 0.130 | 0.228 |
| Shoulder line to chin | 0.870 − 0.818 | 0.091 |
| Hip to shoulder line | 0.818 − 0.530 | 0.504 |
| Shoulder width | 0.259 | 0.453 |
| Chest width | 0.174 | 0.305 |
| Hip width | 0.191 | 0.334 |
| Upper arm | 0.186 | 0.326 |
| Forearm | 0.146 | 0.256 |
| Hand | 0.108 | 0.189 |
| Thigh | 0.530 − 0.285 | 0.429 |
| Shin | 0.285 − 0.039 | 0.431 |
| Ankle height | 0.039 | 0.068 |
| Foot length, breadth | 0.152, 0.055 | 0.266, 0.096 |

Standing, the knees bent and the back over, the middle of the head is 1.575 m over the soles on skis and
1.534 m on the board and the deck, within 0.1 m of the 1.6 m the chase camera works from.

Each pose is a row of numbers: where the pelvis is and how the spine bends, where the plank is, and where the hands go.
A frame picks the row its state wants and blends towards it, 95 % of the way in 0.15 s (a rate of 20/s), then solves the
legs and arms by two-bone IK, so the feet stay on the plank and a hand on what it holds.

| Pose | What moves | Set by |
|---|---|---|
| Standing | Knees bent 42° on skis, the skis 35 cm apart, centre to centre, poles trailing | `on_snow` |
| Tuck | Knees 105°, the back 74° over and the hands ahead of the chin, the poles under the arms; on a board and a deck 52° over | `tuck` above the push's top speed, as for the drag area |
| Carve | Over by the angle whose tangent is the turn's sideways acceleration over gravity, v·ω/g, up to the 50° cap and to what the edges hold (19° on a deck); fading out below 12 m/s. The upper body stands back up by 35 % of the lean. On skis both stay flat on the snow, 17.5 cm each side of the rider's line: the outside leg keeps about its standing bend (42°), the inside leg folds (99° of knee at the cap) and the inside ski runs up to 14 cm ahead. On a board and a deck the hips give | `steer` and the profile's turn rates |
| Skid | Weight back, knees deep, the shoulders towards the slide, up on the edge that holds it; skis braking with no slide in a wedge | `brake`, or a slide past 25–70 % of the speed |
| Jump | A crouch with the charge, the legs long and the arms up for 0.2 s after the pop, knees up in the air; the skis open to 40 cm apart in the air and on a landing | `charge`, `popped`, `air_s` |
| Grab | The plank tipped and the knees up until the hand is on the part the grab names: tip or nose, leading hand; tail, trailing hand; a safety outside the ski; an indy on the toe edge between the bindings. On skis it is the right hand. Held, it is tweaked further over 1.2 s: the knees fold more and the free arm is thrown wide; the skis cross on a tip grab; on the other grabs, and on a board's, the plank swings sideways, rolled too on a safety or an indy. The figure times the grab itself, so scoring is unchanged. The snowskate's grabs stay as they were | `grab` with `tuck` or `brake`, as `rider.gd` names them |
| Flip, spin | Tucked up in a flip; the shoulders lead a spin. With a spin key held while a jump charges, the shoulders and arms wind up against it, 0.45 rad to 0.9 rad with the charge, and off the lip they whip 0.6 rad past the lead, gone by 0.35 s (not on the snowskate) | `flip`, `spin`, `charge`, `popped`, `air_s` |
| Switch | The board and body stay where they were and the heading turns round them; the shoulders open towards the tail and the head looks over the other shoulder | `riding_switch` |
| Manual | The deck's end up 12°, the other on the snow, the weight over it | `manual` |
| Flick | The deck up 0.25 m and the feet 0.14 m above it while it turns | `deck_turning` |
| Crash | On skis on its side, 80° over, drawn in so the body lies over the capsule, curled with the arms out. On a board or a deck the same 80° over the heading, which across the plank is onto the back, and always to the heel side: sat back onto a rounded back, chin in, the trunk about 30° up off the snow, the knees up and the arms out on the snow, the plank turned back flat on the snow at the feet, 0.30 m to the toe side of the capsule, the pelvis 0.25 m to the heel side. A deck has no bindings: it leaves the feet on the snow and is 1.1 m on along the slide | `fallen` |
| Getting up | 0.5 s rolling back up off the snow, knees deep, a hand on the snow. On a board or a deck the plank stays flat while the body comes up onto it, and the deck comes back under the feet | `fallen` ending |
| Grind | Over by the lean, crouched, arms out, the upper body against the lean | `grinding`, `grind_lean` |
| Wall ride | The soles on the wall, one hand reaching in towards it | `wall_riding` |
| Skinning | Upright, one ski slid ahead of the other by up to 0.22 m with the distance walked, a stride of 0.88 m, and the hands swinging against the feet. No pose of its own for a kick turn. A choice, from no measurement. Each skin shows over its ski as its tip loop across the upturned tip and its tail clip, a 16 cm strap along the top of the tail and a hook over the end, in a blue (0.10, 0.36, 0.85) that stands apart from the yellow skis, the orange splitboard and the snow | on skins, `tuck` |
| Changing over | Bent to the plank, the hands down at it. When the profile changes the new figure goes on from this one's numbers, so nothing jumps | `changing` |
| Prone | Flat on the mat, square to the lane, up on the elbows with the head at the sights' 0.35 m (`biathlon.gd`). The body lies behind the rider's spot, so a board and a deck lie across behind the feet. Poles left aside | `biathlon_ride.gd`'s `_lie_down()` asks the figure |
| Web | Hanging along the web from a hand straight up it, the legs long and the feet swinging out under the hand, drawn in on a tuck; on the snow and in a trick only that arm changes, and it is the free one in a grab | `rope_up` |
| On foot | Square to the way it walks on every profile, a board's stance included, the ankles 0.12 m out under the hips; a foot swings ahead as the other goes back and the arms against them. On a wall a hand on each of the two holds; off the floor the legs a little bent and the arms out. A walker that falls goes down as a skier does | `on_foot`, from `walker.gd` |
| Carried | Skis and their poles, or a splitboard's two halves, in an A-frame on the back: a tail 0.40 m out by each hip and the tips crossed 2.26 m over the soles, leaning back 7°. A board or a deck across the small of the back, its middle 1.0 m over the soles | `walker.gd`'s `carry_plank()` |

A heading that jumps in one frame (a backwards landing, a crash turning down its slide) is eased out over the same 0.15 s,
as a grind's lock already was. The rifle hangs on the figure's spine, so it stays on the back in a tuck and on a boarder.

#72's renders at 1920 × 1080 found three places the figure hid itself (task H2). Down on a board, the old crash leaned the
body over the heading as on skis, which across a plank pitches it onto its face: in `test_rider_figure.gd`'s crash the
head was 0.12 m under the snow and a shoulder 0.11 m, and from `capture.gd`'s side view (3.6 m off) the board, up on its
edge, covered 44 % of the rect round the pelvis, the trunk and the head. Now the head is 0.54 m over the snow and the
shoulders 0.30 and 0.48 m, and the board covers 10 % from one side and 8 % from the other, the deck none; the test allows
25 %. The pose follows the controlled backward roll Burton has riders practise for a fall: sit back, tailbone down, then
over onto a curved back with the chin tucked. On foot the plank stood up behind the head, on the line from the chase
camera, which sits straight behind the back. From 6 m back at 1.6 m (the head's height) and at the camera's 2.3 m, the
test draws lines to the head joint and the chest and halfway out to each one's sides, through a whole stride and on a
wall: on `main` the skis stood in 136 of the skier's 204, and now none of them on any profile. The A-frame is a pack's
ski carry, a ski strapped down each side and the tips joined (Mountain Journey). The board's horizontal carry is a
choice, made to keep under the chest. On skins, only the plush under the base was drawn; now each skin's tail clip shows
over its ski from the camera, as tip loops and tail clips hold a skin on (TetonAT, EarnYourTurns).

The walker's figure also had the board's stance on foot, its hips 80° and its chest 65° off the way it walked, with the
feet 0.53 m apart at the bindings; for 0.1 s off a kerb it took the riding stance; and after a step-out it eased in from
where the last walk ended, since `place()` posed it while it was hidden. Now it faces the way it walks, has a pose of its
own off the floor, and a place() made while hidden takes all of it at the first pose shown.

Seen along its heading (`tools/figure_preview.py`), the skier's silhouette is 0.61 m² standing and 0.38 m² tucked, without
the poles, which with the drag areas of 0.5 and 0.22 m² makes a drag coefficient of 0.82 and 0.58. That is a comparison and
not a check: nothing in the physics reads the figure. On the board the figure is side on to the wind, 0.45 m² standing and
0.42 m² tucked: it folds less, and the board's 0.35 m² tucked says so too (Rider profiles).

A pose took 26 to 110 µs in a loop. A whole frame with one rider on a made slope, the old figure and this one riding side by
side at a load average of about 25, took a median of 604 and 713 µs, so the figure adds about 18 % to a ride's frames and to
the gate's rides; those numbers are noisy at that load. One of a heat's others out of sight isn't posed.

`capture.gd -- --riders` renders the views with the rider in them for the owner: eight poses on each profile, from ahead
and from the side. Headless it checks that each view holds the figure, and `tools/figure_preview.py` draws the poses from
`test_rider_figure.gd -- --dump` on the CPU, flat shaded, which shows their shape and nothing of the game's light: from
the right, from ahead and to the right, and from behind and above as the chase camera sees them. The dump has the
walker's figure standing, walking and climbing as well as the rider's poses.

Known limits:

- The body is primitives, and the poses are choices, checked by those CPU drawings and #72's renders at a display; H2's
  crash, carry and skins haven't been seen at a display yet. The carve's 50° cap and everything in the pose table but the
  lean's formula and the blend are looks.
- The figure rolls about the soles, so in a hard carve the head is well inside the capsule's line while the physics, the
  camera and the shadow's contact with the snow stay on the capsule.
- It stands square to the snow under it, as the old figure did, where a skier on a steep slope stays nearer upright.
- Pushing, stepping up a rise and a slow turn have no pose of their own: the rider stands through them.
- In a standing bout the hands stay at the sides with the rifle shouldered in front; only prone puts them on it.
- The ground under a crash is taken as level across the figure, so on a side slope part of the body can lie in the snow.
- A board or a deck always goes down on the heel side. A toeside fall goes to the knees and forearms (Burton has the
  forearms and elbows take a forward fall), and the figure has no pose for it: a toeside lean swings over to the heel
  side, within about 0.1 s at the lean's rate of 12/s.
- The deck that left the feet is only the figure's. It isn't a body: it stops 1.1 m on, whatever the slide, and comes
  back under the feet over the 0.5 s of getting up.
- The A-frame's tails stand 0.40 m out, wider than a pack holds them, so that the head's sides show from behind. From
  behind, each elbow is drawn in front of a ski. A walker that falls lies on its side with the plank on its back.
- A walker in the water doesn't splash: `walker.gd` doesn't hand the figure `sunk`.
- Only a player's own figure winds up or tweaks a grab. The autopilot gives no trick input, and a ghost or a rider over
  the net carries neither the spin input nor the grab's name.
- The stance widths, the inside ski's lead, the wind-up and the tweaks are looks. A carve moves the figure, not the
  capsule: the skis stay on the snow where the figure drew them, each 17.5 cm from the rider's line.

Sources: Drillis, R. and Contini, R. (1966), *Body segment parameters*, New York University report 1166-03, as printed in
Winter, D. A., *Biomechanics and Motor Control of Human Movement*, Figure 4.1 (the course copy at
https://courses.grainger.illinois.edu/me481/sp2021/Anthro-Winter.pdf); the grabs from https://en.wikipedia.org/wiki/Indy_grab
and Snowboard Addiction's guide, https://snowboardaddiction.com/blogs/tramp-board-training/112716804-the-complicated-world-of-snowboard-grabs.
The crash on a board: Burton Snowboards, Injury Prevention: 6 Movements to Protect Yourself from Snowboard Falls,
https://www.burton.com/fr-ca/blogs/the-burton-blog/get-fit-snowboard-injury-prevention (its controlled backward roll).
The A-frame: Mountain Journey (21 May 2016), How To Carry Skis On A Backpack, https://mountainjourney.com/?p=9904. The
skins' parts: randosteve (17 August 2009), Installing New Black Diamond Adjustable Skin-Tip Loops, TetonAT,
https://www.tetonat.com/2009/08/17/installing-new-black-diamond-adjustable-skin-tip-loops; Dostie (4 April 2011), Tips 'n'
Tails for Climbing Skins, EarnYourTurns, https://earnyourturns.com/2185/climbing-skin-tips-n-tails/.

### Events, heats and medals

An event is a course on the map plus a format (`docs/GAME_LOOP.md`). The picker lists this map's over
the runs (`game/events.json`, `scripts/events.gd`), its races in one fold, **Races**, by their `format`, so a race
added later joins them. Each other map's events are in a fold of their own under its bus, greyed "by bus" until you
take it, each with its length from `events.json` (the races' are their runs' lengths on Seattle, within a metre, added
in L4: from a ski area they read 0.00 km before). A ski area has one bus, back to Seattle, so behind it are every
other map's events, each under its venue's name, and Seattle's races in their own fold again. A fold starts closed on
each map and stays as you leave it through a rider pick or a ride; closed, it gives how many it holds and the medals
you hold in them (`Races: 10   Gold 1`), the better of each event's clean and assisted ones. With no Maps autoload, as
in some tests, the other maps' events stay over the runs. On Seattle that leaves 5 events over the first run where there
were 22, and 10 races and 7 events by bus folded (task L4). Headless, a fresh career on Seattle shows run 1's row
368–407 px down the 640 px scroll, unscrolled, under those 5 events, the Races fold and three headings (The picker's
rows, below). Known limits: nobody has looked at the folds on a display yet, so whether ▸ and ▾ render and read as a
fold is unchecked. The city's three ride J1's event courses (Built features): the
stretches `pipeline/game_loop_courses.py` measured, with their kickers, berms, rollers and jumps. Every
run below them, those three courses included, is still a timed run, as before.

**The picker's rows** (task U2). The picker is a 760 px panel whose scroll goes up and down only. Every row in the scroll
wraps its text at the scroll's width (Godot's `Button.autowrap_mode`, smart word wrap), so no name, bus route or result
runs past the panel, as they did in #72's renders at 1920 × 1080: the first run's button read "clean best 1:30.85 as…"
at the panel's edge with every Trick button off it, and the events read "prone and standin" and "clean best 3rd
Bronz". A row's results go on lines of their own under its first line, one for each category it holds, clean then
assisted, so the first line stays the run or the event. A run's line holds its best; an event's holds its bests and its
medal (`      clean best 3rd   Bronze clean`). A Trick button doesn't wrap: its lines are short ("Trick", then a best on
each), so it keeps the width of the longest, and the run's button beside it wraps in the rest.
`game/tools/picker_layout.gd` checks this headless, on Seattle in `test_events.gd` and on Crystal in
`test_resort_events.gd`. It gives the career a clean and an assisted best with every assist (boost and web) on the
longest-named run and on its Trick, and a best and a medal of each category on every event, then opens every fold. At
1920 × 1080 and at 1280 × 720 every button and heading must then lie inside the scroll's 752 px (760 less its scroll
bar), and every button's text must fit inside it, wrapped lines included. The project stretches its canvas from
1920 × 1080 (`project.godot`, `canvas_items`, aspect `expand`), so 1280 × 720 lays out on the same canvas; the check runs
both sizes to keep it that way. Before this, on `main`, the same check found every row on both maps running out to x
1,973 to 2,023, against the scroll's right edge at 792: Seattle's 21 run rows, their Tricks and 22 event rows, Crystal's
139 runs, and on a fresh career Seattle's bus to Crystal alone was 1,469 px wide. Now the longest-named run's row, with
everything held, is 4 lines: its title wraps once in a 419 px button, beside a 329 px Trick of 3 lines.

Where run 1's row starts, down the 640 px scroll, with the folds closed:

| Career on Seattle | On `main` | Now |
|---|---|---|
| Fresh | 340 px | 368 px (the biathlon's line wraps) |
| A clean best and medal on every event | 340 px | 508 px |
| A clean and an assisted best and medal on every event, every assist | 340 px | 648 px, under the first screen |

Known limits: at 760 px a fresh career wraps the first line of 4 of Seattle's 47 rows with every fold open (the biathlon,
runs 9 and 0, and the banked slalom reached by bus), leaving a word or two on the second line, and 1 or 2 rows on each
ski area. An 805 px scroll would keep Seattle's rows on one line, and the biathlon reached by bus needs 875. A career
holding both categories on every Seattle event puts run 1 just under the first screen. Headless Godot shapes text as a
display does but draws nothing, so the widths are measured and the look is not. `capture_ride.gd`'s `race` view renders
the picker with both bests and its last rows (`ride_picker_buses.png`, in place of the scrolled-right frame), for a
person to look at.

| Event | Venue | Course | Format |
|---|---|---|---|
| Admiral Way cross | Seattle | J1's Admiral Way cross: the start of Admiral to Alki Beach, 1,296 m along its line and 203.9 m down, over four berms, rollers and two jumps | Cross: one timed qualification run seeds 16 riders into heats of 4, the first 2 of each go through, and it ends in a big and a small final (FIS ICR 5501.1.1, 5502.1, 5702.1). Medals go by place in the big final |
| Kinnear Park slopestyle | Seattle | J1's Kinnear Park slopestyle: the start of Kinnear Park to Elliott Avenue, 696 m and 151.3 m down, over three kickers and a jib | Judged: the better of 2 runs counts (ICR 3502.1) |
| Lumen Field big air | Seattle | J1's Lumen Field big air, 130.4 m from the in-run's top to the finish and 39.0 m down; a jump is one run of it | Judged: the best 2 of 3 jumps count, and the two must be different tricks (ICR 3502.3.1) |
| Cowboy Cliffs freeride | Stevens Pass | From a start gate at the top of the run's line, on the ridge, to a finish arch near the face's foot: 808 m along it and 280 m lower | One run with no line to follow: no poles, no checkpoints, and no reset for straying from the line |
| Brennan's Trail cross | Stevens Pass | The whole run, 1,183 m and 224.8 m down, on its own snow (Events at Stevens and Crystal, below) | Cross |
| Queens cross | Crystal Mountain | Its first 1,296 m of 1,851 m, 227.7 m down, on its own snow | Cross |
| The Exterminator | Crystal Mountain | The whole run, 1,093 m and 552.1 m down | Timed: one run against the clock, poles and checkpoints as any run, with medals by time, 1:39, 1:47 and 2:00 |
| Bear Pits freeride | Crystal Mountain | From a start gate at the top of the run's line to a finish arch at its lowest point, the face's foot: 480 m along it and 312 m lower | As Cowboy Cliffs |
| Legendary Banked Slalom | Mt. Baker | Its own line down the Natural Halfpipe from the top of Chair 5, 616 m and 153.7 m down, through 23 gates and banks that stand only for the race (The Legendary Banked Slalom, below) | Two timed runs and the faster counts; a missed gate disqualifies the run. On the snowboard by default, or on skis, each with its own best |
| Hiawatha Playfield biathlon | Seattle | Its own loop and penalty line (`events.json`) by the West Seattle fall line | Biathlon: 3 loops, prone and standing, a penalty lap per target left standing (Biathlon, below) |
| Ten races, one per hand-picked run | Seattle | The whole run | Race: you and three rivals, to a finish order; medals by place (Ghosts and rivals, below) |
| West Seattle zombie survival | Seattle | A gate on Hiawatha Playfield, then no line to keep to: every course on the map stays live | Survival: until the zombies win, with medals by time survived, 6:00, 10:00 and 12:00 (Zombie survival, below) |

**The cross.** The other 15 riders are rivals (Ghosts and rivals, below), in heats of 4 (FIS ICR 5102.1.2.1). FIS
rides the qualification one at a time, so the rider rides it alone; all 15 ride it unseen alongside, in 109.3–113.7 s
on the cross course, and their own times seed the field. A draw splits a tie. The first round spreads the seeds as a
knockout draw does: of four heats, heat k holds seeds k, 9 − k, 8 + k and 17 − k, so the two fastest meet only in the
big final. In a heat the rider starts beside three of them, 2.5 m apart in lanes by seed, and the HUD lists the
heat's places, with each rider's time once they are in. A heat ends when everyone is in; another rider
standing still for 10 s (`test_runs.gd`'s limit) is out of it, and if all three finish first the rider
is fourth. A rival that is in or out leaves the course, since the courses end in front of buildings. A heat the rider
isn't in goes by qualification time and each rider's form on the day, a normal spread of 1 s (a game value, against a
field 4.4 s apart), and once the rider is out the rest of the bracket is decided that way. Riders out in the
quarterfinals are placed 9–16 by their place in their heat, then by seed.

Terrain3D builds its collision only within 64 m of the camera, and the others get further off than that:
at L1's slowest cap, 12 m/s, a rider finished 21 s after the uncapped autopilot, some 200 m back. So a cross or a race lays its own ground
64 m either side of its line, 248 heightmaps of 16 × 16 terrain cells from the terrain's own heights.
Godot's HeightMapShape3D splits its cells along the other diagonal from Terrain3D's collision: laid as it
is, it sits up to 0.50 m off it (median 0.01 m, 95th percentile 0.17 m, by 171 rays); mirrored, 0.000 m.
J1's features are colliders of their own, there wherever the camera is. With the camera left at the
start, the autopilot rode the cross course on that ground in 112.2, 117.2 and 132.9 s at 26, 18 and
12 m/s, against 111.9, 117.0 and 132.9 s with the camera following it. The autopilot's reading of the snow looks
through this ground (`autopilot.gd`'s `through`): its triangles read a few centimetres off the terrain's own heights,
and at 0.5 m apart that passes for a lip. Before X1 it cost little on the cross; on the High Point race it braked
every rider on the run-in to Colman Pool, and all of them, the plain autopilot too, reached the water at 5.6 m/s and sank.

**Judged events.** A judged event takes each run's score from a hook, `ride.gd`'s `score_hook`: the
judges below, or a test's script. It is given the run (its time, landings, crashes, main trick and what the
judges watched) and returns a score. Medals go by thresholds, as in SSX Tricky's Showoff, on the judges'
scale: the slopestyle's gold at 75, silver 60 and bronze 45; the big air's, on its two jumps, 150, 120 and 90;
the freeride's 80, 65 and 50. All are game values (The judges, below). A slopestyle tie goes to the better other run, and a big air tie to the better
best jump; these tie-breaks are the game's, not checked against the ICR. Big air takes two jumps as
different tricks when their names differ (`rider.gd`'s names: 360, Backflip + Mute …), not by FIS's
finer rules.

**The freeride.** It finishes through the arch: across its plane within 20 m either side of it and
15 m of its height. Both are choices. R starts the run again at the gate; only falling 60 m under the
arch, out of the map, does that by itself.

**The career file.** `career.json`, beside `best_times.json` (a save is always whole: Saved files, above), keeps each event's best medal and its best
results: a cross's best place and qualification time, with a mark if boost set that time, a judged event's
best score, a freeride's or a timed event's best time, and the tricks landed in judged events, which the judges' progression reads. The picker shows the results
beside the event. It also keeps the street spots found (The spot book, above), and the goals met and the riders they opened, each
with when (`goals`: Goals that open the next map, below).

Known limits:

- **The others ride skis.** A heat's other riders are on `riders/ski.tres` whatever the rider picked (Rider
  profiles): the rivals' limits were measured on skis, and the roster doesn't use the board.
- **Trunks and boughs stream round the rider only** (`tree_collision.gd`), so the others ride through trees far from
  it. The rivals' lines keep clear of trunks by reading the trunk tiles (Ghosts and rivals), and not of boughs.
- **Most heats aren't ridden.** Only the rider's heats are ridden on the map. Every rival rides the qualification, but
  the other heats go by qualification time and form, so a rival's fall or its line can't lose them one.

### Goals that open the next map

`docs/GAME_LOOP.md` opens each map SSX 3's way: any one of a map's goals opens the next map's bus (its "Ten hours"
table), as any one of SSX 3's Peak Goals opens the next peak [MAN-3]; and medals open the riders (its "Rewards"). Task Q2
builds them. The goals are data, the `goals` block of `game/events.json`, and `scripts/goals.gd` reads them against the
career file, the best times, the spot book and the secret buildings found.

**Career and Free.** The picker's title row has a switch. In **Career** the buses and the riders open by the goals; in
**Free** everything is open, as SSX Tricky's Single Event stands beside its World Circuit, the one mode that unlocks tracks
[MAN-T]. The switch is kept in `rider.json` with the rider pick and starts in Career, so a new player's first ten minutes
are Seattle on skis. In Career a closed bus is greyed with the goals that open it and how far the career has got on each:

```
Bus to Stevens Pass   (closed)
    Seattle Ski Shuttle, 6:30 to 9:00, from Executive Hotel Pacific, 400 Spring Street, via I-5, SR 522 through Monroe, US 2
    Opens with any one of Seattle's goals:
      · a medal in each of Admiral Way cross, Kinnear Park slopestyle, Lumen Field big air and Hiawatha Playfield biathlon (1 of 4)
      · more than 30 % of the 1,310 reachable street spots (394, 0 found) and a secret building (0 found)
      · High Point to the Fauntleroy ferry under 10:16.27 with P off (best 10:17.27)
```

At its stop B boards nothing and the prompt says the bus opens with a goal. A closed rider is greyed, and a line under the
riders names the medal that opens each. A goal met is written on the results line of the run that met it, over the keys:
`Goal met: High Point to the Fauntleroy ferry under 10:16.27 with P off. The bus to Stevens Pass is
open. The heli is open: H in a free-ride.` A medal that opens a rider adds `The snowboard is open: pick it over the runs.`
A find in the spot book or a secret building found that meets a goal says so on the HUD, as a free-ride has no results line,
and over the menu the picker opens what it opened at once. In either mode a goal met goes into the career file with its
time and stays met, but only Career says so: Free closed nothing. A career from before Q2 opens what its medals, scores and
finds had earned on its first load, and a rebuilt spot book closes nothing again.

| Map | Opens with any one of | The figure, and where it comes from |
|---|---|---|
| Seattle | A medal, clean or assisted, in each of the Admiral Way cross, the Kinnear Park slopestyle, the Lumen Field big air and the Hiawatha Playfield biathlon | The task's four events: GAME_LOOP's cross, slopestyle and big air, and the biathlon in place of the Showoff course, which has no event |
| | More than 30 % of the spot book's reachable spots, found any way, and one secret building | 394 of 1,310 (below). SSX 3 asks you to "collect more than 30% of the Crystals" (its Xbox manual, "Conquer the Mountain"), the figure GAME_LOOP took and the owner hadn't checked |
| | High Point to the Fauntleroy ferry under 616.27 s (10:16.27), on any rider, in either category, on a run P was never on for | The autopilot's time on skis in the gate's `city_runs_ski` ride on `main` at 1070e67, 2026-11-11; GAME_LOOP had 612 s. Since I18 the autopilot rides it in 653.2 s on skis (651.0 s as the race's plain autopilot), so the goal no longer calls the bar its time; whether the bar moves with it is the owner's call |
| Stevens Pass | A medal in Brennan's Trail cross and in the Cowboy Cliffs freeride; or a Cowboy Cliffs score of 80 or more; or all 75 runs timed with P off | 80 is the freeride's gold (Judged events), read from `events.json`, not copied |
| Crystal Mountain | A medal in the Queens cross and in the Bear Pits freeride; or a Bear Pits score of 80 or more; or all 139 runs timed with P off | GAME_LOOP's "as at Stevens": the Exterminator, Crystal's third event, is in no goal |
| Mt. Baker | Nothing: the finale, the Legendary Banked Slalom | |

The peaks open in order: Crystal's bus opens with a goal of Stevens' only once Stevens' is open, so a goal met in Free mode
at a ski area waits on the map before it. The snowboard opens with a medal in one event, the snowskate with medals in two and
the splitboard with three, in the order of GAME_LOOP's Rewards list (D1, then D3 and D2). A medal counts once an event,
clean or assisted, and an event's own rider counts as its own event (the banked slalom on skis and on the board are two).
Switching to Career on a closed rider puts the rider on skis but keeps the pick in `rider.json`, so Free puts it back, as
does the next load after the medal that opens it, and a pick from before Q2 isn't lost; an event's own rider the goals keep closed is greyed with its medal, and riding into that
event's gate in a free-ride puts the rider on the first of its riders that is open.
The heli (Phone a heli, below) opens with any of Seattle's goals.

**The spot book's goal.** Half the book couldn't stand: only 397 of the 1,319 lie within 500 m of a course (The spot book),
and R2's free ride put the rest in reach. So the goal is a share of what the free ride can reach, by a rule that reads the
map. A spot is reachable if at some point of its line, every 2 m along it and 2.5 m either side of it (inside the book's
3 m), the free ride could set a rider down there: the ground has a height, a ray from above meets neither water nor a
roof (the test `free_ride.gd`'s `drop_at()` puts a start through), and that ground lies in the band the book finds the spot
in, from 3 m over its line to 3 m under its foot. `spot_book.gd`'s `reachable_count()` counts them once a map, from the
map's own `Spots` node, in 11–16 ms. On the current `street_spots.json` it finds 1,310 of the 1,319; of the 9 it turns
away, as each line's first point reads, 6 lie over the Sound's water (piers and sea walls), 2 under a roof, and 1 stair set's
line lies 4.6 m under the ground. More than 30 % of 1,310 is 394, counted in whole numbers, since 393 is exactly 30 %. The
rule's count is the same read at the menu as after 30 physics frames, and `test_progression.gd` fails if the goal asks for
more spots than the rule finds.

Known limits:

- **The rule is generous.** It asks whether the free ride can set a rider down beside a spot, not whether one can ride
  there from a run or a street, so 1,310 of 1,319 pass. It reads the map as the free ride does, so it shares its gaps: the
  middle of Green Lake, where the lake's mesh lies more than 1 m under the ground, reads as ground (`test_puget_sound.gd`).
- **Every find counts.** A pass under the autopilot counts as a grind does, as the book has counted them since Q1. The
  goal's `how` can count only grinds and wall rides, which is the owner's call (the task's comment of 2026-11-03).
- **P counts toward no time.** The peak race and every run's time count only runs P was never on for (the career's
  `driven`, written by `timed_ride.gd`), since the ride review measured the game's own autopilot down High Point in
  616.02 s, under the gate's 616.27 s: P alone would have met the goal. A best time P helped with is still kept as one, as
  before, and where a goal would have counted it the results line says `P was on: no goal counts this time`. Bests from
  before Q2 don't say who drove them, so they count toward neither goal. Medals and finds won with P on
  still count, as they have since L1 and Q1; whether they should is the owner's call.
- **Every run's time can only be met on that map,** where its runs are. `driven` keys each run by its map, since the best
  times key it by name alone and Stevens and Crystal share Broadway, Easy Street and I-5.
- **One career holds both modes.** A medal won in Free mode counts in Career, so Free isn't a sandbox for the goals, as
  SSX Tricky's Single Event is. Keeping them apart would be a design call.
- **Nobody has looked at it on a display.** The switch, the greyed buses and riders and the lines under them were measured
  headless only: at 1920 × 1080 a new career in Career mode still shows run 1 unscrolled, 368–407 px down the scroll.

### Trick runs, combos and boost

Each run has a Trick variant, its button beside the run's, scored instead of timed: SSX Tricky's Showoff
(`docs/GAME_LOOP.md`). `scripts/scoring.gd` holds the rules, and it takes the rider's own reports, so every
trick `rider.gd` names is scored by name. All the values are game values, set against the rider's rates
(540°/s of spin, 360°/s of flip, about 1.4 s of air off a charged jump on the flat).

| Trick | Points |
|---|---|
| Spin | 500 a half turn: a 360 is 1,000, a 1080 3,000 |
| Flip | 2,000 a whole flip |
| Grab | 500, and 1,000 a second held |
| Taken riding switch | +500 |
| Snowskate's deck | 1,500 a whole roll, 500 a half turn under the feet: a 360 flip is 2,500. An ollie is 200 |
| Grind | 500, and 100 a metre; half if it ended by losing the balance |
| Wall ride | 500, and 100 a metre along it or up it |
| Manual | 500, and 500 a second held |

A landing keeps its tricks' points whole when clean, 75 % when hard and 50 % on a stumble, and nothing in a
crash. Tricks chain while each comes within 3 s on the snow of the last; the clock stops in the air, on a rail or a
wall, and, since the owner's call of 2026-11-06, in a manual once the HUD names it (held 0.5 s, `rider.gd`'s
`MANUAL_MIN_S`). So a 360, a manual held 4 s and a 360 bank as one chain of three, (1,000 + 2,500 + 1,000) ×3 = 13,500,
where the clock running through the manual banked the first 360 alone after 3 s. A wall ride already stopped it, since the
rider is off the snow on a wall. A chain pays its points times its links, up to ×5, when it is
banked: 3 s after its last trick, or at the finish. A run that crosses the line mid-trick (in the air, on a rail or a wall,
or in a manual) waits for the trick to end, the owner's call of the same day: a landing's trick goes on the chain and is
banked with it, a crash loses the chain, and then the result shows. A rider still up 5 s after the line, about 3.5 times
the 1.4 s of air off a charged jump (a game value), is in with what was banked, and the trick still going pays nothing. A crash, or R back to a checkpoint, loses the open chain, so a
rider can't carry one over ground it can ride again. The HUD shows the score and the open chain under the trick line, and each trick line says what its
trick paid.

A run's best score is kept beside its best time, in `best_times.json` under `trick: <run>`, per rider as the
times are, and the Trick button shows it with its medal. The medals are Garibaldi's thresholds, gold 55,000,
silver 40,000 and bronze 25,000 (the game's manual, `docs/GAME_LOOP.md`), taken as what a kilometre of run
asks for: they scale with the run's length, with a quarter of them the least, so a 100 m run asks gold at 13,800.

**Boost.** Tricks fill a meter over the progress bar on a race, which here is a timed run or a cross's
qualification and heats: SSX Tricky divides a course into its Race and its Showoff in the same way. 4,000 points
fill it, before any combo, so a 360 fills a quarter. Holding Q tucks and spends it in 5 s of holding, as
1.5 m/s² along the plank: the pull of the Admiral Way cross's 8.9° mean pitch (g sin 8.9°), so it rides that
slope as if it were twice as steep. It pushes and spends only tucked on the snow, not braking, on water or in a
manual. The meter starts each run or heat empty. A Trick run, a judged event, a slalom, a biathlon and a survival don't spend
it. A boost gains 2.8–2.9 m/s over 2 s on the flat from 12 m/s, as its thrust against friction and drag gives. The
other riders in a heat do no tricks, so only the player has it.

**Clean and assisted bests.** A run is clean if it used no boost and no web, and assisted if it used any of either. Each
run keeps one clean best and one assisted best (`scripts/bests.gd`), both saved, and both on its button:
`clean best 1:28.00   assisted best 1:25.00 (boost)`. An assisted time can never displace a clean one, or the reverse: each
is measured only against its own, and the result line says which it was, `1:27.00 assisted (boost)   best 1:25.00   +2.00`.
`best_times.json` keeps a clean best under the run's name and an assisted one under `assisted: <run>`, with what it used under
`assisted how: <run>`, so a save from before this loads as clean, except that a time S4 marked `boosted: <run>` loads as assisted,
and that run has no clean best until one is ridden. Holding Q with an empty meter pushes nothing, so it uses no boost. A Trick
score goes the same way, by the web, since a Trick run spends no boost.

Everything the career file keeps of an event goes the same way: a cross's qualification time and best place, a race's place and
time, a judged event's score, a freeride's or a timed event's time, a biathlon's time, and a survival's time, kills and level. A
cross's place and medal, and a biathlon's or survival's result, are assisted if any stage of it used an assist, and a stage restarted from the
pause leaves nothing behind. A judged event's score and medal go by the runs that count: its clean score counts only clean runs, and
its assisted score is the best result an assisted run counts in, so a clean 80 stays clean beside a web's 60. A banked slalom
or a timed event goes the same way, the owner's call of 2026-11-06: the clean time and medal by the fastest clean run, the
assisted ones by the fastest assisted run. A clean run at gold pace and a faster boosted one earn the clean gold and the
assisted gold, where until then the one medal went to the faster run's category.
**A medal reads the result that won it, in that result's category.** The career keeps a clean medal and an assisted medal of each
event, and the picker shows both, `Silver clean   Gold assisted (web)`. `Career.best_medal(id)` is the better of the two, for a goal
that asks only for a medal (task Q2). A ghost goes the same way: a run starts against the clean ghost, and from its first assist
races the fastest assisted one, if any, and each keeps its own file.

Known limits:

- **Nobody has played it.** The points, the 3 s and the ×5, the boost and the scale of the medals are first
  values against the rider's rates; a playtest will move them.
- **A Trick run has no clock.** R, or stepping back up a rise, can ride a stretch again for more points, at the
  cost of the open chain. SSX Tricky's courses only run downhill.
- **The finish waits 5 s at most.** A trick that ends later than that past the line, a fall of more than about 120 m
  or a manual held on, comes after the result and pays nothing, whatever it was.
- **Repeats pay in full.** The same trick pays the same each time, so a run of 360s can score as well as a
  varied one. The judges mind (below); the Trick score doesn't.
- **A clean best from before the categories can't come back.** S4 kept only the faster of two times, so a save it marked
  boosted holds no clean time for that run; it loads as assisted, and the run's clean best starts empty. A button with both
  bests carries a second number.
- **SSX's other meter rules aren't here.** The meter doesn't drain while riding without jumping, and a full one
  opens no Uber tricks, TRICKY letters or infinite boost (`docs/GAME_LOOP.md`).
- **UW street line.** `docs/GAME_LOOP.md`'s Showoff course waits for its route to be cleaned up; the variant
  rides the runs the map has.
- **The HUD is unseen.** Headless has no pictures. The score sits under the trick line and the meter over the
  progress bar's distance line; the owner can check them from any Trick run and timed run, and a pad's focus
  across a run's two buttons.

### The judges

`scripts/judging.gd` scores the judged events the way `docs/GAME_LOOP.md` sets out, from what the game measures
on the run (`Judging.Watch`, which keeps the run's airs across a checkpoint reset). Six simulated judges mark
each run or jump, each an integer with up to 3 points of seeded noise either way. The high and low are dropped and
the other four averaged (FIS ICR 3403, 3403.2). The rules name the criteria; how each is read from the game's
numbers below is the game's choice. Each new event draws a new seed, and a test can fix it (`ride.judge_seed`).

**Slopestyle and big air.** Each judge's overall impression, 0–100, weighs five criteria equally (ICR 3403;
the judges' handbook, HB 8). A hit is an air with a trick, a grind, a wall ride or a manual.

| Criterion | What it reads | 0–100 |
|---|---|---|
| Difficulty | Each hit's rotation, flips and grabs: 8 a half turn of spin (a 1080 is 48), 25 a flip, up to 20 for a grab held 1 s, up to 40 for a rail | The best hits' average, over 1 hit for a big air jump and over 6 for a slopestyle run (Level A's 6 judged hits, ICR 3102.3.3), so a run that hits fewer scores less |
| Execution | S3's landing: skis and body off the travel and the slope's normal, and the EFH | Half for how far inside the 30° tolerance it came down, half falling from all at 1.5 m EFH to none at 3 m. A stumble keeps half, a crash nothing |
| Amplitude | Height over the lip, and landing in the sweet spot, half each | Height against what the jump gives at the top of its soft speeds with the pop, (v sin θ + 1.2)²/2g: 4.09 m on the big air, 1.25–2.09 m on Kinnear's kickers, 2 m off no feature. The sweet spot runs from a third of the way down a landing to its foot, which on the big air is its 28° point (J1: 29.3 m from the lip on a landing from 20 to 47.9 m), as `docs/GAME_LOOP.md` asks |
| Variety | Different kinds and directions: spin left or right, flip forward or back, each grab, the deck, rail, wall, manual | Full at 3 kinds in a big air jump, half if the jump repeats an earlier one of the final; full at 6 in a slopestyle run |
| Progression | Tricks new to the career, kept in the career file | The share of the run's landed tricks that are new. A trick that crashed wasn't landed: it isn't new, it stays off the career's list, and landing it later still counts |

A run with a crash is capped at 25 before the noise, a game value. A run of no tricks scores about nothing, so the
autopilot's jumps do. Big air counts the best 2 of 3 jumps with different tricks (L1, ICR 3502.3.1): a jump's trick
is its air with the most named in it, so a bump after the landing doesn't take its place.

**Ground scores once.** Once a rider has gone back along the line, by R, by being put back or on foot, no hit
counts until it takes off past the furthest point it had reached, within 3 m for the line's own jitter. So a kicker,
a rail or a jump off the flat can't pad a run by being hit twice, and the HUD's trick line says "ground ridden
already: no score". `Judging.Watch` keeps the rule for every kind of hit, a landing, a grind, a wall ride and a manual,
and counts each one it voids (I7): on Kinnear Park's line, R back to 300 m and a kicker, a rail, a wall ride and a
manual hit there count none and void four. A crash on that ground still counts, so going back costs and never pays. The rule needs one
number along the line, which is why it stands in place of "a kicker scores once": that would need to know which
kicker an air left, and would leave rails and flat jumps open. Ridden forward down Kinnear Park's line with a 360 off
each air, the line never reads as going back (0.00 m), and no hit is lost. A freeride has no line to keep to and R
starts it again, so the rule doesn't apply there.

**Freeride.** Each judge starts at 50 and moves up to 10 either way on each of the FWT's five criteria (FWT Judging
Rulebook 1.3, 2.1, by way of `docs/GAME_LOOP.md`), then takes off the deductions (FWT-J 4.3).

| Criterion | −10 to +10 |
|---|---|
| Line | Steepness and exposure under the path, half each: mean slope from 20° to 40°, and the share over 45° up to a quarter (Cowboy Cliffs' whole face is median 38.3°, 25 % over 45°) |
| Control | Down from +10: 10 a crash, 2.5 a hard landing or stumble, 1 a second an edge let go |
| Technique | The share of the time moving on a held edge: the share `rider.gd`'s carve gives back, from all at 35 % of the speed across the plank to none at 70 % |
| Fluidity | Speed while moving for that steepness: full at 0.4 m/s a degree, so 15 m/s on 38°, which rides Cowboy Cliffs' 817 m line in 54 s, inside the 40 s to 3 min a run takes (Frontiers 2025) |
| Air & style | Airs of a metre or more: up to a quarter of the range by height over 3 m, and a quarter with a trick, kept by how soft it landed. No air is the bottom |

| Deduction | Points | How the game reads it |
|---|---|---|
| Stopped or side-slipping | 1 a whole second, in all | Under 1 m/s after leaving the gate; or under 6 m/s with 70 % or more of the speed across the skis |
| Hand drag | 1–3 | The rider has no hands to drag, so a landing hard enough to put one down: 1 at 1.5 m EFH up to 3 at 3 m; a stumble 3 |
| Crash | 15–20 | 15, up to 20 from 6 m EFH, or a wall met as hard |

Time down after a crash is the crash's deduction, not a stop, and so is the first second after getting up (a game
value: the 2 m/s² push reaches 1 m/s in 0.5 s). Time stopped doesn't count against fluidity.

The medals' scales are game values, set against what these rides score on the ground. On J1's big air under the
autopilot, a 360 with a Tip grab held 0.7 s scores 72.25 the first time and 47.25 repeated, and a Backflip
65.50: 137.75, silver (seed 2026). Down Cowboy Cliffs the autopilot, which does no tricks and falls once, scores 35.25 with 21 off (the same seed).

Known limits:

- **Scale, not judgment.** The criteria's readings are arithmetic on the game's numbers. A judge's noise is
  independent of the run, and no judge favours a criterion or a rider, as real panels do.
- **Different tricks go by name**, as L1's rule does, not by FIS's finer rules.
- **Line reads the snow under the rider.** The doc asks for the 1 m slope grid (`face()` in
  `game_loop_courses.py`); the rider's own contact normal gives the same ground's slope, but not how exposed
  the ground beside it is.
- **The FWT's panel.** The rulebook's PDF couldn't be read here (no PDF reader in the sandbox), so its figures
  are the ones `docs/GAME_LOOP.md` took from it. The panel of six with the high and low out is FIS's, used for
  the freeride too.
- **A hand drag is inferred**, as above.
- **Only the keys do tricks.** The autopilot does none, so the ride tests script them: three jumps on the big air,
  and one run down Kinnear Park's line with a 360 off each air. That run's airs are low (0.46 and 0.67 m on the
  kickers, against their tops of 1.26 and 2.09 m, since task R7 graded 7th Avenue West's sidewalk), and only the
  first lands in the sweet spot. The run's scripted 180 off the steps at 146 m lands as a crash, at 2.05 m EFH.

### Ghosts and rivals

**Ghosts.** Each run is recorded at every physics frame, and the fastest on each line and rider is kept in a `career_ghosts`
folder beside the career file, one for each category (Clean and assisted bests): 240 kB for the 90.9 s of First Hill to Smith Tower, so about 1.6 MB for the longest
run. It rides alongside the next run as a see-through figure labelled Your best, with the gap to it on the HUD. A
run that didn't cross the line or missed a gate isn't kept. A timed run, a cross's heats and a race share one ghost per
line and rider; a freeride and a biathlon, which end elsewhere on their courses, each keep their own, and a survival
has none. A ghost has no collider and no ride reads it, so it can't change a ride.

A snapshot is 11 floats (`ghost.gd`): the time, the position, the heading, the normal the body lines up with, the
steer, the time in the air, the flip so far and a set of flags. That is the state H1's figure takes, bar the velocity,
which comes from the positions either side, so a ghost has the rider's jointed figure and its lean, tuck and falls.
`test_rivals.gd` checks a recorded ride of First Hill to Smith Tower at
`--fixed-fps 60`:

| Check | Over 5,451 frames | Limit |
|---|---|---|
| Read back from its file, against the rider it recorded | 0.0000 m at worst | 0.1 m |
| Its figure drawn on a second ride, against the first ride | 0.0001 m at worst | 0.1 m |
| Which way its figure faces, against the rider's | 0.0° at the median and the 99th percentile | 5° and 45° |
| The same inputs ridden again through the physics on a newly loaded map | 0.0000 m at worst, 90.87 s both times | 0.1 m |
| The same run at 20 Hz, as M1 would send it | 0.091 m at worst, 0.042 m at the 99th percentile | M1's own 0.5 m |

**Rivals.** A rival is the autopilot on a racing line, at limits over its 6 m/s² and 26 m/s (`rivals.gd`, the roster in
`events.json`). The roster's 15 go from 6.5 m/s² and 27 m/s up to 10 m/s² and 32 m/s, and a grudge can take the fastest
to 11.95 m/s² and 33.95 m/s. These are game values, set by what rides: all 15 on all ten runs (Known limits, below),
and the three who race on all ten at their worst grudge (`test_rivals.gd -- --grudge 3`) with no wall hit.

A racing line bends away from the centre line to take its turns wider. It stays inside a corridor read off the map at
every 4 m: out to 6 m either side, until a wall, a step of 0.3 m, a 20° slope, water over the ground or a trunk, less 2 m of margin.
The line inside that corridor is the one that bends least (the sum of squared second differences, relaxed coarse to
fine). Then it is checked again, which the corridor's readings can miss: a 0.85 m ball along it finds a post between
two readings (the North Arcade's, at 1,847 m of Pike Street), and a 0.45 m ball along the 12 m chord finds a building
on the inside of a turn, since the autopilot aims 12 m ahead at 20 m/s and rides the chord (a corner at 748 m of Kinnear
Park). Whatever they meet pulls the line in. Each rival rides `line` of the way from the centre line to this line and
`side` metres to one side where there's room, so that four riders don't ride one path. Laying a cross's ground and
reading its 15 rivals' lines takes 0.34 s, once, before the count. The lines are kept for the session by the line's name
and where it runs (I7), so starting a cross or a race again reads none of them. Before, they were kept by the course,
and the Queens cross, whose line is cut from Queens afresh at every start, read a new set each time and kept them all:
five starts after its two rides left seven. Each start lays its own ground strip and the event's end frees it, so the
kept lines look through the strip of the start reading them; before, a race or a cross on a whole run, whose course
is the same each time, read through the first start's freed strip and met the new one. What is kept is the first
start's reading. A line read again after another ride can come out a little different, most likely because the
corridor's rays meet Terrain3D's collision, which is built only round the camera: on the board after the skis at
Crystal, Queens' rivals rode from 0.1 s faster to 2.6 s slower on lines read again than on the ski start's
(`test_resort_events.gd`, I7). Kept, a line reads the same for the session, but it is whatever its first start read.

Three rules keep the rivals from what the plain autopilot's look-ahead would cost or what speed would bring:

- **A table for the plan.** Each rival reads its speed plan outright from a table made once, per metre, carried back from
  the finish. Since task I14 the table is the plain autopilot's own plan (`Autopilot.plan()`): both take each 5 m step
  with one function (`_plan_step()`: the braking, the turn at `a_lat`, the lip, and the cap at every step), and the plain
  autopilot's `allowed()` carries its 160 m look-ahead back from the table 160 m ahead, so at every metre the two agree to
  0.000 m/s (`test_contracts.gd`). A rival has two rules of its own: the lips below (`LIP_MIN_MS`), and on the run-in to
  water turns held to the plain autopilot's `Autopilot.A_LAT`, not a copy of its 6 m/s². Before I14 they parted on steep
  ground: `allowed()` started from the cap 160 m ahead and capped only its answer, so down 70 m of 40° it let skis on at
  26.00 m/s where the table had 22.73, and on the snowskate's rollover, whose 30° runs 150 m to the line's end, it
  couldn't see the last 21 m of it from the top: 1.61 m/s faster.
  `allowed()` took 0.98 ms of a rider's 1.97 ms physics step with 8 riders on the course, under a machine load of 32. With
  the table 16 riders take 2.47 ms a physics frame at a load of 8 and 4.45 ms at 26, against 26 ms before it at about
  30, and 4 riders 1.1 ms at a load of 8.
- **No crawling over a lip.** A rival plans to come off a lip at 8 m/s or more. At the autopilot's 4 m/s, 3 of the 15
  dropped down the face of James Street's second 5 m drop, before F1 graded it, and touched its steepest triangle, losing 2.4–3.1 m/s (6
  and 8 m/s touched none of them; 10 m/s touched 1).
- **The run-in to water is the plain autopilot's.** For 130 m before water a line is the centre line's own points and
  takes the plain autopilot's reading of its lips and its 6 m/s². Read from another start along the line, the same
  snow reads other speeds (12.5 m/s for 16.2 at Colman Pool), and braking for them left 9 of the 15 too slow to skim.

**Races.** The rider and three rivals (Kai, Ines and Wren, the fastest, the middle and the slowest kind) race each of the first ten hand-picked
runs on its own ground (above) to SSX's finish order: the places as riders cross the line, the rest by how far they got.
You ride on to the line even if all three are in. Medals go by place, as in SSX Tricky's finals (the game's manual, `docs/GAME_LOOP.md`), and the best
place and time go in the career file. The rider below is the plain autopilot, passing through the rivals, and each race reads the same raced alone or in `test_rivals.gd`'s order:

| Run | Plain autopilot | Kai | Ines | Wren |
|---|---|---|---|---|
| First Hill to Smith Tower | 93.4 s | 88.7 s | 94.5 s | 96.5 s |
| Pike Street to the piers | 215.3 s | 195.3 s | 212.6 s | 210.7 s |
| Queen Anne to the Needle | 193.3 s | 181.4 s | 184.7 s | 188.4 s |
| Beacon Hill to the stadiums | 370.7 s | 349.6 s | 353.8 s | 361.6 s |
| Phinney Ridge to Gas Works | 377.3 s | 349.5 s | 358.0 s | 364.6 s |
| Red Square to Husky Stadium | 171.6 s | 154.2 s | 157.1 s | 165.2 s |
| Volunteer Park to Lake Union | 248.3 s | 229.5 s | 232.5 s | 238.4 s |
| Admiral to Alki Beach | 216.3 s | 204.3 s | 211.2 s | 211.4 s |
| Kinnear Park to Elliott Avenue | 173.3 s | 152.6 s | 155.8 s | 156.4 s |
| High Point to the Fauntleroy ferry | 654.8 s | 610.1 s | 611.1 s | 617.9 s |

None of the three hits a wall on any run, as `rider.gd` counts one: more than 2 m/s lost against anything steeper than 60°.
They fall 0–2 times a run and get up and ride on. The plain autopilot falls once on Pike Street off MarketFront's terrace
(task F4), where Kai, Ines and Wren fall once each too, and all three finish
ahead of it; and since I18 once on Kinnear Park, at its lip at 141 m (task I26), where Kai and Wren fall once too, and since I20 Ines, and all three still finish ahead of it. On First
Hill, where nobody falls since F1 graded James Street, the plain autopilot finishes 2nd since I18, ahead of Ines and
Wren, and takes silver; before I18 only Wren, at its lower limits, finished behind it. Pike Street moved last with F5, which carries the Salish Steps down to the plaza (2026-12-19): before it the plain
autopilot rode it in 224.1 s, Kai in 202.6 s, Ines in 221.2 s and Wren in 218.5 s, and all three came off the last tread at
8 m/s or more, as a rival does off any lip, and fell 1.32 m down at 2,076 m, at 4.1–4.3 m EFH. Before I19, which rides the
steps as a slope (2026-12-18), the plain autopilot rode it in 230.2 s, Kai in 203.3 s, Ines in 226.8 s and Wren in 223.1 s,
with Kai and Wren falling on the steps and Ines not.
Pike Street and Kinnear Park moved with tasks I4 and I5, since a rival gets up from a fall by the rider's own rules:
before I4 Kai rode Pike Street in 230.2 s and Wren in 227.2 s, with Ines falling once and Wren twice, and Wren rode Kinnear Park
in 159.3 s; between I4 and I5's tumble from touchdown Kai rode Pike Street in 228.0 s and Ines in 227.0 s, falling three times. High
Point moved with T5, which took the brake off the run-in to Colman Pool (the autopilot's known limit): before it the plain autopilot
rode it in 619.4 s, Kai in 596.9 s, Ines in 600.2 s and Wren in 609.4 s. Every race moved with I12's drag in the lips' flights
(2026-11-20): before it Kai rode Pike Street in 222.6 s and Ines in 225.5 s, falling twice each and beating the plain autopilot,
and nobody fell on Volunteer Park. Pike Street moved again with I13, which flies a rider off two of the Overlook Walk's
edges (2026-12-04): before it the plain autopilot rode it in 227.9 s, Kai in 231.5 s, Ines in 229.0 s and Wren in 235.3 s,
with Ines falling three times and all three behind the plain autopilot. Five races moved with F3, which ended `groom`'s
shelves (Vertical exaggeration; 2026-12-06): before it the plain autopilot rode Pike Street in 229.1 s, Kai in 224.2 s, Ines in
227.1 s and Wren in 226.7 s, with Kai and Wren falling twice and Ines once; on Volunteer Park, where the plain autopilot and all
three fell once, 249.5, 238.1, 241.4 and 246.2 s; on Kinnear Park, with Wren falling twice and behind the plain autopilot,
157.0, 140.7, 145.8 and 158.6 s; on High Point 615.0, 591.7, 595.9 and 605.5 s; and on Phinney Ridge 376.1, 346.4, 353.0
and 365.6 s. Kinnear Park moved again with R7, which graded 7th Avenue West's sidewalk (Vertical exaggeration;
2026-12-09): before it the plain autopilot rode it in 154.1 s, Kai in 138.2 s, Ines in 142.8 s and Wren in 152.8 s, with
Wren falling once then too. I21, which reads no turn past a line's end (Known limits; 2026-12-14), changed every
race's hash and its times by 0.2 s or less, with the same falls and finish orders (Beacon Hill's to the tenth as before): before it the plain autopilot rode Queen Anne
in 193.6 s and Admiral in 217.3 s, Kai Admiral in 205.1 s, Ines Red Square in 158.4 s and Admiral in 210.7 s, and Wren
Queen Anne in 188.9 s. I21's gate rode the city on a checkout whose ground predates F3 on Pike Street, Phinney Ridge,
Volunteer Park, Kinnear Park and High Point; there the races moved by 0.2 s at most (Kai and Ines on Volunteer Park and
Kinnear Park), so those five rows stood as F3 and R7 left them. Every race moved with I18, which reads the autopilot's
lips only where the rider leaves the snow, on the line and 4 m beside it (2026-12-16). The rivals read the same lips
(`rivals.gd`'s `prepare()`), and the caps beside the line, on ground they don't ride, slow them most on First Hill, Kinnear
Park and High Point (task I27); I18's lips alone give the same rival times to within 1 s, so it is the readings and not
its steering. Before I18 the plain autopilot, Kai, Ines and Wren rode First Hill in 91.4, 81.9, 85.4 and 92.0 s; Pike
Street in 232.9, 229.3, 221.4 and 231.4 s, with Kai falling once and Ines and Wren twice; Queen Anne in 193.5, 181.5,
184.1 and 188.8 s; Beacon Hill in 371.0, 349.7, 352.8 and 362.1 s; Phinney Ridge in 376.4, 346.4, 352.5 and 365.7 s; Red
Square in 172.5, 155.6, 158.3 and 166.2 s; Volunteer Park in 245.8, 233.5, 237.1 and 242.5 s; Admiral in 217.2, 205.0,
210.6 and 213.0 s; Kinnear Park in 154.0, 139.2, 142.7 and 152.4 s (153.9, 139.0, 142.5 and 152.3 s on `main` at 6028731,
ridden for I18's review), with only Wren falling, once; and High Point in 621.9, 602.7, 601.7 and 610.9 s. Every race
moved again with I20, which puts the air's drag in the plan all four ride by (Known limits; 2026-12-21), with the same
finish orders but Admiral's, where Ines passes Wren: before it the four rode First Hill in 94.7, 90.4, 96.4 and 98.2 s;
Pike Street in 216.6, 193.9, 213.4 and 209.9 s; Queen Anne in 193.2, 182.0, 185.5 and 188.4 s; Beacon Hill in 370.8, 349.7,
354.1 and 362.1 s; Phinney Ridge in 377.0, 350.5, 358.7 and 365.6 s; Red Square in 171.9, 154.5, 157.3 and 165.3 s; Volunteer
Park in 248.4, 230.5, 233.5 and 239.3 s; Admiral in 216.4, 204.9, 212.2 and 212.0 s; Kinnear Park in 173.2, 152.8, 153.6
and 157.4 s; and High Point in 651.0, 611.1, 612.2 and 618.4 s. The `rivals`
step checks finishes and wall hits, not pace.

**Knocks and grudges.** Two riders touch within 0.8 m of each other (the 0.3 m bodies and their arms) and 1.5 m of height.
At 2 m/s closing or more it is a knock, and the one going into the other faster does the knocking: the other goes down as
after any crash, and each changes by half the closing speed, as two riders of one mass with no bounce. A rival you knock
down holds it against you in the career file, as in SSX Tricky (`docs/GAME_LOOP.md`), and the next time it starts it holds a turn
0.65 m/s² harder and lets the speed run 0.65 m/s further per knock, up to 3, with its name tag in red. For the first
2 s after the gun it keeps to its racing line. Then, within 12 m, if you are ahead and within 3.5 m of its line with
nothing between you, it steers at you. The rule for a knock holds from the gun, even where the lines come together.
A rival with no grudge passes through you. A rider down, on a rail or on a wall neither knocks nor is knocked, and one knocked
down from a rail or a wall comes off it first (Tricks, landings and crashes, above). All of these numbers are game values. On Queen Anne to the Needle with
every grudge at its most (ridden before I20), Kai rides 179.2 s for 181.5 s, Ines 180.8 s for 184.1 s and Wren 183.6 s for 188.8 s, and they
knock the plain autopilot down once.

The 2 s (`rivals.gd`'s `HUNT_GRACE_S`, task X3) come from the first 6 s of 20 starts on `536c3ac`. With Kai
holding 3 knocks in the next lane, 2.5 m away, the rider started each of the ten races once with no key pressed
and once on the plain autopilot. The one knock came on Red Square with no key pressed. Kai came for the rider at
0.20 s and knocked it down at 1.73 s, still at 0 m along the line. Rounded up to the next whole second, that gives
the rider time to get away. On the same 20 starts in `test_rivals.gd` nobody hunts or knocks the rider down in
those 2 s. Kai still comes for the autopilot at 2.03 s on Red Square and 2.22 s on Kinnear Park.

**Name tags.** Each rival riding with you has its name over it, in white or, holding a grudge, in red; the ghost's reads
Your best (or Your assisted best), smaller, slanted and pale blue, as see-through as its figure. Since task U5 they are
drawn on the HUD (`name_tags.gd`) at 28 px, the ghost's at 24 px, whatever the distance, over the point
`Camera3D.unproject_position()` gives 0.3 m over each rider's head (`rider_figure.gd`'s 1.75 m), and laid out every frame:
the rivals on the screen nearest the camera first, then the ghost, which isn't racing, each held on the screen sideways and
moving up until it clears the tags already placed. A tag is hidden when its rider is behind the camera or off the screen,
or, the first excepted, when it would have to go over the top of the screen. Before, each was a `Label3D` 0.5 m tall
over its rider, and from the chase camera, riders abreast at the start or a field pulled ahead stand in a row on the
screen: #72's renders at 1920 × 1080 showed Wren, Kai and Ines on top of each other. `test_rivals.gd` measures every
tag on the screen in First Hill's race with a ghost out, at 1920 × 1080, 1280 × 720 and 2560 × 1080, at the count and 2,
5 and 10 s in, the rider waiting 1 s at the start as `capture_ride.gd`'s race does. The `Label3D`s crossed at every one
of those moments: Your best over Kai's and Ines's at the count, with Wren's 77 px past the screen's right edge at
1920 × 1080, then three or four pairs crossing, the tags down to 19–29 px tall by 10 s. On the HUD none crosses another or the screen's edge at those moments, and none needs
hiding: the rivals' tags are 43 px tall and the ghost's 38 px, at both sizes alike, since the HUD lays out in its
1920 × 1080 canvas at either (`canvas_items` stretch). At 2560 × 1080, which it lays out wider, the same tags stand
320 px further right, and Wren's needs no holding at the edge. With the field moved onto one spot 150 px from the top of
the screen, Kai's tag stands first, Ines's goes over it, and Wren's and the ghost's are hidden, though the ghost is
nearest, with no room left under the top. Each of the races of parts 3 and 4 prints a hash of every rider's position and
velocity at every physics frame, and all eleven are the same with the tags on the HUD as with the `Label3D`s.

Known limits:

- **No wall hit holds with the rider passing through.** The gate's ten races have touches off, so that they measure how
  the rivals ride, as the owner accepted for box 1 on 2026-11-03: none hits a wall on the rebuilt data, F1's James Street included. With touches on and the plain autopilot
  as the rider, before F1, nine runs had no knock and no hit, and on First Hill the rider knocked Wren down at 622 m and Wren lost 4.8 m/s on
  a face F1 has since graded. That one hasn't been ridden again with touches on. The cross and one race with every grudge at its most have touches on, with no wall hit.
- **A fall can still meet a wall.** Over all 15 rivals on all ten runs, 150 rides all finish and 149 hit nothing. Wren
  lost 14 m/s on the end of Admiral Way's second berm in that sweep's sequence, having fallen first. Raced alone, or in the
  same field on that run alone, it took no hit. That sweep is from before T4, and nobody has ridden it since. That end
  stood over the street left of the line, 0.19 m at 2.4 m and 0.39 m at 3.6 m, and from I18 to T8 Theo and Otis fell
  against it there in `test_events.gd`'s qualification. Since J2 it lies on the street across its whole width.
- **The gate races the ten in one order.** Each was also raced once alone in a new scene, and all ten read the same as in the sequence,
  every rider's time and falls. Before T4 Kai rode Kinnear Park in 142.0 s alone and 151.4 s with 2 falls in sequence (What rode before a
  ride). Nothing in the gate races them alone, so a change that brought this back would show in `tools/ride_order.sh`, on the plain autopilot, and not here.
- **No lines at the ski areas.** The lines read corridors the same way there, but only the city is tested: no ski area
  has a race or a cross yet.
- **A ghost leaves things out.** Grabs, spins as input, a charged jump and a snowskate's deck aren't in the snapshot, so
  the figure doesn't show them.
- **A ghost goes by time.** A judged run's ghost is its fastest, not its best score; S4 can change that.
- **A rival vanishes at the line.** It leaves the course on finishing instead of riding on and stopping.
- **A name tag shows through the scenery.** The tags are drawn over the scene, so a rival behind a building or over a
  crest still shows its name where it is, as a race game marks its rivals. Moved up out of each other's way, a tag can
  stand a few tags' height over its rider; nothing links the two. A tag moves a whole row at once when the tag under it
  comes or goes or two riders' distances swap, with no easing, which may read as a jump while the field carves. Nobody
  has looked at them on a display yet.
- **Nobody has played against them.** The rivals beat the plain autopilot, but a person's pace against them, the view of
  a ghost's see-through figure and the frame rate with 16 riders on a display need someone at the screen. The frame costs
  above are headless, on a shared machine.

### Multiplayer

**The lobby.** In Seattle, **Multiplayer: the Admiral Way cross**, beside the settings under the runs, opens a lobby in the
picker's place (`lobby.gd`, task M1). It takes a name (16 characters at most, Rider if left empty), a rider (the profiles
the picker offers, D1) and an address and port (UDP 24600 unless changed). **Host** waits for the others on that port and
names this machine's addresses on the network for them to type in; **Join** connects to a host's address. The roster lists
everyone in the order they joined, the host first, each on their rider, and follows a change of name or rider at once. The
host's **Start the heat** works with 2 to 6 riders in, the task's numbers. A heat is J1's Admiral Way cross, the first
1,296 m of Admiral to Alki Beach, ridden once by everyone in the roster from lanes laid across the start as a cross lays its
heats' (`rivals.gd`'s lanes, 2.5 m apart). Each rides their own rider, on the keys, the pad or the autopilot (P), and sees
the others as their jointed figures, solid, with their names over them in white; riders pass through each other. The HUD's
place is the host's. A rider in at the line watches until the rest are in or out; then all see the same order, with times
and Out for those who didn't finish, and the host's Enter starts the next heat with whoever is in the lobby then. Someone who
joins during a heat waits in the lobby and rides the next. A heat can't be held, since the others ride on: Esc asks whether to
leave it, with the heat going on behind the question, and leaving puts you out of it and back in the lobby; the free camera is
off. A heat keeps no best time, ghost, medal or career mark, and a session ends with the map.

**Who owns what** (`net.gd`). Godot's high-level multiplayer over ENet: the host is an ENet server and the others its
clients, each under a `SceneMultiplayer` of the Net node's own. The host owns the heat: who rides it and in which lane, the
count, the checkpoints and the finish order. Each player simulates their own rider, as on a run alone, and sends its state 20
times a second as X1's snapshot (Ghosts, above: 11 floats), unreliable and in order, with a 12th float for when it left. The
host sends its own and passes each client's on to the others. Each draws every other rider 100 ms behind, straight between the
snapshots either side, as a ghost is drawn, at its own clock plus the other's clock's offset from it. A player's clock is the
OS clock since their GO, and runs on whatever their frames do. Their race time counts physics frames: it waits while one is
late, and once more than 8 are due (133 ms) Godot drops the rest, which puts it behind for good. So each physics frame reads
off Godot's own count how far the race time is behind the clock, and a snapshot carries the moment on the clock that its frame
stands for, however late the frame ran (task G19). The offset is read off the states as they come: each gives the other's
clock as it left, and less ours as it is read, that is the offset less the time on the way, so the largest is the nearest. The
estimate sinks 2 ms a second so that it follows a clock that runs slower.

Past the newest snapshot a figure rides straight on at its last speed for up to 0.25 s, then stands there until the next
comes. That is the long end of the "50-250ms or so" for which Glenn Fiedler finds that "a simple extrapolation works well" on
"mostly linear motion" ([Snapshot Interpolation](https://gafferongames.com/post/snapshot_interpolation/)). Each machine reads
the network before every physics frame. Godot itself reads it once a process frame, after the physics, which would leave the
frames that catch up after a stall drawing the others from what came in before it. ENet sends each state as it is made
(`ENetConnection.flush()`), the host's passing on included, not at the next frame's poll. ENet's throttle, which drops a share
of the unreliable packets it sends once round trips run longer than the least it has seen, is off (What it took, below). A gap
of 4 m or more between two snapshots (a put-back) is drawn as a jump, not slid across. Games on either side of a change to
what is sent refuse each other in the lobby (`VERSION`, 2 since G19).

Each player starts the count as the host's word comes in, so each clock starts at its own GO, the network's delay apart, and
each finish time is the rider's own physics frames from its own GO. The host reads each rider's arc length off its
snapshots, counts the checkpoints it passes every 100 m, and takes a finish only once it has seen the rider past the last
checkpoint before the line, at a time before the finish it claims. A rider is out when they leave the heat (Esc, the lobby's
Leave, quitting, or a connection ENet gives up on after 2–5 s of silence), stand still 10 s (a cross's `OUT_S`), are still
riding 60 s after the first rider is in (a game value), or pass the course's time limit. The order is by frames, a tie by how
far past the line each was at its finishing frame, then the rest by how far they got. The host sends the order once everyone
is in or out, so every machine shows the same rows.

**What it measures.** `test_net.gd`, the gate's `net` step, runs a host and two clients as three Godot processes on
127.0.0.1, each with Seattle loaded (3.3 GB each), working the lobby's own controls: Ana hosts on skis, Ben joins on the
board and Cy on skis, once Ben is in, so the lanes come out the same each run. They ride two heats under the autopilot in
real time, 60 physics frames a second by the wall clock rather than the `--fixed-fps` of the other tests, at up to 120 frames
drawn a second, and each writes its own rider's place and where it drew the others at every physics frame, with the wall
time. In heat 1 the test stops each process as a busy machine does (`STALLS`): Ben for 300 ms just after the GO, more than
Godot makes up, then Ana, Ben and Cy in turn for 120 ms at 14–16 m/s, about as late as Ben's frames ran in the nightly gate
that failed on 2026-12-21. The test takes about 4.5 minutes, most of it the two heats' 2 minutes each.

The table is from the Windows desktop on 2026-12-22, otherwise idle. Three whole Seattles don't fit its 24 GB, so the test
ran there on a copy of the map with the ground and buildings within 400 m of the cross, on which each rider rides the same line,
0.000000 m apart.

| Check | Measured | Limit |
|---|---|---|
| The lobby | All three read the roster Ana ski, Ben snowboard, Cy ski; Start the heat is the host's alone; each rides the rider it picked | |
| Each draws every other rider against where that rider was 100 ms before, heat 1 with its stops (six pairs) | 0.270 m at worst (Ben draws Cy), 0.229 m at the 99th percentile, 0.051 m at the median, over 41,357 frames | 0.5 m, the task's |
| The same, heat 2, Cy's 30 s included | 0.198 m at worst, 0.139 m at the 99th percentile, over 20,975 frames | 0.5 m |
| The states each took of each other's | All of them: 2,297–2,303 in heat 1 from each rider, none lost; ENet's throttle at 32 of 32 throughout | |
| The finish order and times, heat 1 | Ana 1:50.183 (6,611 frames), Cy 1:51.667 (6,700), Ben 1:54.817 (6,889), the same rows on all three, and each rider's own time the frames the host took | to the frame |
| Cy quits the game 30.0 s into heat 2 | Ana and Ben ride on to the line in the same 6,611 and 6,889 frames as heat 1, and both hold Cy out and last; they stop drawing Cy 0.09 s and 0.11 s after it quits | |

Each process's physics frames keep a beat, a frame every 1/60 s by the wall clock, and run at or after it. A frame run late
(another process on the machine, a slow frame) is judged at its beat, since the rider and the figures it draws then stand for
that moment alike. The beat is read off Godot's own count: the last physics frame of a process frame was due the physics
fraction of a step before the process frame began. It moves on only where Godot drops time, in a process frame that ran 8
of them, so between two of those the least reading counts: the system can stop a process between Godot's reading of the clock
and the test's, which reads late. The test turns Godot's delta smoothing off, since a headless process calls its vsync on, and
the smoothing then ran the race clock up to 233 ms ahead of the wall clock after a busy spell.

A machine that drops time can't tell the others until its next state. Until that comes, a figure counts as right anywhere from
where its rider was to where it would have been with no time dropped. That covered 5 of a heat's 41,000 frames at most on the
idle machine, and 46 under the load below, where they were up to 0.536 m from where the rider was; the test prints both.

**What it took.** Each change to the drawing came from a run of this test (heat 1, the six pairs; G19's are further down):

| Run | Worst | 99th percentile | Median |
|---|---|---|---|
| 2: each state read as the race time of the frame it was made in, and each frame judged at the wall time it ran | 0.803 m | 0.233 m | 0.061 m |
| 3: the same drawing, each frame judged at its beat | 0.441 m | 0.332 m | 0.066 m |
| 4: each state stamped off the OS clock as it leaves, and sent at once | 0.268 m | 0.185 m | 0.030 m |
| 5: the stamp as the snapshot's 12th float, 4 bytes where a float of its own is 12 | 2.544 m | 0.211 m | 0.034 m |
| M1's gate run: ENet's throttle off | 0.281 m | 0.190 m | 0.030 m |

- **Judged at the beats.** Judged at the wall time it ran, a frame's own lateness counted as an error of the drawing: in run 2
  Cy ran a frame 47 ms late, and 47 ms of the others' 15 m/s read as 0.803 m. That run shared the machine with another copy
  of the test; read at the beats, its worst was 0.378 m.
- **States stamped as they leave.** Before, every pair drew the other 3–15 ms further back than 100 ms, steady for tens of
  seconds at a time (run 3; Cy drew Ben 15 ms back all heat). A state went out after the rest of its frame's physics, waited
  on the host for its next frame when passed on, and was read at the start of the frame after it came, while it said only
  the race time of the frame it was made in. Stamped off the OS clock as it leaves and read off the OS clock as it comes,
  only the wait between its arrival and the frame that reads it is left, which nothing in the state can show: up to a frame,
  8 ms at the 120 frames a second here, 17 ms at a display's 60.
- **ENet's throttle off.** In run 5 Ben's states stopped for 0.8 s, 1.7 s after the GO: Ben's frames ran on time, and both the
  host and Cy drew Ben standing while it rode 2.8 m. ENet's throttle is the likely cause, though no run caught it in the act:
  the stop came about 5 s after Ben joined, the throttle's interval, and with the throttle on, run 6 lost 1–4 of each
  rider's 2,333 states while the throttle fell to 30 of 32. With it off, it stayed at 32 in the four runs since (two of
  them side by side), and the two that counted the gaps in each rider's states lost none on 127.0.0.1.
- **Drawn through a stall (task G19).** The nightly gate of 2026-12-21 failed the four pairs with Ben in them, 0.736 to 0.883 m
  at worst, with Ben's frames up to 118 ms late at a load of 18 to 21. Three things in `net.gd` drew a figure in the wrong
  place around a stall. It stood on its last snapshot once 100 ms had passed without a new one. The stalled machine's own
  frames, catching up, drew the others from what had come in before the stall. And after a stall long enough for Godot to drop
  time, the others followed that rider's clock at 2 ms a second. The test now makes its own stalls, so this fails on an idle
  machine too. `net.gd` before and after, each run judged by the test as it is now, on 16 threads:

  | Heat 1, with the test's stops | Worst | 99th percentile | Median |
  |---|---|---|---|
  | Before, idle | 1.179 m | 1.139 m | 0.275 m |
  | After, idle, three runs | 0.240, 0.309 and 0.270 m | 0.199, 0.239 and 0.229 m | 0.039, 0.041 and 0.051 m |
  | Before, 24 busy loops beside it | 5.785 m | 5.153 m | 0.669 m |
  | After, 24 busy loops beside it, three runs | 0.305, 0.299 and 0.305 m | 0.124, 0.116 and 0.125 m | 0.019, 0.017 and 0.018 m |

What is left, in M1's gate run: drawn straight between snapshots 1/20 s apart, a rider's own track is off by 0.03 m at the
99th percentile and 0.10 m at worst; the rest is the clock. A rider the host draws, or one that draws the host, is drawn
0–7 ms further back than 100 ms (the median over each 10 s of the heat); one client drawn by the other, through the host,
2–11 ms, a wait at each of two machines.

**Bandwidth.** From ENet's own counts over heat 1 (116.7 s), and with the 28 bytes of UDP and IPv4 headers on each packet
added:

| Machine | Sends | Receives |
|---|---|---|
| A client (Ben, Cy) | 1,475 B/s in 23.7 packets a second (2,140 B/s with the headers) | 4,224 B/s in 47.5 packets a second (5,555 B/s) |
| The host (Ana) | 8,443 B/s in 95.0 packets a second (11,104 B/s) | 2,947 B/s in 47.4 packets a second (4,276 B/s) |

**Each rider's stream is about 1.5 kB/s on ENet's count, 2.1 kB/s (17 kbit/s) with the headers**: 20 states a second, each
about 71 bytes as ENet sends it, 99 with the headers, and ENet's pings. A client sends its stream once, however many ride. It
receives every other rider's stream, and the host's places 4 times a second, which go as Godot's dictionaries, about 115
bytes a rider each time: 1.4 kB/s of the client's 4.2 with three riders. The host sends each client the others' streams and
the places. At 6 riders that is about 1.5 kB/s up for each client and some 10 kB/s down, and some 50 kB/s up for the host
(about 0.5 Mbit/s with the headers), worked out from the parts measured here rather than ridden. Godot's own relay
(`SceneMultiplayer.server_relay`, on by default) is off. Through it a client sent each state to the host once for each rider
who would get it: in heat 1 of run 1, before the change, a client sent 2,870 B/s in 43.7 packets a second, and at 6 riders it
would send five copies. A 10 s probe of three peers in one process, 20 states a second each, read 2,885 B/s for a client with
the relay and 1,402 B/s without.

Known limits:

- **A LAN or a reachable address only.** There is no NAT traversal and no relay server: across the internet the host has
  to forward the UDP port. The test runs on 127.0.0.1, where nothing is lost on the way.
- **The host trusts each rider's own physics.** It checks the checkpoints and that a finish comes after the rider was seen
  past the last one, but a changed game could claim a faster time.
- **The host has to stay.** A client who leaves is out and the rest ride on; the host leaving ends the session for everyone.
- **The Admiral Way cross only,** with no rivals and no knocks: the riders pass through each other.
- **Nothing is kept.** The name lasts the session; a heat leaves no best time, ghost, medal or career mark.
- **A long stall still shows.** A machine that stops for more than 133 ms drops the rest of that time, so its rider stands
  still while the others draw it riding on, and its figure goes back when the next state comes. With Ben stopped five times in
  a heat at 14–17 m/s, 240 ms put its figure 0.41 m from where Ben was at worst, 270 ms 0.97 m and 300 ms 1.44 m. On Wi-Fi,
  where a rider rides on while its states are held up, a straight line does better: with a recorded heat's states held up for
  300 ms at a time, a figure came out 0.12 m off in the median case and 0.56 m at worst, and for 400 ms 1.14 m and 2.02 m.
  That is worked out from the recording rather than ridden.
- **The others are drawn a little late.** 100 ms by design, plus up to about 10 ms of the frames' wait above, which nothing in
  a state can show.
- **The places are wordy.** They go 4 times a second as dictionaries, about 115 bytes a rider, a third of a client's download
  with three riders; packed, they would be a few bytes a rider.
- **Nobody has played it.** Nobody has looked at the lobby or the others' figures on a display, or played a heat over a
  real network. Headless lays the lobby out but draws nothing.

### Biathlon

The Hiawatha Playfield biathlon (`game/events.json`, `scripts/biathlon.gd`) is an event in the IBU sprint's
format: three loops, five shots prone after the first and five standing after the second, and a penalty
loop for every target left standing, skied before the next loop. The clock never stops. The rifle rides on
the skier's back; stopping on the mat takes it off, lays the rider down for prone and gives the view down
the sights.

| | Here | IBU | Source |
|---|---|---|---|
| To the targets | 50.00 m, due north | 50 m ± 1 m, generally northward | ECR 2026, 3.4.2.1, 3.4.1 |
| Hit circle | 45 mm prone, 115 mm standing | the same | IBU, Rules Overview; Laaksonen et al. 2018 |
| Target centres over the mat | 0.90 m | 0.8–1 m | ECR 3.4.4.3 |
| Mat | 2 × 1.5 m | 2 × 1.5 m | ECR 3.4.3.2 |
| Penalty loop | 149.8 m, passing through the mat | 150 m ± 5 m, an oval on level ground, within 60 m of the range | ECR 3.3.11, 3.3.11.1 |
| A penalty lap, autopilot | 25.0 s | about 25 s | Laaksonen et al. 2018 |
| Loops | 3 of 707 m, 34 m of climb each, steepest 10 m 12.7° | sprint: 3 of 2.5 km (women) or 3.3 km (men), grade at most 25 % (14°) | ECR 1.4, 1.4.10.3; IBU, Competition Formats |

**The range.** `pipeline/biathlon_range.py` tried every named park and playfield within 150 m of a run for
the flattest 64 × 24 m with no building, water or tree in it, on the engine's heights (3x relief). Flatness
alone doesn't decide it: a loop needs room round the range.

| Park | Height spread | Tilt | Beside | Why or why not |
|---|---|---|---|---|
| Seattle Center | 0.16 m | 0.03° | Queen Anne to the Needle, 73 m | The flattest, but paved grounds among the landmark models |
| Pier 62 | 0.20 m | 0.12° | Pike Street to the piers, 91 m | 0.4 ha on the water: no room for a loop |
| Alki Playground | 0.41 m | 0.17° | Admiral to Alki Beach, 67 m | 1.5 ha between buildings, at the shore: no climb |
| Montlake Playfield | 0.42 m | 0.38° | Capitol Hill fall line, 239 m | Not next to a run |
| **Hiawatha Playfield** | 0.62 m | 1.33° | West Seattle fall line, 63 m | 5.2 ha, open, with a climb |
| Gas Works Park | 1.27 m | 1.31° | Phinney Ridge to Gas Works, 86 m | 8.1 ha, but a footprint with room for the oval spreads 16 m, across the Great Mound's flanks |

**Hiawatha Playfield it is:** about 250 × 220 m of open grass on the West Seattle ridge, with the West
Seattle fall line along its west edge and its ground falling about 13 m to the north, so the loop has a
real climb. On the mat's line the ground changes 0.3 m in 50 m, the nearest trunk is 10.5 m off, and the
test's rays from the muzzle reach all five targets, prone and standing, without meeting anything. The climb
is the loop's west side, the last thing before the mat, so the rider arrives blowing.

**The heart.** It rises towards what the rider is doing and falls towards rest. Effort is read from the
rider, whose physics are untouched: skating, height gained and speed.

| Figure | Value | Source |
|---|---|---|
| Arrival on the mat | 85–87 % of maximum (the autopilot: 167 bpm, 88 %) | Hoffmann and Street 1992 |
| Lowest on the mat | 61–73 % of maximum | Hoffmann and Street 1992 |
| Time on the mat | 27.9 s | top 10 men, 2017 World Championships, Laaksonen et al. 2018 |
| Recovery time constant | 72.9 s, from 86 % to 67 % in that 27.9 s, towards 50 bpm | derived from the three above |
| Rise time constant, 50 and 190 bpm | 30 s, rest and maximum | game values, not measured |

**The sway.** The sight wanders on three sines per axis, two slow and one at the pulse, whose size goes
with the heart rate: up 50 % at 90 % of maximum standing, which is what physical load can do to the hold
(Laaksonen et al. 2018). Prone they report minimal effects; 25 % there is a game value, so that the heart
counts there too. Holding the breath halves the sway for up to 6 s, then costs 2 s at 1.5 times it: game
values, since the sources say only that reduced ventilation helps. Each bout starts breathing freely: a breath held,
or a gasp, at one mat's last shot is over by the next. Fired blind on the target's centre, one
shot in the circle by heart rate (`test_biathlon.gd`):

| Heart rate | Prone, held | Prone, free | Standing, held | Standing, free |
|---|---|---|---|---|
| 50 % of maximum, 95 bpm | 93 % | 43 % | 97 % | 49 % |
| 67 %, 127 bpm | 89 % | 39 % | 91 % | 41 % |
| 86 %, 163 bpm | 85 % | 35 % | 85 % | 34 % |

The sway's sizes are set so that a held breath at 67 % gives about 9 in 10 blind. Championship medalists hit
over 95 % (Laaksonen et al. 2018); a player gets there by waiting for the sight picture.

**Medals** go by time, from what the autopilot does: clean in about 380 s, 25 s for each penalty lap. Gold
is 395 s, silver 430 s and bronze 480 s, game values. The career file keeps the best time.

**The race keeps its own order** (`Biathlon.Race`, I7). Stopping on the mat, each shot, the bout's end, the laps done,
the next loop and the finish are its steps, each taken only from the phase before it, and `biathlon_ride.gd` calls them and
writes none of its fields. The ride is on the mat (its `SHOOT` state) exactly while the race is: `test_biathlon.gd`
checks that on every frame of its races. Every fall counts as it happens, and the result names them, as in
"prone 3/5, standing 4/5, 3 penalty laps, no falls". Before, the falls were read off the rider's own list at the mat,
the next loop, the finish and a reset off the line, and R or being put back onto the penalty loop, which clear that
list, lost those before them; nothing showed the count.

Known limits:

- **The loops are short.** 707 m against the sprint's 2.5 or 3.3 km, so that a run takes about 7 minutes.
  The loop stays on the playfield and the edges of its streets.
- **One firing point.** Real ranges have 30 lanes, prone on the right and standing on the left (ECR 3.4.2.2),
  entered from the left and left from the right (ECR 3.4.2.3). Here one mat serves both, and both lines
  start and end on it.
- **Target spacing is a game value,** 0.33 m between centres: the IBU's Annex A wasn't read for it.
- **No wind, no bullet drop or flight time, no reloading.** A shot is a straight line and counts when its
  centre is in the circle, ignoring the width of a .22's bullet. Five shots, and no spares as a relay has.
- **The recovery figure is a racing one.** Biathletes slow as they reach the range, so the fall from
  arrival to the lowest rate may overstate recovery from a dead stop. The figures also come from different
  studies, and the review disagrees with itself on whether prone or standing sits lower, so one constant
  serves both.
- **No opponents.** It is a run against the clock until X1.
- **Medal limits are the skis'.** They come from the autopilot on skis; the board is slower on the loop (`test_biathlon.gd` prints its time).
- **Nobody has seen it.** The range and rifle models and the view down the sights are built in code and need a
  display: start the event, ride to the mat (P lets the autopilot do it), and look at the rifle on the back,
  the prone pose and the targets through the sights.

Sources: IBU Event and Competition Rules 2026, chapters 1 and 3,
https://assets.ctfassets.net/cz0vl36hcq0x/7mkQn1kQTB7VzlUZHAcuec/c8897efcf14ccded0f82af3513c6e5ef/ECR_Rules_2026_cap03.pdf;
IBU, Rules Overview, https://www.biathlonworld.com/discover-biathlon/how-it-works/rules-overview, and
Competition Formats, https://www.biathlonworld.com/discover-biathlon/how-it-works/competition-formats;
Hoffmann, M. D. and Street, G. M. (1992), Characterization of the heart rate response during biathlon,
*Int J Sports Med* 13(5):390–394, https://doi.org/10.1055/s-2007-1021286 (abstract);
Laaksonen, M. S., Finkenzeller, T., Holmberg, H.-C. and Sattlecker, G. (2018), The influence of
physiobiomechanical parameters, technical aspects of shooting, and psychophysiological factors on biathlon
performance: a review, *J Sport Health Sci* 7(4):394–404, https://doi.org/10.1016/j.jshs.2018.09.003.

### Zombie survival

The West Seattle zombie survival (`game/events.json`, `scripts/survival.gd`) is the owner's "Vampire
Survivors style spawning of zombies to shoot. Freeride/run through courses during. Megabonk style." Zombies
come in growing waves, the guns fire on their own, and your job is the riding: choose a line, keep your
speed, freeride or take a course. It starts at a gate on Hiawatha Playfield, on the biathlon's mat, with a
10:00 clock. At 0:00 the Final Swarm starts and speeds up until it kills you. The result is the time
survived and the kills, kept in the career file.

**What it borrows.** The numbers here are game values: guides are the source, they disagree in places, and
nobody has checked them against the games.

| Here | Borrowed from | Source |
|---|---|---|
| Weapons fire on their own; slots fill from level-ups, then level-ups upgrade what is held | Vampire Survivors holds "up to six unique weapons and six unique passive items from level-ups"; here 4 and 4 | game.guide |
| A 10:00 timer, then a swarm that gains until it kills you | Megabonk's Final Swarm "begins after the run timer expires", with "exponential spawn rate scaling" and stats that outpace a build. Guides disagree on the trigger: one says the timer, another the final boss | RogueRanker; DTGRE |
| Gold for 2:00 inside the swarm, silver for the 10:00 timer, bronze for 6:00 on the clock | Megabonk's "Survive the Final Swarm for 2 minutes" and "for 6 minutes". The task's bronze is 6:00 of the run, not of the swarm | RogueRanker, Bob and Soul Harvester |
| Level 7 to 9 at 5:00 and 12 to 20 at 10:00, under the autopilot on 4 seeds | A guide's pace of level 10 at 5:00 and 20 at 10:00. The curve is linear: 5 + 15 (L - 1) XP from level L, fitted to that | KeenGamer |
| One wave a minute, spawned out of sight | Vampire Survivors, from the task. The searches for this work found no source for it, nor for its 30:00 clock | none |
| Avalauncher | A real avalanche-control gun, a compressed-gas launcher. It throws its charge far beyond this game's 70 m | Avalanche Center glossary; Austin Powder; Alaska Railroad history |

**The zombies.** They stand on the terrain's heights, which is how they come to be on the hill behind you.

| Kind | From | m/s | Health at 0:00 | Touching, per s | XP |
|---|---|---|---|---|---|
| Walker | 0:00 | 2.5, a brisk walk | 10 | 2.5 | 1 |
| Runner | 3:00, 25 % of spawns rising to 75 % | 5 | 14 | 4 | 2 |
| Sprinter | the swarm, 70 % of spawns | 8, over skate_max's 6, and 0.03 more each second | 12 | 6 | 3 |
| Elite | 3:00, 6:00 and 9:00, one each, and it drops a chest | 3.5 | 120 | 10 | 20 |

A zombie's health grows by its starting health every 5:00. In the swarm touching costs 1.5 times more every
15 s and the spawn rate gains its starting 30 a second every 20 s. The waves are 15, 47, 79 ... 271 alive,
then the cap of 300. They spawn on a ring 40 to 70 m out: even at rest, and 93 % ahead of you at 20 m/s,
since a pure ring lets a rider at that speed outrun them all. A spawn on water, on a roof or off the map is
tried again, and past 120 m behind you a zombie goes back on the ring. Touching costs health by the second,
up to 8 bodies at once, and above 15 m/s you bowl a walker over for a kill. Stopped in a full surround of
runners you lose 32 health a second, so a 3 s stop for the shuttle can cost nearly all of 100: it needs
clearing first.

**The rider is left alone.** `survival.gd` takes the rider's position and speed as plain values and holds no
reference to it, and no zombie is a body: contact is an overlap test. Upgrades go to the run's own table:
damage, fire rate, projectiles, pickup radius and max health, the last raising both health and its maximum,
20 a level. Speed, friction and grip are not on the list (`docs/GAME_LOOP.md`), and upgrades last one run.
What moves the rider is what moves it in any event: the shuttle's drop, the put-back, and the brake once it
is dead or stopping for the shuttle under the autopilot. A put-back costs 10 health, and one that takes the last
of it ends the run there, before a med kit or a chest in the next frame could undo it. A level-up slows time to 30 % until you choose, or
picks the first after 5 s of real time, because a pause would break a jump in flight. That changes the
rider's step, as any time scale does, and no value on it. One choice a frame: two of the keys pressed together take the first's
choice from the offer on the screen, and the other is ignored, where it used to take a choice from the next offer, which nobody
had seen (task I6).

**The guns.** Four slots of these, levels 1 to 5, and four slots of the passives, five of them on offer.

| Weapon | Does | Level 1 |
|---|---|---|
| Biathlon rifle (start) | the nearest in range with a clear line; levels add pierce and rate | 10 damage, 0.8 s, 50 m |
| Sniper rifle | the toughest in range with a clear line, through all in that line | 50 damage, 3 s, 110 m, 8 pierced |
| Avalauncher | a shell lobbed over anything at the thickest 4 m cell from 12 to 70 m, landing after 1.2 s | 25 damage, 3 s, 5 m blast |
| Rooster tail | a cone of snow behind you, on the snow above 5 m/s, its reach 6 m + 0.4 s x speed | 18 per s at 20 m/s, 40 % of that on a straight line and 200 % in a full carve |

**The heart still matters.** B1's standing sway is 40 to 63 mm rms at 50 m, about 1 mrad, which never misses
a 0.5 m wide zombie. The rifles scale it up by 6.3 and by a further 30 % at maximum heart rate. Both are game
values, set from this table (`test_survival.gd -- table`; the gate rides the two 30 m cells it checks), because the sway's own 1.6 times from rest to maximum can't
span 90 % to 60 % alone. A hard push spoils the shot:

| Heart rate, bpm | 10 m | 20 m | 30 m | 50 m | 70 m |
|---|---|---|---|---|---|
| 50, at rest | 100 % | 100 % | 90 % | 67 % | 48 % |
| 95 | 100 % | 95 % | 78 % | 50 % | 34 % |
| 127 | 100 % | 88 % | 70 % | 42 % | 28 % |
| 163 | 100 % | 81 % | 60 % | 35 % | 21 % |
| 190, maximum | 100 % | 76 % | 60 % | 36 % | 23 % |

**The courses stay live.** All 21 on the map do, with a START banner, poles at each 100 m checkpoint, and a
FINISH and SHUTTLE at the end. A start banner starts a course with no count, each checkpoint pays 4 XP, and
the finish pays a chest: 20 health and a free choice. Leave the line whenever you like, for no reset, and
pick it up at a later checkpoint; the ones skipped don't pay. The gate's line counts as started. Clean tricks
pay 5 XP each, and hard landings and stumbles half. Each kill drops its XP as a gem that comes to you from within 15 m, and
1 kill in 50 drops a med kit of 15 health. **The way back up:** gravity ends every line at the bottom and
pushing tops out at 6 m/s, so stop for 3 s in a finish's marker and a shuttle drops you at the next start in
the event's list (West Seattle fall line, Admiral to Alki Beach, High Point to the Fauntleroy ferry, Admiral
Way cross; off the list, its first). The clock runs, and the zombies round you are left behind. The HUD names
the nearest start and points at it.

| Autopilot, seed 13, since I20 (2026-12-21) | Skis | Snowboard |
|---|---|---|
| Survived | 11:20.6 | 11:02.9 |
| Kills (bowled over) | 4,086 (27) | 1,980 (17) |
| Level at 5:00, at 10:00, at the end | 7, 16, 26 | 7, 12, 14 |
| Courses finished, shuttle drops, chests | 3, 2, 6 | 3, 2, 5 |
| Medal | Silver | Silver |

I20's plan rides every course at other speeds: on `main` at 0620d1f (2026-12-18) seed 13 survived 11:17.6 on skis (4,162
kills, levels 9, 18 and 25, 5 chests) and 11:33.6 on the board (3,593 kills, levels 8, 16 and 25, 6 chests), silver both.

I25's stop for the snowskate (below) moves none of it. When I24 wrote this table, on 2026-12-15, seed 13 survived 11:30.2 on
skis (3,043 kills, levels 7, 15 and 24, 6 chests) and 11:30.9 on the board (4,305 kills, levels 8, 18 and 27, 6 chests); the
merges since moved it.
That is on the city's ground since R7, under I21, which reads no turn past a line's end, and I24's stop for a shuttle
(below). Just before I24, seed 13 survived 11:33.6 on skis (2,803 kills, levels 8, 14 and 22, 5 chests) and 11:33.8 on
the board (4,637 kills, levels 8, 20 and 31, 6 chests). Of the two stops this run makes, at the ends of the fall line
and Admiral to Alki Beach, the probe below finds I24 moving only the first, 4 m further up; the rest follows from
that. Just before I21, on the same ground, seed 13 survived 11:23.0 on skis (3,541 kills, levels 7, 16 and 24, 6
chests) and 11:35.8 on the board (3,798 kills, levels 8, 18 and 28, 6 chests), silver both. When F2's gate first wrote this table, on 2026-11-09, it survived
12:05.1 on skis, for gold (4,466 kills, level 27), and 11:26.0 on the board (2,166 kills, level 20). On a checkout whose
city scene predates F3, I21 moved it from 11:56.5 to 11:18.6 on skis (2,528 kills, level 20, 4 chests) and from 11:37.4
to 11:26.9 on the board (4,554 kills, level 30), silver throughout.

**The autopilot's stop for a shuttle** (task I24). Under the autopilot the rider brakes for a shuttle once the line has
its stopping distance and 4 m left (`survival_ride.gd`'s `stop_m()`), and the marker takes it within 12 m of the end.
The distance is reckoned down the pitch from the rider to the line's end. Along the slope the brake and the glide
take g (μ cos θ − sin θ) off, as `Autopilot.carry_back()` has it, with μ = 0.685 on skis and on the board, and the
air takes k v² as the rider meets it standing, k = ½ ρ CdA / m = 0.0039 per m (`Rider._drag()`: 1.25 kg/m³, 0.5 m²,
80 kg), so the stop is ln(1 + k v² / a) / 2k. From 23 m/s that is 34 m on flat snow and 74 m down 23°, where the
reckoning before I24, for flat snow and without the air, gave 39 m on both. Where the pitch from the rider to the end
is steeper than the brake holds, atan μ (34° on skis and the board, 21° on the snowskate), no braking straight down it
stands the rider in the marker, and the stop goes down in check turns (below). Skis and the board meet no such
pitch in the city: from any point of the 21 lines to its end the steepest is 28.7°, 184 m up the Interlaken ravine.
A stop that stands the rider outside the marker lets it ride on, and outside is measured as the marker measures it,
straight to the end. It was measured along the line until I24's review found the new reckoning's stop at the ravine
standing 12.2 m along the line and 8.6 m from the end, let go and stopping again, 36.5 s from 300 m to the shuttle on
skis and on the board. Now that takes 33.0 s on skis and 32.9 s on the board, where it took 35.9 and 33.6 s before
I24. A probe rode each course on the shuttle list under the autopilot from 300 m before its end, seed 9, on skis and
the board:

| Shuttle list, skis / board | Before I24: brakes, first stands, shuttle after | I24 |
|---|---|---|
| West Seattle fall line, 21 to 25° over its last 7 m | 5.5 m out at 6.1 m/s; 0.5 / 0.6 m short of the end; 42.6 / 43.4 s | 7.0 / 7.1 m out at 6.0 m/s; 4.5 / 4.6 m short; 41.4 / 42.1 s |
| Admiral to Alki Beach, level at its end | 4.8 m out at 6 m/s; 3.0 m short; 53.1 / 53.2 s | the same, to 0.1 m and 0.1 s |
| High Point to the Fauntleroy ferry, level at its end | 6.5 m out at 6 m/s; 4.0 m short; 53.3 / 53.6 s | the same |
| Admiral Way cross, 23° for its last 120 m and on past the end | 47.5 / 45.3 m out at 24.4 / 23.8 m/s; 31.4 / 30.6 m past the end; 59.5 / 59.3 s | 72.5 / 70.5 m out at 21.8 / 21.3 m/s; 6.8 / 6.9 m short; 28.8 / 29.2 s |

Before I24 the cross's stop stood 31 m down the slope past its end, and the autopilot climbed back to the marker at
about 1 m/s. Before I21 the turn it read past the end slowed it from 55 m out, and it stood 21.5 m past. On the cross
it now stands 7 m short, 3 m more than it aims at.

**The snowskate's stop, in check turns** (task I25). The snowskate's brake, μ 0.385 with the glide, takes
g (μ cos θ − sin θ) off like the others', and pointed straight down the cross's 23° that is −0.36 m/s²: before I25, with
its brake on, it ran the last 50 m and 57 m past the end from 20.8 down to 13.2 m/s, most of that the air's doing. What held
it at a crawl in I24's rides was the angle of its plank. Braking lets the edges go, the bumps turn the plank off the fall
line, and the pull along it falls with the cosine of that turn while the brake's friction doesn't: 45° round, the brake
takes 0.8 m/s² off down the same 23°, and 60° round 1.6, with the skid's own friction (`mu_skid`) on top.

So the stop turns the plank on purpose. It takes over at `stop_m()`'s distance as before, or, where `stop_m()` finds no
stop, as soon as the rider is faster than 5 m/s. Where the straight brake leaves less than 0.6 m/s² (17.8° on the snowskate)
it goes down in check turns. The autopilot steers on down the line, and the stop brakes it above 5 m/s, less from 25 m out
and none past the end, until it is a fifth slower. Where the line itself is that steep, the brake steers for 60° off the
line, back towards it, and crossing the line turns it the other way, so it swings 1 to 2 m either side. Without those turns
it ran 57 to 61 m past the end from 120, 300 and 1,300 m out.

The 5 m/s is for the cross's bend, 125 m before the end. The autopilot brings the snowskate to it at 9 to 10 m/s, where its
edges can't hold the turn (task I23), and it slid 10 to 18 m off the line before any stop began. A probe rode the cross on
the snowskate under the autopilot from 26 distances, 120 to 1,300 m before its end, seed 9:

| Snowskate at the cross, from | I24: farthest past the end, shuttle after | I25: first stands, shuttle after |
|---|---|---|
| 120 m | 60.6 m, 75.8 s | 3.8 m short, 34.3 s |
| 300 m | 62.7 m, 96.3 s | 3.3 m short, 57.2 s |
| 1,300 m | 60.1 m, 250.6 s | 5.3 m short, 179.2 s |

From all 26 it first stands 3.4 to 5.4 m from the end, with one stop and no falls, and held to 4, 6 or 7 m/s in place of 5 it
does too, 3.1 to 5.3 m from it.

Handed to the autopilot at speed on the steep part, it can't always stand by the end. The ride review pressed P at 5 to
21 m/s, 10 to 150 m before the end, on 30 rides. Before I25 the rider ran 60 m or more past the end on 27 of them and had no
shuttle in 300 s on two. Now it has a shuttle on all 30, sooner than before by 5 s or more on 24, and no more than that apart on four.
Two are slower, 112 and 119 s against 72 and 74 s: taken over at 21.0 m/s 20 m before the end and at 17.5 m/s 10 m
before it, they run 70 to 73 m past.

The same probe rode all 21 courses from 300 and 120 m out on every profile the picker has, before and after. On skis, the
snowboard and the splitboard all 126 rides are the same to the last digit it prints. On the snowskate only the cross and
the Interlaken ravine differ, the two lines with a pitch past 21° to their end.

**The cost.** With 300 alive, every weapon and passive at its last level and on the real map, the simulation
takes 0.24 ms a tick on average at rest and 1.0 ms at the 99th percentile, and 0.17 and 0.71 ms riding at 15
m/s, against a budget of 2 ms of the 16.7 ms at 60 fps, headless. The check holds the average and the 99th
percentile to the budget, on a busy machine too (below). The worst single tick in 1,200 at rest was 1.7 to
1.9 ms in quiet runs. The zombies are packed arrays, a 4 m spatial hash
and one `MultiMeshInstance3D`, with no node per zombie, and each one casts a ray ahead every 0.5 s, about 10 a
tick at the cap. The average leaves room for more than 300; drawing them hasn't been timed, so the cap stays
until it has.

**Timing it on a busy machine (G5).** The check times a tick by the wall clock, and a busy machine stretches
it. Beside 24 busy processes on this Mac's 12 cores, a tenth of one run's ticks took 2 to 200 times as long, and
its 99th percentile read 10 to 26 ms against 1.0 ms. Gates failed on that alone, from 2.4 ms at a load of 21 to
58.5 ms. So the check times the same run three times over, one pass after another from the same seed and setup,
each pass on a map object of its own, and keeps each tick's least time of the three. To push a tick up, a busy
stretch would have to land on it in all three passes, a third of a second apart; a cost that belongs to the tick
lands on it in every pass, so the least keeps it. That least time is held to 2 ms as it reads, on average and at
the 99th percentile, with no scale. Last, the check puts 90 of the run's own hash builds inside each timed tick,
3 ms of work on this Mac quiet, and that run must fail. `-- budget` runs the budget alone, in about 25 s
(the gate's `survival_budget` step; without it the test leaves the budget out), and
`-- budget probe=45/1,90/10` adds the verdict on other slowdowns: 45 more hash builds on every tick, 90 on every
10th.

| At rest, 1,200 ticks, the least of three passes | Load average | One pass, 99th pct. | Average, 99th pct. | 3 ms on every tick | 1.5 ms on every tick | 3 ms on every 3rd, 10th, 100th tick |
|---|---|---|---|---|---|---|
| Quiet, six runs, three each side of merging #84 to #87 | 4.0 to 6.0 | 1.03 to 1.48 ms | 0.24 to 0.35, 1.02 to 1.48 ms: pass | 4.00 to 5.89 ms: fail | 2.56 to 3.74 ms: fail | 3.99 to 5.78, 3.31 to 4.77, 3.21 to 4.64 ms: fail |
| Beside 24 busy processes and other work, three runs, before the merge | 24 to 137 | 11 to 17 ms | 0.27 to 0.29, 1.11 to 1.66 ms: pass | 18 to 21 ms: fail | 6.3 to 12 ms: fail | 15 to 16, 6.8 to 9.9, 3.38 to 3.42 ms: fail |

The figures are 99th percentiles. The loaded runs had the load average climb past what the 24 processes make
alone (34 to 55 the day before): other work on the machine, not identified, took it to 137. The first quiet run
read every tick about 1.4 times slow, 0.35 ms on average where the others read 0.24: a slow spell over the whole
run, which three passes can't take out, and it still passed. In this branch's gate, after merging main, the tick
read 0.25 and 1.04 ms.

What it tried and dropped. Scaling by a reference workload timed after each tick, as the task sketched. By the
reference's 99th percentile the scale fell to 0.01 under load, and a tick 1.5 ms slower read 0.24 ms. Tick by
tick, against the reference's quiet time, it held under load, but the review of #88 made the reference 1.5 times
slower, as a change to Godot, Terrain3D or the colliders round the playfield could, or a slower machine: then 1.5
ms more on every tick read 1.80 ms (2.76 unscaled) and the step passed. In no recorded run did the scale decide a
result, so it went. Medians drop the slow ticks the 99th percentile is there for: a tick 1.5 ms slower read 1.70
ms at the median. Three runs in lockstep, a tick's three copies a millisecond apart: one busy stretch covered all
three in a fifth of the ticks, and left the 99th percentile at 1.8 to 2.0 ms where passes a third of a second
apart leave it at 1.1. The gate gives survival 900 s. It took 194 s alone, 621 s beside 24 busy processes
(with the scale it replaced) and 668 s beside those and the other work at a load of 130 to 149, so 900 s has a
third again over the slowest; it ran past the old 600 s at loads of 77 and 83 (#63, #68), and a script that
hangs is reported in 15 minutes.

To time it on a display, `$G --path game --script res://tools/bench.gd -- --zombies 300 --presets high`.

Known limits:

- **Nobody has played it.** The figures, the HUD, the keys, whether the first minute reads, whether the waves
  press you and whether speed feels like the escape all need a person (task Z1), and the balance above comes
  from the autopilot alone. The slow time at a level-up is the first thing a playtest may change.
- **The Sound's level is still read from the map.** Since task O1 the Sound's collider reaches the whole map
  (Playing), and a rider sunk off Alki goes back by its own `sunk`, as anywhere. `Survival.sound_y` stays because
  the map overlay draws water from the ground's heights alone, the heli turns down ground under the level without
  a ray, a zombie's leg reads the ground along it (a ray over a narrow dip passes over the water), and a spawn
  under the level is water without a ray.
- **A checkpoint on a shared line pays twice.** Admiral Way cross is the start of Admiral to Alki Beach, so
  each 100 m there pays both, and each of their finishes a chest. The two are separate courses, so it stands.
- **Zombies are simple.** They walk at you, along a wall the same way round when one stops them, and stop
  beside it when that is blocked as well. They keep to ground 0.15 m over the Sound, so they stop short of a
  rider on the water's edge. They stay on the ground, so a rider on a deck or a roof is out of reach and only
  the guns count.
- **Grinds and wall rides pay no XP.** They reached the game after this event, and only a landing's tricks pay.
  The rooster tail stops on a rail or a wall, because the rider isn't on the snow there.
- **The autopilot stopped short on one course.** At the Admiral Way cross's steep finish it stopped for about 7 s among
  the zombies before it rode on (F2), and later ran 31 m past the end (I21); since I24 it stands 7 m short of the end,
  in the marker (The autopilot's stop for a shuttle, above). It stalled 137 m from the end of the High Point fall
  line, in a timed run too (`Autopilot._stuck` never fires at 0.5 to 0.6 m/s), so it never reached that shuttle. Task
  F2 laid the fall lines on the engine's ground and ended that one at the foot of the hump it stalled on (The fall
  lines, ridden), and the ride test now rides it to its finish on skis and on the board. It still isn't on the
  shuttle list.
- **The snowskate doesn't get down the Interlaken ravine** (task I25). Its line falls 21 to 29° to the end from 470 m out,
  between trees, and under the autopilot the snowskate falls there and is often caught beside the line, with the stop in
  check turns as without: from 12 distances, 60 to 600 m before the end, its shuttle came once in 300 s, and twice
  before I25. Skis and the board get their shuttle there. The ravine isn't on the shuttle list.
- **A shot's line isn't stopped behind its target.** The rifles check the line to the target, and what they
  pierce beyond that may be behind a wall.
- **The balance comes from a sweep of the autopilot, not from play.** On seeds 1, 2, 3 and 13 on both riders
  it dies between 11:15 and 11:46, all silver, so gold takes 14 s or more past its best (that sweep came before F1
  moved High Point's start and S8's spots; on `main` at 35291f0 seed 13 reached 11:31.1 on skis and 11:41.1 on the board,
  where this table had 11:38.2 and 11:08.8, and since F2 laid the fall lines anew, with the survival keeping every course
  live, it reaches 12:05.1 on skis, gold, and 11:25.8 on the board, each the same twice; with T6's contact order merged,
  the board's is 11:26.0; on R7's ground it reached 11:23.0 and 11:35.8, under I21 11:33.6 and 11:33.8, and since
  I24 it reached 11:30.2 and 11:30.9, silver both, and since I20 it reaches 11:20.6 and 11:02.9, silver both, the table
  above). Read each minute, its health before 10:00 never fell under 50 until I20, and since then seed 13's is down to 32 at
  8:00 on skis and 31 at 9:00 on the board, so the waves may press too little before the swarm. It rides one line and takes each level-up's first choice. The
  touching and swarm figures above were set by that sweep. With touching at twice these, 3 of 4 seeds on skis died
  at about 7:15, at the Alki shuttle's stop. With the swarm's power rising every 25 s, all 8 passed the 12:00 gold.
- **Trace equality leaves slow time out.** `test_survival.gd` compares a ride among zombies with level-ups
  taken at once, because slow time changes the step by design.
- **What the budget catches.** On a quiet machine 1 ms more work in every tick (30 hash builds) reads 1.95 to
  2.05 ms at the 99th percentile, at the budget, and 1.5 ms more fails it, at 2.56 to 3.74 ms. A busy machine
  reads a slower tick as slower still: a 1.3 ms tick is caught in all three passes more often than today's
  0.25 ms one, and 1.5 ms more read 6.3 to 12 ms. So near the budget a busy machine can fail a tick that a quiet
  one passes, and no run has passed under load a tick that failed quiet. 3 ms on 12 ticks of the 1,200 (every
  100th) fails; on 10 (every 120th, in the review of #88) it is under 1 % and passes, as one pass alone always did.
- **The budget is 2 ms of the machine that runs it.** Three passes take out short busy stretches, not a whole
  run on a slow core: one quiet run here read every tick 1.4 times slow. The Windows desktop's tick read 1.47 ms
  at the 99th percentile quiet, against 1.0 here, and a machine half this one's speed would fail today's tick.
- **Far past twice the cores, load can still fail it.** Beside 24 busy processes a tenth of one pass's ticks
  were hit, so about one tick in a thousand is hit in all three; the 99th percentile is the 12th slowest of
  1,200. Beside those and other work, at loads up to 137, the least of three read up to 1.66 ms at rest, 17 %
  under the budget; heavier load is untested.
- **It costs about 14 s quiet** (three passes at two speeds and the slowed one; the city's rules took 25.3 s in
  this branch's gate against about 11 s before it), and about a minute beside 24 busy processes.

Sources: game.guide, Vampire Survivors weapon guide, https://www.game.guide/vampire-survivors-weapon-guide;
RogueRanker, Megabonk Bob, https://rogueranker.com/megabonk-bob/, and Soul Harvester,
https://rogueranker.com/?p=1332; DTGRE, Megabonk endgame guide,
https://www.dtgre.com/2025/10/megabonk-endgame-guide-final-swarm-leaderboard-tips.html; KeenGamer, Corrupted
Sword guide (German),
https://www.keengamer.com/de/artikel/international-de/anleitungen-de/wie-man-das-verdorbene-schwert-in-megabonk-freischaltet-schnellste-methode-bester-build/;
Avalanche Center glossary, http://www.avalanche-center.org/Education/glossary/avalauncher.php; Austin Powder,
Imperial Avalancher, https://austinpowder.com/wp-content/uploads/2026/04/Imperial-Avalancher.pdf; Alaska
Railroad history, https://m.alaskarails.org/pix2/mow/aiadw/Avalauncher.html.

### Free-ride and cross-country

Free-ride is the owner's "cross country skiing / pushing off course", and the hub of the loop
(`docs/GAME_LOOP.md`): a map with no course and no line to keep to, on Seattle and on each ski area. **Free-ride:
pick a start on the map**, at the top of the menu, opens the map. Click where to start, or steer its cursor and
press Enter or A. A pick within 16 px of a mark takes the mark, so a run start or a bus stop is easy to hit, and a
pick on water or a roof lands on the nearest street or piste. `scripts/free_ride.gd` holds what needs no game mode,
`scripts/map_overlay.gd` draws the map, and `ride.gd` runs the mode.

| You | What happens |
|---|---|
| Ride anywhere | Nothing. No line means no reset for leaving one |
| Go 30 m under the ground or off the map's edge | Back on the nearest street or piste at once |
| Sink, or on foot wade in over the knees (0.5 m of water over the soles), for 2 s | The same |
| Press R | The same, if you're stuck somewhere |
| Ride within 8 m of an event's gate, and 8 m of its height (a race has none: it starts from the picker, at its run's start) | The event starts. Esc pauses it; leaving it goes on riding from where you are; a gate counts again once you're 30 m away. Being put back within 30 m of one (a run's start is often both), or taking the keys back from the autopilot there, doesn't start it until you've been 30 m away, as starting a free-ride beside one doesn't |
| Press B within 15 m of a bus stop, on the plank or on foot | The bus, and the ride goes on from the stop at the other end. The ride stands still while the map loads; one that doesn't load lets Enter or Esc send the bus away, and the ride goes on where it was. Not in an event, one ridden into at its gate included (Buses, below) |
| Press G (the pad's Back) | The map, over the ride, which doesn't stop |
| Press H (the pad's D-pad left) | The heli (Phone a heli, below) |
| Press P | The autopilot wanders: a random way for 3 to 12 s, then another within a quarter turn, and back the way it came when stuck. It doesn't start events |

**Pushing on the flat.** In a free-ride, holding W on skis tops out at 6.8 m/s (`xc_skate_max` in `riders/ski.tres`).
That is what ten tier 3 men held over 282 m of a flat section (S9, lap 2: 6.8 ± 0.5 m/s) in a FIS-sanctioned
freestyle distance race of 14.7 km, measured by GNSS; the nine women in the same study held 6.4 ± 0.6 (Staunton et
al. 2022, Tables 2 and 4). The old estimate of 6 m/s is 11.8 % under the men's figure. Skating and poling are one
push here, with no gears. On the rider's own numbers, 6.8 m/s tucked takes 34 N against friction and drag: 230 W,
which nothing limits. The snowboard stays at 6 m/s and the snowskate at 3.9, as neither has a cross-country figure,
so a free-ride changes nothing for them.

**Why only in a free-ride.** The first try raised `skate_max` itself, and the city and every ski area were ridden
on skis that way. Most runs still passed, but Crystal's Northway Bowl strayed 12.7 m off its line against
`test_runs.gd`'s limit of 12 (8.0 m at 6 m/s), and no baseline may be lowered. It also moved what others are
measured against: the city's 13 runs took 2,717 s against 2,919, 7 % faster, with High Point to the Fauntleroy ferry
at 574.6 s against 623.8 s and the Admiral Way cross at 107.5 s against 112.5 s. So `skate_max` stays 6 m/s, and a
free-ride pushes on a copy of the profile at the cross-country pace (`FreeRide.cross_country`). Timed runs, events and
the autopilot's plan read the same numbers as before, and `rider.gd` is unchanged. Whether the push should rise
everywhere is the owner's call, since it would mean re-riding that run's line and every measured time.

**The heart.** B1's heart (`Biathlon.Heart`, `Biathlon.effort`) runs through the ride, shown under the speed and as
the bar at the foot of the screen. Pushing 60 s on the flat takes it from 70 to 156 bpm, a little over the 153 its
constants give because the street's small rises count as climbing, and 60 s at rest takes it from 155 to 96, as
they give. It changes nothing about the push: a rider doesn't tire.

**The map.** North up, the ground from Terrain3D with the water under the Sound's height, lit from the northwest.
The streets are dots, the runs' lines blue, the hand-picked runs and event courses red. Over those go you in pink,
run starts in green, bus stops in blue and event gates in gold, the larger named. Seattle's picture is 682 by 1024
pixels at 30 m each, and baking it took 1.2 s on the shared machine the gate runs on, once, when free-ride first
starts or its map first opens. A ski area's map is drawn as a trail map, and every map has a column on its left with a
find box, a compass and the key (The ski areas' maps and the compass, below). `MapOverlay.pick(done, cancelled, prompt)` asks for a place and hands back `{x, z, mark}`,
which the heli takes too. `Places.marks` is the seam for anything else a map should show.

**Names on the map** (task U4). The map names the hand-picked runs, the event courses and gates, the bus stops and a ski
area's lifts (since U8 every lift on the ski area's own map, the highest on the whole of it), 14 px in the theme's default font with a 4 px black outline, whenever it is open to look at (G);
picking on it shows only the name under the cursor. Each name used to go 11, 5 px from its mark whatever was there, and
#72's first render on a display (1920 × 1080, `main` at e321134) showed them printed over each other: on Seattle 32
overlapping pairs, and Admiral Way's cross, Kinnear Park's slopestyle and Lumen Field's big air each named twice, since an
event's gate carries its course's name, at the course's start for the first two. `MapOverlay.labels()` now places them,
and the map draws what it returns:

- One label to a place. Named marks within 10 px of each other (a gate's diamond reaches 9) share a label that lists
  them a line each, and no name is listed twice. Seattle's 22 named marks make 16 labels: Admiral Way's cross with
  Admiral to Alki Beach, Kinnear Park's slopestyle with Kinnear Park to Elliott Avenue, the Hiawatha biathlon with the
  West Seattle survival (whose gates are 1 px apart on the map), and Lumen Field's big air once for its gate and its
  in-run's top. `Places` keeps every mark, so the heli and the menu's pick are as they were.
- Eight places round its marks, the candidate set of Christensen, Marks and Shieber (1995), right first, where Imhof
  (1975) puts a point's name; then the same eight 16 px further out, on a leader line to the mark. A place has to lie
  inside the map, keep 6 px from every other mark's symbol (all but an unnamed run's 2.5 px start), so that the nearest
  mark to a name is its own, and clear the labels and leaders placed before it.
- A fixed order: the events, then the buses, the runs and the lifts' tops, as `Places` lists them. Each label takes the
  first of its places that leaves every label after it at least one, and if some are still left out the labels go again
  with those first, and the go that leaves the fewest out stands. Nothing is random, so a map always draws the same.

At 1920 × 1080 every name is placed on every map: two of Seattle's 16 labels hang on 18 px leaders (Queen Anne to the
Needle, and the bus to Mt. Baker and Stevens Pass), and three of the 38 on Crystal Mountain's own map (Green Valley,
Chair 6 and Discovery). A label with
nowhere to go would be left out, and its names would still show on hover while picking, as every mark's does. The
window doesn't change this much: canvas_items stretching gives every 16:9 window the same 1920 × 1080 canvas, so
1280 × 720 lays out exactly as 1920 × 1080 does, its 14 px drawn at 9.3, and the Mac's 3024 × 1898 captures get a
1920 × 1205 canvas where only Queen Anne's name needs a leader. Placing Seattle's names takes 4 ms on the shared machine,
and a ski area's own map's 6 to 15 ms (Baker's to Crystal Mountain's), once for each canvas size and view.

**Streets and pistes.** The game knew only its runs' lines, so `pipeline/free_ride_streets.py` (about 3 s) walks
6,504 km of OSM streets, less tunnels and bridges, every 10 m and keeps the point nearest the middle of each 100 m
square: 30,282 places in `game/streets.json`, 334 kB, tracked like `game/features.json`. On top go the runs' lines
every 50 m, off the water, which on a ski area are the pistes. A rider goes to the nearest one clear of water and
roofs on the ground the game built, and waits 0.5 s while Terrain3D builds the ground there.

**Gates and stops.** A gate stands where its event starts, on the ground. Two can't: the big air's in-run is up on
J1's jump, which stands only for the event, so its gate is on the plaza north of Lumen Field; and the survival starts
on the biathlon's mat, so its gate is 40 m west of it. `ride_in` in `game/events.json` holds those. A bus stop stands
at the middle of its OSM building (`r50_export.py`), with the Crystal bus's sign 30 m from clear ground, so no rider
could get within the 15 m that boards it. A free-ride adds a sign on the nearest street and boards from there too,
about 31 m from each sign in Seattle, and the map marks that one.

Known limits:

- **Nobody has seen it.** The map, its labels, the gates' banners and the street signs need a display. Start a
  free-ride from the menu and press G: is the map readable, does each name read beside its own mark and no event appear
  twice (`capture_ride.gd`'s `map` view), and does a click land where it looks like it should? The tests check
  positions, the labels' rects and the picture's pixels, not how it looks.
- **The names' placement is greedy.** A denser map could leave a name out where some arrangement fits it; then
  `test_map_labels.gd` fails and names it. A short leader can look fussy where the place beside the mark nearly fit: left
  of its stop, the bus to Mt. Baker and Stevens Pass's name would come within 3 px of the Crystal bus's stop, 20 px north,
  so it sits 16 px further out.
- **The whole map at once.** There's no zoom, so a pixel is 30 m in Seattle, too coarse to choose a street by eye. A
  ski area's map opens on the ski area and Z shows the whole of it; neither zooms further.
- **Nearest is straight-line.** From the Sound that can be a long way: 1.6 km from the middle of Elliott Bay.
- **A ski area's gate is up its mountain.** A pick on the map, the heli (Phone a heli, below) or skins from the bus
  stop get you there (Skins and the splitboard, above); there is no lift.
- **The figure is for cross-country skis.** The rider's kit is still alpine: μ 0.035, and 2 m/s² of push, an estimate,
  so it reaches 6.12 m/s, the bottom of the check's ±10 %, in 3.5 s, where a real skier takes longer. It is race pace
  for strong club-level skiers, not a world-class one's or a beginner's.
- **Other rules read the same number.** In a free-ride on skis the crouch and the pop's cap off a lip (Tricks,
  landings and crashes) start at 6.8 m/s, not 6, so a jump up a kicker at 6 to 6.8 m/s pops in full there.
- **The autopilot's wander is no route test.** In its 5 minutes it rode 1.0 km in Georgetown and 0.9 km on West
  Seattle's hills, where walls and steps hold it to walking pace, so it shows a ride with no resets, not that the
  whole map can be ridden.

Source: Staunton, C. A., Colyer, S. L., Karlsson, Ø., Swarén, M., Ihalainen, S. and McGawley, K. (2022), Performance and
Micro-Pacing Strategies in a Freestyle Cross-Country Skiing Distance Race, *Frontiers in Sports and Active Living* 4:834474,
https://doi.org/10.3389/fspor.2022.834474.

Sources for the names' places: Christensen, J., Marks, J. and Shieber, S. (1995), An Empirical Study of Algorithms for
Point-Feature Label Placement, *ACM Transactions on Graphics* 14(3), 203–232; Imhof, E. (1975), Positioning Names on Maps,
*The American Cartographer* 2(2), 128–144.

### The ski areas' maps and the compass

At Stevens Pass the owner found the map no help: "really hard to identify where this is. map is bad. no compass" (V16).
The whole 7 by 6 km the area was built from was squeezed onto one screen, the runs were 1 px blue lines baked into a
grey picture, the lifts were purple triangles at their tops with only the highest named, and nothing said which way was
which. Task U8 redraws a ski area's map as a trail map and adds a compass to it and to the ride. `scripts/compass.gd`
holds the bearings, `scripts/compass_tape.gd` the HUD's compass, `scripts/map_relief.gd` the picture, and
`scripts/map_overlay.gd` the rest.

**The ski area.** The map opens on the ski area: every run's line, every lift and every mark, with 8 % of the longer side
round them (at least 250 m), inside the area of interest the area was built for (`aoi_godot`). Z shows the whole of
that and Z again the ski area. On the 1920 × 1080 canvas, Stevens Pass's map is 3.5 by 2.6 km at 2.6 m a pixel, where the
whole map was 5.9 m, Baker's 3.9 by 2.1 km at 2.5 m, and Crystal Mountain's 4.9 by 7.9 km at 7.7 m, since Northway and
the south's long runs stretch it.

**The picture.** One height a pixel from Terrain3D, 1024 pixels along the longer side, painted:

- the snow from a cool grey at the lowest ground to white at the highest, shaded by Horn's (1981) hillshade lit from the
  northwest at 45°, where Imhof (1982) puts the light, its slopes drawn 1.3 times as steep as they stand so that the
  pistes' rolls read, ground facing straight away from the light keeping 62 % of its colour;
- the forest in green where the lidar trees the area's colliders are built from (`tree_collision.gd`'s tiles) stand,
  full at 4 or more to a 20 m square and paler where fewer, smoothed;
- contour lines every 20 m and every fifth an index contour, darker, as USGS topographic maps draw theirs; on the whole
  map, where a pixel is wider than 5 m, every 50 m;
- the summits: ground that is the highest within 400 m and stands 80 m over the lowest there, clear of the picture's
  edge, up to 6, each called out with its height ("2,136 m" at Crystal Mountain). Stevens Pass's own map has one, the
  whole map 6; Crystal Mountain's own map 6; Baker's own map none.

Baking it took 1.2 s for Baker, 1.6 s for Stevens Pass and 1.6 s for Crystal Mountain on the shared machine, once when a
free-ride starts, and as long again the first time Z shows the whole map.

**Runs and lifts.** Each run is its line on a white casing in its trail map's difficulty, as the run list marks it (green
easiest, blue more difficult, black most difficult, double black experts only, with a white dashed middle; grey for the
three runs with none), the easiest on top where runs share a stretch. Each lift is a purple line from its bottom terminal,
a dot, to its top, a triangle, and its name goes on it in white on purple, on the middle of its line if that's clear and
round its top if not, as one more of U4's labels: every name keeps clear of every other name, mark, terminal and summit.
Where lifts' tops stand within 10 px, as Chair 3's and Chair 4's at Baker and Double Diamond's and Southern Cross's at
Stevens Pass, one label names both. Then the summits' heights and the runs' names, longest run first, each in its
difficulty's colour on a white halo and centred on its line, take what room is left, and none moves a name already there.
At 1920 × 1080 Baker names all 8 of its lifts and 37 of its 45 runs, Stevens Pass its 10 lifts and 58 of its 75 runs, and
Crystal Mountain its 10 lifts and 21 of its 139 runs. A run start is a small white dot, which a pick still snaps to.

**Where you are.** You are the pink triangle, as before, with a pale cone the way the camera looks, and behind you a
breadcrumb every 8 m, fading with age. The map keeps the last 1,500, 12 km of riding, and starts a new trail after any
jump of 60 m or more (a put-back, the heli, a start from the map), so that none draws a line across the mountain.

**The compass.** A bearing is degrees clockwise from north, which is -Z, so east is +X, south +Z and west -X, as the map
draws them, north up. Both compasses read the way the camera looks, which is what is on the screen, and when it looks
straight down, the top of the screen's. On the ride the compass is a 400 px tape across the top, 150° of it, its points
sliding past a gold notch and its bearing in the right end ("203°"); it keeps between the run's name and clock and the
speed, and with the longest name any run or event has, "Race: High Point to the Fauntleroy ferry", moves right to fit.
On the map it is a dial in the column on the left, north up and N in red, its needle the way the camera looks, and
"Facing SW 225°" under it.

**Find.** "/" on the map, or a click on the box at the top of its column, opens the find. Typing lists the lifts, runs,
event gates and bus stops whose names hold every word typed, any case: a name that starts with it first, then one with
a word that starts with it, lifts before runs where they tie, up to 8. Up and Down choose, Enter or a click takes it,
Esc or a click elsewhere on the map leaves the box, and the line along the map's foot says so while G and Z type
letters. Opened again, the box holds the last name, selected, so typing replaces it. While it's open in a ride the ride holds still, as Esc's pause holds it, since the letters that write
a name also steer, brake and phone the heli: "Hogsback" alone would brake, steer left and call the heli. What it takes is
lit gold on the map with a dashed line to its nearest point from you, a gold diamond on the dial and on the ride's tape,
and a line under the tape with its name, the metres to it and how far to turn to face it. On a map to pick on (the menu's, the heli's) the cursor
goes to where a pick there lands, a lift's top or a run's start, so Enter flies there or starts there. An empty box
and Enter clears it.

`test_free_ride.gd` turns a camera of its own to yaws 0, -90, 180, 90, -45 and -225°, looking a little down and straight
down, and reads N, E, S, W, NE and SW on the tape and the dial; places the rider facing each way and reads the same off
its heading and its triangle on the map; and finds the tape clear of the corner labels with that longest name. At
Stevens Pass, after its 5 minutes with the autopilot, it finds the trail on the map (261 breadcrumbs in 4 trails, 2.1 km,
none more than 8.2 m apart), types "/" and "Hogsback" as key presses while riding, finds the ride held still with no heli
and Hogsback Express the one find, takes it with Enter, and reads the tape's bearing to it against its own: W 283°,
483 m. Then it holds each arrow key down through "/", as a steering player would, and finds "hog" typed in the box each
time: Godot's LineEdit, given focus while an arrow is down, takes it as moved there by the arrows and doesn't start
editing, so the find calls `edit()` itself (the review of PR #3). A click on the map shuts the box. `test_heli.gd`
holds Right through "/" on the heli's map and types "bus". `test_map_labels.gd` runs U4's checks on each ski area's own map and the whole of it, at all four window sizes,
and on its own map that every lift is named and every run, lift and mark is on it; and that the find lists every lift
and named run for its whole name in capitals, and every lift for its name's first word (Baker's 53, Stevens Pass's 84
and Crystal Mountain's 146).

Known limits:

- **Nobody has seen it.** The relief, the colours, the labels' crowding at Crystal Mountain, the dial and the tape need
  a display: at Stevens Pass, press G, find Hogsback Express (/ then "hog"), and turn to face south. `capture_ride.gd`'s
  `map` view leaves `ride_map_stevens*.png` and `ride_compass_stevens*.png` for that. This change's own look was
  checked only on CPU drawings of the picture and of the lines and labels' places.
- **The summits have no names.** OSM's peaks are fetched (`r10_osm.py`) but not handed to the game, so a summit is its
  height. Naming them means exporting them, in `r50_export.py`, whose change would mean riding every run again.
- **The names are OSM's.** A few runs are written in lower case there ("pickhandle ridge", "couloir") and show so.
- **Only two views.** The ski area and the whole map, both north up and flat: no zoom, pan or tilted view, and none that
  turns with you.
- **The pictures are baked.** At 2 to 7 m a pixel the contours step where the picture is stretched, and the forest is
  where the colliders' trunks stand, not the crowns' spread.
- **Typing needs a keyboard.** A pad can't write a name, and the ride holds still only while the box is open.
- **The compass reads the camera.** In the free camera (Tab) it turns with that, not with the rider, which is the point
  of it, but the rider's own heading shows only as the triangle on the map.

Sources: Horn, B. K. P. (1981), Hill Shading and the Reflectance Map, *Proceedings of the IEEE* 69(1), 14–47,
https://doi.org/10.1109/PROC.1981.11918; Imhof, E. (1982), *Cartographic Relief Presentation*, de Gruyter, Berlin;
U.S. Geological Survey, *Topographic Map Symbols* (every fifth contour an index contour).

### Secret buildings

Every building is solid and the lidar sees only roofs, but a few can be got into, with nothing to say so until
a skier does: the Central Library (`pipeline/secret_library.py`, task E1), Suzzallo's Reading Room
(`pipeline/secret_suzzallo.py`, task E2, below), under the street rather than in a building, the Seattle
Underground (`pipeline/secret_underground.py`, task E4, below), and up an elevator outside the core, the Space Needle's
observation deck (`pipeline/secret_needle.py`, task E5, below), all read by `scripts/secrets.gd`. What they share,
the block frame, the mesh pieces, the cut that opens a door in a shell, a ramp's vertical curve and the checks against
the shell, is `pipeline/secretkit.py`; each writes its own entry in `game/secrets.json`.

**Finding it.** Its two doors stand where OSM's entrance nodes put them, on 4th Avenue and on 5th Avenue, and each
is a pane of the wall's own glass and lattice with no collision behind it. Nothing marks one until you are within
9 m and it slides aside. Ride through either and the find is kept in `secrets.json` beside the best times, the
door stays open with the library's name over it, and **Central Library: the Books Spiral** joins the run picker
after the hand-picked runs. The menu calls it a -29 m drop, since it ends higher than it starts.

**Reaching it.** The nearest run passes 420 m off, and straying 60 m from a run puts you back, so a rider gets to
the door on a free-ride (Free-ride and cross-country). The free camera, flown in through a door from the run picker,
counts too: the find doesn't care how you got there.

**The run** is 0.9 km and takes 2:38 on the autopilot on skis, and the same on the board. In from 4th Avenue, through
a lobby on the Level 1 floor; into the elevator, at OSM's indoor elevator node, which carries you to the head of
the Spiral in 12 s; round four laps of the Spiral in 2:09, pushing all the way at the skate's 6 m/s, because 2° only balances a
waxed ski's friction (0.035, Rider profiles) and most of it is flat; down a ramp at 28.8°, 17 m/s at its foot; and across the Living Room and out of the 5th Avenue
door. A real skier would come up the escalators, which the library runs from Level 1 to Level 10 by way of
Levels 3, 5 and 7 (Wikipedia; SPL audio tour; Sullivan). With the hill tripled they would need room this block
doesn't have, and a long time standing still, so here it is the elevator.

**The elevator** takes a rider who rides into its car at the lobby with nothing else holding the ride, and holds it by the
lift's hold (Holding the rider, in Playing) for its 12 s, 0.6 s to stand in the car's middle and 11.5 s up the 57.3 m shaft at 5
m/s, waiting with the ride while anything else holds it, the free camera or the pause. The owner's calls of 2026-11-08 (task
I6): F is refused on the way up ("Not while the elevator moves"), where it used to pass on the floor's contact from before the
ride and start the walker in the empty shaft; and once the rider is off at the top, or moved out of the car by R or the menu,
the car goes back down to the lobby at its riding speed, so the next rider steps into it there rather than into the shaft and a
car that jumped down on its first frame. A rider who reaches the lobby before the car is back is held at the door, where it
stepped in, until the car stands there, and only then stood in it and taken up, rather than riding on into the open shaft, whose
back wall it would meet at riding speed (the ride review's finding). Nothing in the empty car is held with the ride, so it goes
down whatever holds the ride; only the tree's pause stops it. `test_secrets.gd` rides it three times on a free-ride: the car
back down in 11.4 s of the 12.1 s and 12.0 s up, the second ride from it standing at the lobby, F refused 1 s up with the ride
going on to the top, and the third ride in 3 s after the second is off, with the car 37.1 m up: held at the door, 0.000 m moved,
for the 7.4 s the car took to come down, then up in 12.1 s.

| Figure | Cited | Built | Source |
|---|---|---|---|
| The Spiral's length | 800 m | 782.4 m (-2.2 %): 4 laps of 198.7 m, less the last tier's end | Marcus Fairs, *Icon*: "an 800m-long 'book spiral' on a four-storey ramp"; one source, uncorroborated |
| The Spiral's pitch on its aisles | about 2° | 2.00°, 28.6 m on each of three sides of a lap; the fourth side and the corners are flat tiers | Seattle Times, "Book Spiral": "aisles with a gradual slope of about 2 degrees connect the flat tiers"; Wikipedia: "a maximum slope of 2 degrees" |
| Its levels | 4 (Levels 6 to 9) | 4 laps | The Seattle Public Library, Central Library Audio Tour |
| A level of it | 3.0 m, read from the shell | 3.00 m | No source gives a floor-to-floor height, and the lidar sees no floor inside. The Spiral's foot is where the 5th Avenue skirt meets its face, 74.5 m NAVD88. Its head is where the sloped roofs over the Reading Room start, 86 to 87 m. That is 12.0 m over four levels |
| Level 3, the Living Room's floor, to the Spiral's foot | 16.2 m | 16.20 m | The lidar: 58.3 m at 5th Avenue's skirt, 74.5 m at the face |
| The Living Room's height | 50 ft (15.24 m) | 15.24 m | SPL, "Central Library Architecture". Level 3 and 50 ft is 73.54 m, 0.96 m under the Spiral's foot |

Of these, the level and Level 3 to the foot are the build's own inputs, read from the lidar and written into `secrets.json`, so their 5 % check can't fail; the others are measured against a source.

The 12.0 m and the 800 m don't fit a steady ramp: 2° for 800 m would climb 28 m. They fit only as the Seattle Times
describes it, flat tiers between sloped aisles, and that is how it is built: 344 m of aisle in 782 m.

**The tower stretch.** Each floor is at true height from the next. None of them goes through the shell's mapping,
which on this slope would tilt a level floor by 11.3°. The extra goes in two places. The ground is tripled, so the
doors are 29.1 m apart in the engine and 9.8 m in life: Level 1 stays at 4th Avenue's street and Level 3 at 5th
Avenue's, and that 19.3 m is the elevator's shaft. The shell stands 1.83 times as tall, so there is empty space
above the Spiral, where Levels 10 and 11 would be. `secret_library.py --verify` checks with rays that the inside
stays inside the shell, all 48,123 vertices, the 78 by the doors aside, and that the shell with its doors cut gets
the same ray check result as before them: 2,346 hits, median 0.126 m, 94.3 % within 2 m (`64_verify_models.py`).

**The hill.** Level 1 stands under the terrain, which climbs 29 m across the block in the engine. `secrets.gd` cuts
200 vertices out of Terrain3D's control map when the map loads (under 4 ms, with the collision rebuilt), and the test
finds the ground just outside every street-level wall still whole, at 111 points. The holes keep 2.9 m in from the
glass wall, a 2 m cell's diagonal and a little, since a hole takes every cell touching its vertex from the collision and
would open the street outside; so the last 2.8 m of the 4th Avenue passage stands on the terrain. Where the ground there
stood over the floor, by up to 0.25 m along the passage's Spring Street side, its snow came up through it (task E3, from
the first display render). So `secrets.gd` also holds 27 vertices, every corner of a cell that reaches into the passage,
no higher than the bare earth at the door, the floor less 0.1 m; 14 of them stood higher and go down, by up to 0.67 m
inside the shell. The test casts 48 rays down onto the passage, 0.89 m apart, and 48 up: all meet its floor and its
3.6 m ceiling, within 0.000 m. On `main`'s terrain 9 rays down met snow up to 0.25 m over the floor.
Those rays read the collision, which `secrets.gd` rebuilds from Terrain3D's maps itself, while a display draws Terrain3D's
copies of the maps on the GPU, and until E3's second round none of the cut reached those. Terrain3D 1.0.2 builds its
texture arrays when its data loads, before the secrets attach, and `update_maps(type, false, false)` then sends only the
regions marked `edited`, which `set_height` and `set_control_hole` don't mark (`src/terrain_3d_data.cpp`, `update_maps`
and `set_pixel`). So the 2026-11-23 display render showed the hill whole inside: snow over the passage's Spring Street
half, and the lobby's tripled slope rising behind it almost to the passage's ceiling, while every ray check passed. A CPU
ray-cast of that view against the terrain as its region file holds it draws the same picture; against the cut terrain,
the floor from wall to wall. `secrets.gd` now marks each region it changes as edited for the update and clears the mark
after: one region per building, 2.3 ms headless. The test cuts each building again and counts Terrain3D's
`height_maps_changed` and `control_maps_changed`, which it emits beside each upload: each map a building changes goes to
the GPU for each region it changes it in, where on `main` none did. Suzzallo's 81 vertices and the Underground's 397,
held down the same way, never reached the drawn terrain either, and now do. Nothing here needs a scene rebuild: `seattle.gd` attaches the secrets at run time, and
a map without the inside's glb simply has none. `make library` builds the library alone (2 min, with the import), and the
gate's secrets steps fail without it, since a pass with nothing checked would hide a map that lost it.

**Colours and details.** Black rubber walkways with white Dewey numbers every 25 m (SPL), 000 at the foot; 1,699
bookcases of 3 ft along the aisle's two walls, of the real 6,233 (OMA's project text), part filled because the real
shelves opened 54 % full, 780,000 books of 1,450,000 (Sullivan); the ramp in the escalators' "bright chartreuse"
(Sullivan).

Known limits:

- **A skier's width, not the library's.** The aisle is 5.8 m wide, because the autopilot keeps within 2.4 m of its
  line, and its bookcases stand along it, where the real ones stand in rows on the flat tiers. The doors are 5 m wide, the car 6 by 5 m and it rises at 5 m/s: game values, with no source.
- **Only this much is built.** Levels 1, 3 and 6 to 9 and what joins them: no Mixing Chamber, Red Floor or Reading
  Room, and the Living Room is a single hall along 5th Avenue. The ramp from Level 6 to Level 3 isn't in the
  building, where stairs and escalators do that job (SPL); it stands in for them, so that a run can end at a door.
- **Snow indoors.** The rider's plank has one friction, so it glides on rubber as on packed snow.
- **A dip by the 4th Avenue door.** The cells the passage shares with the street outside go down with it, so on the
  door's Spring Street side the snow just outside the glass wall stands up to 0.35 m lower than the lidar's ground, at
  two vertices, and the step of snow the rider comes in on stands up to 0.09 m proud of it along that edge.
- **The elevator holds you.** For its 12 s the rider can't steer, stop or step out, whatever is going on. A rider who rides to
  it in a survival, where nothing keeps you to a line, is held while the swarm goes on. A survival doesn't list the run. A rider
  who waits at the door for the car stands 2.2 m from the car's middle, inside its 6 by 5 m floor, so the car comes down round
  it; nobody has seen that rendered.
- **Nobody has looked at it.** It is all checked by rays and rides; the views need a display (see Verification).
- **More buildings.** Suzzallo's Reading Room, the Seattle Underground and the Space Needle's deck are below.

Sources: The Seattle Public Library, Central Library Architecture,
https://www.spl.org/hours-and-locations/central-library/central-library-highlights/central-library-architecture, and
Central Library Audio Tour, https://www.spl.org/Seattle-Public-Library/documents/transcriptions/tours/Central-Library-Audio-Tour.pdf;
Seattle Times, Book Spiral, https://special.seattletimes.com/o/news/local/library/architecture/bookspiral.html; Marcus Fairs,
*Icon*, https://www.iconeye.com/?p=2699; M. Sullivan, Bluffton University,
https://homepages.bluffton.edu/~SULLIVANM/washington/seattle/library/mixing.html; Wikipedia, Seattle Central Library,
https://en.wikipedia.org/wiki/Seattle_Central_Library; OMA, project text, https://world-architects.com/de/projects/view/seattle-central-library-2;
OSM nodes 4361877548, 4361877546 and 4839184529.

#### Suzzallo's Reading Room

The 1926 hall that "spans the entire third floor of the west front" (Wikipedia), 250 ft long, 52 ft wide and 65 ft high
(UW Libraries), up from Red Square (`pipeline/secret_suzzallo.py`).

**Finding it.** Two of the three portals on Red Square open, the south one and the middle one, each a pane of the
shell's own stone and dark door, 3.6 m wide and 2.85 m tall, which is as tall as a door gets under the corbels of the
portals' figures. Nothing marks them until you are within 9 m. Ride through either and **Suzzallo Library: the Reading
Room** joins the run picker after the library's run. The Red Square run passes 32 m from the steps, and a rider on a
free-ride walks or skins up them, or up the snow chute in front of the middle portal (22°). The free camera, flown in
through a portal from the run picker, counts too.

**The run** is 263 m and takes 44.4 s on the autopilot on skis and 44.6 s on the board, from the landing at the top of
the steps. In by the south portal and along the entrance to the elevator, which carries you 7.62 m up to the Reading
Room in 2.1 s (0.6 s to stand in the car's middle, 1.5 s up at 5 m/s, the library's car and code). Out of the car at the
room's south half, down its east side to the south end, round, up its west side the whole length to the north end, round
and back down to a door in the east wall 12 m north of the middle portal (the elevator at 7.2 s, the south end at 14.4 s,
the north end at 26.2 s, the door at 29.8 s): the room's length both ways, 66.5 m between the turns' far points of its
76.2 m, pushing at the skate's 6 m/s, as in the library.
Then round the stair hall east of the room and down a ramp of travertine at 10.8°, 43 m long, straight west under the
room and out of the middle portal at 42.1 s, then down a snow chute over the steps into Red Square, to the finish 30 m
out; the top speed is 13.0 m/s.

A real visitor climbs the Grand Staircase, which "leads from the first to the third floors", to the Grand Stair Hall,
"formerly a rotunda", with the stair "on either side" (UW Libraries; Wikipedia); its treads are travertine. Here the
elevator goes up and the ramp stands in for the stair on the way down, as the stair runs from the room down to the
entrance. Its drop is the stair's, the third floor to the first.

| Figure | Cited | Built | Source |
|---|---|---|---|
| The Reading Room's length | 250 ft (76.20 m) | 76.20 m on its middle line | UW Libraries, Suzzallo and Allen Libraries History: "65 feet high, 52 feet wide, and 250 feet long"; Wikipedia gives the same |
| Its width | 52 ft (15.85 m) | 15.85 m | the same |
| Its height | 65 ft (19.81 m) | 19.81 m, floor to the vault's crown | the same |
| Its floor over the entrance | 7.62 m, read from the facade | 7.62 m | No source gives it. `campus.py` puts the facade's string course 8.6 m over the front's ground (48.50 m, the median bare earth along it), from photographs; that is taken as the floor, 57.10 m, and the landing at the portals is 49.48 m (`campus.suzzallo_step_levels`). Two storeys of 3.81 m under it: the 1961-63 addition "added a floor between the first and second floors of the original building" (UW Libraries) |
| The stair's drop, the third floor to the first | 7.62 m | 7.61 m | the floor's height, as above |

`test_secrets.gd` reads each back from the collision with rays. The floor and the drop are the build's own reading, so
their 5 % check can't fail; the room's three are measured against the source.

**The tower stretch.** The floors keep their true height from the landing, so the room is 7.62 m over the entrance
in the engine as in life. The shell is 1.45 times as tall, and the extra goes over the vault: the shell's roof stands
16.5 m over the crown in the engine, read by a ray, and the lidar's ridge (82.87 m, the median of 34 sections across
the wing) 6.0 m over it in life. `secret_suzzallo.py --verify` checks with rays that all 10,610 of the inside's vertices
are inside the shell (the chute outside and the 124 at the doors aside), and that the shell with its doors cut gets
the same ray check as before them: 2,368 hits, median 0.092 m, 88.0 % within 2 m (`64_verify_models.py`).

**The ground.** The entrance and the ramp's foot are at the landing's height, where the bare earth inside stands about
0.3 m over the floor near the wall. Nothing is cut: `secrets.gd` holds 81 terrain vertices, the corners of every cell
under the entrance, the car and the ramp's last 14 m, no higher than the floor less 0.1 m, as E3 does for the library's
passage. The cells reach out under the landing's stone, which hides them. The test finds the ground outside the
portals whole at 18 points.

**Colours and details.** Oak bookcases of 3 ft along both walls, 138 of them, with a carved frieze over each ("Oak
bookcases along the walls are topped with hand-carved friezes", UW Libraries); eleven windows of leaded amber glass on the
west wall at the facade's bays, each a 35 ft panel ("Tall leaded windows feature 35 foot stained glass panels",
Wikipedia), over the bookcases; a timber vault with red and gilt ribs ("vibrantly colored and gilded details", UW
Libraries; "a painted and stenciled timber-vaulted ceiling", Wikipedia); a globe at each end ("a hand-painted world
globe", UW Libraries); 19 reading tables down the middle with green lamps, and chandeliers.

Known limits:

- **The floor is a reading.** The string course in `campus.py` comes from photographs, and the floor is taken to be at
  it. A section drawing would settle it.
- **Off the ridge.** The room's middle is 3.4 m west of the lidar's ridge, its west wall 2.15 m inside
  the front. Over the light court east of the wing, between B -31 and -10 in the block frame, the shell's roof ends 18.2 m
  in from the front, where the lidar's courtyard returns cut it; under the ridge the room would stand 3.2 m out of it.
- **The ends follow the shell.** The north end takes the shape of the shell's oriel and the south end its angled corner,
  so the room is 250 ft on its middle line only. The vault's south end is hipped down to its springing over its last
  4 m, under the shell's roof where it meets the south wing's. The vault's 20 ft rise has no source.
- **A skier's room.** Lanes 5.8 m wide down each side, the tables in a row between them, the car 5.8 by 4.8 m at 5 m/s
  and the doors 3.6 by 2.85 m are game values. The stair hall and its ramp aren't the real stair, which is two curving
  flights; the ramp turns off the room 12 m north of the middle portal, where its turns need it.
- **The chute shows.** In front of the middle portal it stands up to 3.2 m over Red Square at the steps' foot, 11.5 m
  out, and meets the square 25 m out: the one thing anyone on the square can see.
- **The manifest's count.** `make suzzallo` leaves `game/manifest.json` as it is, so Seattle's scene needs no rebuild;
  its face count for the shell stays 14,679 until a full city build writes the 14,835 with the doors cut.
  After a merge, `tools/tick.sh built` says when `make suzzallo` is needed, and the gate's `suzzallo_built` step fails
  without it.
- **Nobody has looked at it.** Rays and rides only; the views need a display.

`make suzzallo` rebuilds Suzzallo's shell, doors and inside alone and runs `--verify` (1 min, with the import);
`make city` writes them too, from `campus.build`. `test_secrets.gd -- --only suzzallo <save file>` checks and rides
Suzzallo alone (23 s).

Sources: UW Libraries, Suzzallo and Allen Libraries History, https://lib.uw.edu/suzzallo/visit/tour; Wikipedia,
Suzzallo Library, https://en.wikipedia.org/wiki/Suzzallo_Library; PCAD, Suzzallo Library,
https://pcad.lib.washington.edu/building/5137; King County 2021 lidar (USGS WA_KingCo_1_2021), `data/out/dsm_1m.tif`;
OSM relation 2955450 (the outline).

#### The Seattle Underground

The buried storefronts under Pioneer Square (`pipeline/secret_underground.py`): after the fire of 1889 the streets
were raised, "making them one story higher than the old sidewalks that still ran alongside them" (the Underground Tour,
History), and the old ground floors became basements under hollow sidewalks, the areaways, "a space under a sidewalk,
between the street and a building that fronts on it" (SDOT). Here it is the old sidewalk under First Avenue's east
sidewalk "between Cherry and James Street", where the Underground Tour "begins beneath Doc Maynard's Public House".

**Finding it.** Its two doors are openings in First Avenue's sidewalk, each under a pane of the street's own snow
that slides away within 9 m: one north of Cherry Street and one at the Pioneer Building's corner on James Street,
which stands 29 m off the First Hill run's line by its finish, inside the 60 m a rider strays before it is put back.
Ride down into either and **Seattle Underground: First Avenue** joins the run picker after Suzzallo's. The free camera,
flown in from the run picker, counts too.

**The run** is 163 m and takes 23.2 s on the autopilot on skis and 24.0 s on the board, from First Avenue's sidewalk
at Columbia Street. Down a ramp in the sidewalk at 11.4° and under the street at 7.8 s; under Cherry Street and along
the buried fronts of the Lowman, the Lowman & Hanford, the Howard and the Pioneer buildings (Cherry Street at 11.4 s,
under Doc Maynard's at 15.4 s, James Street at 21.3 s); up a ramp at 9.5° to the street at the Pioneer Building's
corner at 22.0 s and on along James Street to the finish; the top speed is 10.2 m/s. Up the last ramp the rider pushes:
9.5° is about what the skate's push holds against the slope and the glide (2.0 m/s², Rider profiles). It ends 2.2 m
lower than it starts.

| Figure | Cited | Built | Source |
|---|---|---|---|
| The passage's depth under the street | one storey, 94 ft over six (4.78 m) | 4.80, 4.82 and 4.78 m under the Lowman, Doc Maynard's and the Pioneer Building | No source measures it here. The tour: the streets went "one story higher than the old sidewalks"; Wikipedia: "In different locations, the change in grade varied from several feet to one story". The storey is the Pioneer Building's, whose basement "had a street entrance" (HistoryLink 8912): 94 ft over its six storeys (Wikipedia, Pioneer Building; the National Register nomination: "The six-story building") |
| Its route, Cherry Street to James Street | 73.65 m | 73.66 m along the line, with a floor under every metre | The tour: "between Cherry and James Street"; OSM's outlines of the four fronts (ways 184253480, 184253615, 184253774 and 52782046), on one building line; SDOT's map of the areaways under assessment in 2019 marks both curbs of First Avenue there |

`test_secrets.gd` reads the depth back with rays, from above onto the street over the passage and from inside onto its
floor. The depth is measured against the storey; the route's length is OSM's own, the build's input, so its 5 % check
can't fail.

**The stretch.** The ground is tripled above the shore band (`config.engine_y`), and Pioneer Square stands inside the
band, 9 m up, where the ground stretches 1.66 times (`config.engine_slope`). At Doc Maynard's the street is 13.43 m up
in the engine and 8.98 m in life. The old sidewalk, 4.78 m under it in life, would go through `engine_y` to 6.49 m under the engine's street. The
passage keeps the storey: its floor is 4.80 m under the engine's street, so the storefronts stand their own height
under a sidewalk slab 0.3 m thick, with 4.48 m of headroom, and the stretch stays in the ground over the street.

**The street over it.** Nothing goes under the ground in the city but this, and the terrain can't be left over the
passage: the autopilot reads the snow under its line from the terrain's height where there is terrain
(`autopilot.gd`, `_read_snow()`), so it would read the street over the old sidewalk as the snow there, and the ramp up
as a 4 m lip to brake for. So `secrets.gd` holds 397 of the terrain's vertices under the passage when the map loads,
every corner of a cell that reaches into its plan, at least 0.5 m under the floor near it, as E3 does for the
library's passage; and a street of 1,444 m² stands over them on the terrain's own heights from `heights.exr`, a
centimetre up, with the two openings left out. Its edge with the terrain runs along cell edges through vertices that
keep their height, so the two meet: 36 rays down onto it meet it within 0.014 m. No hole is cut. The test finds the
ground just outside it whole at 40 points, and `secret_underground.py --verify` finds no run's line within 3 m of it,
no street spot, feature or stair on it, no building in the passage's plan, and no tree over an opening; eight street
trees stand on it over the slab, as they stood on the terrain.

**Colours and details.** The storefronts behind the old sidewalk, a bay every 4.6 m: piers, a bulkhead, a display
window with a transom over it, a door every third bay ("their first floor display windows and lobbies soon would become
basements", the tour), in sandstone under the Pioneer Building ("sandstone at the basement and first floor",
Wikipedia) and brick under the others; the street wall along the curb in brick (SDOT's "brick street wall"); patches
of amethyst vault lights in the slab by the fronts ("small panes of clear glass which later became amethyst-colored",
Wikipedia); an arch where each building's areaway meets the next; snow down the ramps, where they are open to the sky.

Known limits:

- **The depth is a reading.** One storey, taken as the Pioneer Building's; the real regrade varied "from several feet
  to one story" (Wikipedia), and "from one to 35 feet" from Yesler Way south (HistoryLink 8912). A section through an
  areaway on First Avenue would settle it; SDOT's fact sheets draw one with no dimensions.
- **OSM's Pioneer Building is long.** Its First Avenue front is 37.42 m to the corner on James Street in OSM, against
  Wikipedia's 115 ft (35.05 m), 6.8 % long; its James Street side, 33.8 m, matches the other figure, 111 ft (33.83 m).
  The passage follows OSM, as the map's buildings do.
- **A skier's areaway.** An areaway is the sidewalk's width; this one is 5.8 m wide, as the library's aisle, and runs
  under the parking lane too. Its inner wall stands 1.1 m off the fronts, clear of the Pioneer Building's corner bay,
  which stands 0.77 m out. The ramps stand in for the tour's stairs, the slab is 0.3 m thick, and a ramp is open to
  the sky where it is less than 3 m under the street: game values, with no source. It crosses under Cherry Street,
  which an areaway doesn't.
- **A pale street.** The street over the passage is a mesh in the snow's flat colour (`lidarkit.SNOW`), where the
  terrain's snow is shaded and textured, so it may show from the air as a band along First Avenue, about 12 m wide.
  Under it `get_height()` reads the terrain held down, 5 m lower: anything set on the terrain there by its height
  would sink, and `--verify` finds nothing that is.
- **The openings show.** Within 9 m of one, the pane slides away and leaves a hole 5.8 m wide in the sidewalk, and once
  found both stand open for good.
- **Nobody has looked at it.** Rays and rides only; the views need a display.

`make underground` builds it alone on a built city and runs `--verify` (40 s, with the import); `tools/pipeline.sh
city` builds it after the city's last export, since it reads `heights.exr` and `buildings.gpkg`. Nothing in the scene
or the manifest changes, so no scene needs building again, but a city build that moves the ground under First Avenue
needs it again. `tools/tick.sh built` says when `make underground` is needed, and the gate's `underground_built` step
fails without it. `test_secrets.gd -- --only underground <save file>` checks and rides it alone (12 s).

Sources: the Underground Tour, https://undergroundtour.com/ and History, https://undergroundtour.com/history/;
Wikipedia, Seattle Underground, https://en.wikipedia.org/wiki/Seattle_Underground, and Pioneer Building,
https://en.wikipedia.org/wiki/Pioneer_Building_(Seattle); National Register of Historic Places, Pioneer Building,
Pergola and Totem Pole, nomination (C. Pitts, NPS, 1977), https://npgallery.nps.gov/AssetDetail/NRIS/77001340;
D. DeCoster, HistoryLink essay 8912, https://www.historylink.org/File/8912; SDOT, Pioneer Square Areaway Assessment and
Repair, fact sheet (December 2019), and Pioneer Square Areaways, Phase 2 (May 2020),
https://www.seattle.gov/transportation/projects-and-programs/programs/areaways-program; OSM ways 184253177, 184253480,
184253615, 184253774 and 52782046 (the fronts) and node 2351695651 (Doc Maynard's Public House).

#### The Space Needle's deck

Up one of the Needle's elevators, out onto the outer observation deck, "48 open-air, all-glass panels on the outer
observation deck 520 feet above ground" (Space Needle, Fact Sheet: The New Experiences), and down another
(`pipeline/secret_needle.py`). Its elevators are "double deck, all-glass, outdoor elevators" on "the tower's open-air
core" (Space Needle, Elevator Fact Sheet), three of them ("the landmark's three elevators", Space Needle, Renovation
Facts), and they climb the outside of the core here too, one in each gap between the lidar's three leg pairs.

**Finding it.** The up car stands at the foot of the core on its north-north-west face, behind a bronze landing door
on its side that slides away within 9 m. Ride in and **Space Needle: the Observation Deck** joins the run picker after
the Underground's. The Queen Anne run ends 126 m north of the Needle, so a rider gets there on a free-ride; the free
camera, flown in through the door from the run picker, counts too.

**The run** is 155 m of line and takes 110.0 s on the autopilot on skis, and the same on the board. It starts 7 m along
the core's face from the up car and rides into its side, which stands the rider in the car at 2.6 s. The car goes up
317 m in 41.0 s and lets the rider out of its far side at 43.6 s. The line goes on along the core's face and turns onto
the deck at 47.3 s, then goes a lap and a fifth round it, 13 m from the axis, pushing at the skate's 6 m/s. It turns
off along the down car's face into its side at 64.9 s. The down car takes 41.0 s to the foot of the core, and the rider
goes out of its far side and turns left out between the car and the next leg to the finish, 19 m from the axis.

**The way down** is the second car, as a visitor comes down: a run has to end on the ground, and the cars are the way
there. The cars are ridden straight through, in by one side and out by the other, because the autopilot looks 4 m and
more ahead (`autopilot.gd`). The first try came into the up car from outside and let the rider out of its side at the
top, so past the car's middle the line turned along the deck, and the rider steered off at the door before the car could
take it.

| Figure | Cited | Built | Source |
|---|---|---|---|
| The deck's height over the ground | 520 ft (158.50 m) | 158.50 m in life; 317.0 m in the engine | Space Needle, Fact Sheet: The New Experiences ("520 feet above ground"); Wikipedia: "an observation deck 520 ft (160 m) above ground" |
| The ride up | 41 s | 40.98 s | Space Needle, FAQ: "from the ground to the Observation Level in about 41 seconds"; Wikipedia: "in 41 seconds". Space Needle, Facts, gives 43 s |
| The ride down | 41 s | 41.00 s | the same elevators, the other way |
| A panel of the outer deck's glass, wide | 7 ft (2.134 m) | 2.13 m: 48 of them round a ring 16.31 m from the axis to their corners | Space Needle, Renovation Facts: "48 Panels of glass around the outer observation deck", "7 Feet of glass in each panel, measured horizontally" |
| A panel, tall | 11 ft (3.353 m) | 3.35 m | the same: "11 Feet of glass in each panel, measured vertically" |
| The top house's width | 138 ft (42.06 m) | 43.75 m (+4.0 %), the lidar's lathe | Wikipedia: "The tower is 138 ft (42 m) wide" |

`test_secrets.gd` reads each back: the deck and the glass with rays from the collision, the top house with rays across
the shell, and the rides by timing them as the autopilot rides them. The deck's height and the glass are the build's
own figures, so their checks can't fail, and the rides' speed is set from their time; the top house's width is the
lidar's, measured against the source.

**The tower stretch.** The Needle stands twice as tall in the engine as in life (the tower scale, 2), so its top house,
and the deck with it, stand 317.0 m over the engine's ground at its foot, where the deck is 158.5 m up in life. The
shaft, the ride's time at the published speed and the deck's height can't all be true. The deck's height and the ride's
time are kept, and the stretch goes into the cars' speed: 316.7 m in 41 s is 7.84 m/s, 1.9 times 800 ft a minute
(4.06 m/s, Space Needle, Facts) and 1.8 times "up to 10 miles per hour" (4.47 m/s, FAQ); at 800 ft a minute the ride
would take 78 s. The deck's own heights are true: the glass 11 ft, the ceiling 0.1 m over it.

**The shell.** `space_needle.glb` is cut twice for it, in the city build (`50_export_engine.space_needle()`) and by `make
needle`. The top house's wall is cut away all round between the deck's slab and the halo's inner edge, 3.0 m in the
engine, so that the deck shows from the city; and each car's shaft goes up through the top house's underside. The
Needle isn't one of the manifest's landmarks, so `64_verify_models.py` never checked it; `secret_needle.py --verify`
runs its ray check on the Needle alone, against the lidar fit's axis and ground and the stretch of 2. With the cuts the
check gets 3,131 hits, median 0.321 m, 92.1 % within 2 m, the same as before them: a ray from above meets the roof and
the halo first. The check also finds all 2,732 of the deck's vertices inside the lathe at their heights, the closest
0.20 m in.

**The line passing over itself.** The deck's ring passes over the line on the snow at both cars' feet, and
`course.locate()` finds a rider by plan alone, within 60 m along the run of where it was. The second try rode each car
straight through towards the axis, with the line into the up car coming in across the ring, and the ring crossed it
60 m along the run on. A rider 0.75 m inside the ring
was found on the snow 317 m below, and on the board the autopilot rode a lap more. So both lines on the snow stay inside
the ring and run along the core's face, and the ring passes over them only where the two are more than 60 m apart along
the run.
`--verify` walks the line and checks that at every point, and 1.25 and 2.5 m to either side, the nearest stretch inside
that window is the point's own. It finds none that isn't.

**The ground.** Nothing is cut or held down. Each car's landing is a slab 0.05 m over the highest snow under it (105.57
and 105.39 m), with a ramp of snow 3 m long onto it on the side it is ridden by. `secrets.gd` skips rebuilding the
terrain's collision for a building with nothing to cut. `--verify` finds no tree within 3.2 m of the line on the snow,
and no building, run's line or street spot in its lane.

**The elevators** in `secrets.gd` take a building's `lifts`. Each is boarded at `at` and lets the rider out at `to`,
going up or down, and the empty car goes back to where it is boarded, so the down car climbs back to the deck. The
library's and Suzzallo's keep their one `lift` up to its `top`, and the library's three rides on a free-ride (task I6)
pass as before.

**Colours and details.** The panels are drawn only by their edges and the shoe they stand in, since the game's paint
is opaque, and they lean out 14 degrees. There are 24 Skyrisers, one on every other panel ("24 glass benches called
Skyrisers", "seven foot-long", Fact Sheet: The New Experiences). The core goes on up through the deck, rails climb its
three faces, and the cars are gold frames over dark floors. It all comes to 2,008 faces, 96 of them the glass's
collision alone. The deck's 1,276 are drawn from anywhere, so that the cut band never shows the sky through the top
house.

Known limits:

- **The cars' speed.** 7.84 m/s, against the published 4.06 or 4.47 m/s: the tower stretch.
- **Only the 520 ft level.** The Loupe and its revolving glass floor at 500 ft, the Ring Level at 510 ft (Fact Sheet:
  The New Experiences), the Oculus Stairs, the SkyLine level at 100 ft and the Pavilion at the foot aren't built. The
  indoor observation level's own glass wall is left out, so the deck is one floor from the core to the panels.
- **A skier's deck.** No source gives the outer deck's width; its lane is the autopilot's 5.8 m. By the cars the line
  passes 2.46 m from the core, inside half a lane, and the turns onto the ring and off it are 5 m round.
- **The cars.** They are 4.8 by 5.0 m and 3.0 m tall, with no source. Each has one deck where the new cars have "two
  stacked cabs" (Dezeen, 2026) and no glass, and each is ridden through sideways. Which face each runs on is a game
  value. The third car isn't built, only its rails.
- **82 s of the 110 s are in the cars,** held as the library's elevator holds you; F is refused all the way.
- **What shows from outside.** The deck, its glass's edges and the cut band show from anywhere. The cars show within
  150 m, as every inside does.
- **The tilt.** The 14 degrees are as press reports give it; no Space Needle document does.
- **Nobody has looked at it.** It is checked by rays and rides only. The views need a display: `capture_ride.gd --
  needle` renders the up car's door shut and open, the top house from across Seattle Center, the deck and the view out
  from it, and the found run ridden up and down the elevators.

`make needle` rebuilds the shell, cut, and the inside alone on a built city and runs `--verify` (4 s, then the
import, 30 s). `tools/pipeline.sh city` cuts the shell in its export and builds the inside after its last export,
since it reads `heights.exr`. Nothing in the scene or the manifest changes, so no scene needs building again.
`tools/tick.sh built` says when `make needle` is needed, and the gate's `needle_built` step fails without it.
`test_secrets.gd -- --only space_needle <save file>` checks and rides it alone (16 s).

Sources: Space Needle, Fact Sheet: The New Experiences (2018),
https://www.spaceneedle.com/wp-content/uploads/2018/07/Fact-Sheet-New-Experiences.pdf; Space Needle Renovation Facts
(2018), https://www.spaceneedle.com/wp-content/uploads/2018/08/Space-Needle-Renovation-Factsv3.pdf; Space Needle,
FAQ, https://www.spaceneedle.com/faq; Space Needle, Facts, https://spaceneedle.com/facts-1; Space Needle, Elevator Fact
Sheet, https://www.spaceneedle.com/elevator-fact-sheet; Wikipedia, Space Needle,
https://en.wikipedia.org/wiki/Space_Needle; Dezeen, "Olson Kundig designs double-decker elevators at the Seattle Space
Needle" (2026), https://www.dezeen.com/2026/05/05/olson-kundig-otis-elevators-double-decker-elevators-space-needle/;
King County 2021 lidar (USGS WA_KingCo_1_2021), the Needle's own returns (`45_space_needle.py`).

### Phone a heli

The owner's "phone a heli to elevate and fast travel". In a free-ride, H (the pad's D-pad left) opens the map with the
ride held still, and a pick on it is a short flight and a drop. The heli is a scripted camera move, not a flight sim:
nothing flies but the shot, and the rider waits out of sight until the door opens, then falls and lands as any rider
does. `scripts/heli.gd` holds it, and `ride.gd` holds only the state and the keys. Called on foot, the walker waits
where it stands while the heli looks, boards from there, and lands on its plank; a search that came back with nowhere
to drop would leave it on foot where it was, though a pick always finds somewhere (the nearest street or piste, else
the map's first run). H waits out a put-back's half second, as F does, and a second pick ends the first flight.

| You pick | It drops you |
|---|---|
| Open ground | On the highest safe surface within 150 m of the pick: a roof or a hilltop. Among Seattle's towers that is a roof 329 m over the street |
| A mark: a run start, a bus stop, a gate, or the top of a lift | On the mark, or the closest safe surface of the same sort, the ground or a structure, so a street's start doesn't land on the roof beside it |
| Water, or anywhere with nothing safe within 150 m | On the closest safe surface to the nearest street or piste (Free-ride and cross-country, above): 1,591 m from the middle of Elliott Bay |
| Nothing safe there either | At the map's first run |

**What's safe.** Every candidate is read from the sky down, on a grid every 8 m:

- **The fall.** The door hovers 1.2 m over the surface, so the rider falls about 1.2 m, and up to 1.29 m where it slides
  on the way down a slope, and lands at 1.09 to 1.23 m of equivalent fall height. The cap is 1.5 m, `Rider.EFH_CLEAN`: the US Terrain Park Council's limit, which McNeil et al. (2012) take as
  the most a young athlete absorbs with control (Tricks, landings and crashes, above). A fall from a height h onto the flat
  is h of EFH, and less on a slope.
- **The slope.** At most 25°, read over a 3 m ring and along the ground's own 2 m grid, since a collider isn't built till
  the camera is near. Avalanches starting under 30° "are rare because the incline is so flat" (avalanche.org), and 30° off
  the slope's normal is also where `rider.gd` calls a landing tilted (`LAND_TOL_DEG`). The 5° between is the room for
  what's read round a point against the triangle a rider lands on: landings came out at most 12.3° off the snow.
- **The room.** The 3 m ring must all be the same surface, which keeps a drop off a roof's edge, and off water, lifts and
  trees.
- **The rotor.** Nothing may stand in 7 m round the mast, from the rotor's height up to the sky: the H125's 5.35 m blade
  and 1.65 m for a tree's crown, which has no collider, as the H125 is the A-Star B3 that North Cascade Heli flies out of
  Mazama. The rotor is 2.8 m over the door, an estimate from its 3.34 m height. A lift's ropes have no collider either,
  so a drop keeps 9.5 m off each lift's line.
- **The body.** The rider's capsule, a little off the surface and half as wide again, touches nothing.

**The flight.** 2 s to pick up, 2 to 6 s across and 1 s in the hover: 5 to 9 s. Across is the flight at the H125's fast
cruise of 252 km/h, 30 times faster, so Seattle's longest crossing in the test, 9.5 km, is 136 s in the air and 7.5 s of
shot. It flies straight, at 80 m over the highest thing on its way, and goes straight up and straight down at each end, so
it meets nothing. From the pickup's shot (below) the camera goes over the first quarter of the crossing to 40 m behind it,
and swings out to 24 m beside it in the hover, pulled in front of anything between and kept 1.5 m over the ground. Space
skips to the hover. A bus can't be boarded with the map up or in the air (`Maps.held`), and neither Esc nor Tab does
anything in the air.

**The pickup's shot** (task R6). The first renders on a display (#72, 1920 × 1080) showed the pickup from where one ray
from the heli put the camera: in a street, against a wall with the heli a speck behind it. The shot now starts from where
the heli can be seen coming in. It tries ways in from straight behind, then turned 45°, 90° and 135° either side, each at
18° down (180 m out and 60 m up, as before) and then at 45° and 72° down over the same 190 m, so the 2 s and the speed
stay. A way is clear when a 2.5 m ball round the cabin meets nothing to 5 m off the pickup, and a ray the rest, since a
rider can stand by a wall (three run starts and a stop, at least, are within 2.5 m of one or of the water tower). For each way the camera tries spots on the rider's side of the heli, ahead of the pickup along
the way in: 28, 22 and then 16 m out, turned 40°, 75° and 10° either side of the way in, 2 m over the pickup (7 m over the
street); and then 25 m up over the street. A spot must be in the open with the pickup, 1.5 m over the ground and touching
nothing. The shot takes the first spot that sees the cabin at every physics frame of the pickup, 121 lines of sight with
nothing on them, on a clear way; with none, the spot and way that see it most. The camera stands there and turns with the
heli, looking 30% of the way from it to the rider so both are in frame, and the heli turns from the way it came to the way
it goes over the last 40% of the pickup.

| Pickups (a probe during R6, not kept) | Where from | The heli at the pickup's end, 1920 × 1080 |
|---|---|---|
| Seattle's 21 run starts and 2 bus stops, each to a far pick and a near one: 46 | 43 from 28 m, and 3 from over the street, all at the 2 stops among the towers, where no way in is clear | In sight every frame of all 46; its bounds 597 to 900 px across, median 759 |
| `test_heli.gd`'s flight, First Hill to Highland Park, and a street downtown 82 m under the roofs round it | From 28 m, in at 45° down | 712 and 619 px; 403 and 523 px from the old 44 m, with the heli hidden in 51 and 59 of the 120 frames |

Setting the shot up read 121 to 12,679 lines of sight, median 242: about 8 ms at the median and 182 ms at worst at a load
of 30, at the stop for Crystal where no way in is clear, in the frame the search for the drop ends.

**The flight's line.** From H to the drop the riding HUD (the clock, the speed, the bars, the trick keys and the legend) is
down (`ride.gd`'s `ENTER`), and the flight shows its own at the top: "Heli: looking for a place to drop" in the search,
then "Heli: 9.5 km to a run's start, 136 s at 252 km/h", counting down with the distance left over the cruise, and
"Heli: over a run's start, the door opens" in the hover; "Space: skip the flight" stands on the bottom line while Space
skips. The riding HUD comes back as the rider is let go.

**The phases.** A flight's phase is `Heli.Phase` (the pick, the search, the pickup, the cruise, the hover), written in one
place, `Flight._enter_phase()`, which does what each starts with: its line, the heli and camera, the rider out of sight.
The flight is made as the map opens, so picking on the map is its first phase rather than an empty `heli` in
`State.HELI`; `free_ride_mode.gd`'s `_board_heli()` and `_heli_back()` are the one way on and off.

**The second look.** The ground's collider is only built near the camera and the trees' only near their target. So 0.8 s
into the hover, with both there, the drop is read again and moved to the closest safe surface if it no longer stands up.
Of the 200 random drops that moved 9, by at most 36.5 m, on steep ground at the ski areas: mostly a triangle over 25°, or a
bump into the rotor's height between the eight places the ring reads.

**The tops of the lifts** are marks on a ski area's map in purple, read from its manifest. The highest is named, as
`r50_export.py`'s summit view has it, and a free-ride's start can pick them too.

**The city's goal opens it.** The heli is the reward for meeting the city's goal (`docs/GAME_LOOP.md`, "Rewards"). In Career
mode `ride.gd`'s `heli_open` is false until any of Seattle's goals is met (Goals that open the next map, above), and in Free
mode it is true. When it's false H says "The heli opens with the city's goal" and the ride goes on. `test_heli.gd` runs it
both ways, and `test_progression.gd` checks a new career's heli shut and the peak race opening it.

| Drops (`test_heli.gd`, 24 s at a load of 4–8) | Where they landed | At worst |
|---|---|---|
| Seattle's 21 run starts | 20 on the ground, and the big air's on Lumen Field's stands (below) | 32 m from the start |
| Seattle's 2 bus stops and 5 gates | The gates exactly; the stops at 11.3 and 40 m | Mt. Baker and Stevens' stop is too close to its towers for a rotor |
| Each ski area's top lift on skis, the board and the snowskate: Baker's Chair 8, Stevens' 7th Heaven, Crystal's Chair 6 | Beside the terminal | 24 m from it |
| 50 random points on Seattle | 23 roofs, 5 on high ground, 22 by a street, off the map or the water | 72 m over the ground, 4,681 m from the pick |
| 50 on Baker | 49 on high ground, 1 roof | 10 m over the ground, 149 m from the pick |
| 50 on Stevens | 49 on high ground, 1 at the first run | 1,371 m from the pick |
| 50 on Crystal | 49 on high ground, 1 on a piste | 1,903 m from the pick |

Finding the place took up to 320 ms at that load, in the frame the map closes, for the pick at Stevens that fell back twice
and tried 3,278 places, and up to 58 ms in Seattle. At load 46 those were 730 and 240 ms. The slowest frame of the whole
flight was 5.5 ms at that load, and 204 ms at load 43.

Known limits:

- **Nobody has seen it since R6.** The shot, the heli (boxes at an H125's size, its rotor turning) and the map's purple
  marks need a display. `capture_ride.gd heli` at 1920 × 1080: does `ride_heli_10_pickup.png` show the heli coming in, are
  the riding keys gone in every `ride_heli_*.png`, does the line count down across them, does the cut from the hover to the
  chase camera read as a drop, and is 5 to 9 s too long to watch?
- **The pickup's check doesn't see trees.** Their colliders stand round the drop by then, so a street tree's crown can
  still come between the camera and the heli; and the pickup itself, 5 m over the rider, stays where it was, so the rotor
  can still clip a wall the rider stands by.
- **One run start is up on a structure.** The big air's in-run stands only for its event, so its start's drop is 32 m off on
  Lumen Field's stands. F1 moved Red Square's and High Point's starts onto the snow.
- **A drop can land out of reach of its bus.** Mt. Baker and Stevens' stop is 40 m from the nearest place a rotor fits,
  over the 15 m that boards it, so that one means riding 25 m.
- **A drop at a gate doesn't start the event,** as a free-ride started on one doesn't. Ride 30 m off and back.
- **Getting down off a roof is up to you.** Riding off a 329 m roof is a crash, as it should be, and R goes back to the
  nearest street.
- **A crown isn't a surface.** Tree crowns and UW's cherry trees have no collider, so 1.65 m is all the room a drop has from
  one; a big conifer's crown can still reach the rotor. A lift's line is read straight from its bottom to its top, so a rope
  past a bend isn't seen.
- **One pick in 200 went a long way.** On steep ground where the nearest piste is too steep too, the drop is at the map's
  first run: 1,371 m off at Stevens. A wider search would find something nearer.
- **It costs nothing.** No fare, no wait, and no limit on calls, and the ride's clock and heart stop in the air, since the
  flight is a shot rather than time passing. It flies only within the map; the bus goes between them.
- **The test skips all but one flight.** One flight is watched frame by frame, and the rest skip to the hover, which is
  where every drop is decided.

Sources: Airbus, H125 technical information (rotor diameter 10.69 m, fast cruise at maximum take-off weight 252 km/h),
https://www.airbus.com/en/products-services/helicopters/civil-helicopters/h125/h125-technical-information. Rega, Airbus
Helicopters H125 (height 3.34 m), https://www.rega.ch/en/our-missions/fleet-and-equipment/airbus-helicopters-h125. North
Cascade Heli, "a powerful A-Star B3 helicopter", https://heli-ski.com/about/FAQs/why-choose-north-cascade-heli. Avalanche
Encyclopedia, Slope Angle, https://avalanche.org/avalanche-encyclopedia/terrain/slope-characteristics/slope-angle/.
McNeil, Hubbard and Swedberg (2012), under Tricks, landings and crashes.

### Off the skis

The owner's "ability to take off skis and climb buildings". In a free-ride, F (the pad's left stick pressed) steps out
of the bindings once you're about stopped, with the plank on your back, and F again clicks back in wherever you're
standing, a roof included. `scripts/walker.gd` is a second body with the rider's capsule and the jointed figure
(`scripts/rider_figure.gd`): while it's out the rider is paused and hidden, and the camera, the trees' colliders, the
map and the free-ride's heart go with the walker. `rider.gd` gains only `can_step_out()` and `click_in()`.

| On foot | What happens |
|---|---|
| W/S (or the triggers) | Walk at 4.0 km/h, backwards at 60 % of that |
| A/D (or the left stick) | Turn |
| Walk along a stairway | Up or down it, at 93.5 steps a minute |
| Space at a ledge or roof up to 2.2 m over your soles | Mantle onto it, 1.5 s |
| Space at a punched-window wall | Take hold: W/S climb at 5.52 m/min, A/D go along, over the top is a mantle, Space lets go |
| Space at a curtain wall, a blank wall or anything else | Refused, and the HUD says why |
| Fall so that the speed into the ground is over a 3 m fall (rider.gd's `EFH_CRASH`) | Down for 2 s, and the HUD says so |
| F | 2 s to click in, then you're on the plank at a standstill. Refused down, in over the knees, or with nothing to stand on |
| P | A random walk, which takes the walls it walks into, climbs them a while and lets go |
| Esc, R, off the map, in over the knees | As in a free-ride, and you stay on foot, but for Esc. Gates start nothing on foot |

**The pace.** 4.0 km/h (1.11 m/s) is what Lasshofer et al. (2022, *Front. Sports Act. Living* 4:886025) had skiers
hold at 1.5 mmol/L of blood lactate on a treadmill at 8 to 24 % grades, in touring boots on skis. It's the only measured
pace in ski boots this search found: the gait study of alpine boots it found, in *Biomedical Human Kinetics* 13 (2021),
left speed uncontrolled and reports none. On a slope it takes the share of Tobler's hiking function (Tobler 1993, W = 6 exp(-3.5
|S + 0.05|) km/h) at the true grade, the ground's over the map's relief, so Seattle's 3× hills are walked at the pace
of the real ones. The velocity lies in the ground's plane, or the slide would shorten the pace in plan, by half at 45°.
Twenty seconds on South Michigan Street came to 1.093 m/s, 1.6 % under the figure.

**Stairs.** 92 to 95 steps a minute is the self-preferred pace that people climbing 13 and 31 floors sustained, and
Halder (2020, *The Fight on the Flights*, Lund University) measures it. It's in
ordinary shoes, as nothing is published in ski boots. The rate is in steps, so a stairway takes as long as the real
one, whatever the relief. The Blaine Street Stairs are 255 steps as OSM tags them (293 published) over 148 m in plan: 163.6 s at
93.5 a minute, and the test's walker took 163.1 s and gained 158.9 m of the engine's ground, where the real stairs
gain 53. The 3× ground under a stairway is up to 63°, past the 55° a body stands on, so on a stairway the walker
follows the line 0.45 m to one side, reads the ground under it, and goes round to the other side of the line if
something built is in the way. `pipeline/walk_stairs.py` (0.2 s) writes the 1,680 stairways with a count of steps to
the tracked `game/stairs.json` (141 kB), leaving out the 40 OSM puts on a bridge or deck, whose ground isn't the stairs.
The steps are spread evenly along the line, landings and all, and going down takes as long as going up.

**Walls.** A wall's style is read from the building mesh it belongs to, as `building.gdshader` reads it: vertex alpha
under 0.2 is blank, over 0.75 a curtain wall, and between them punched windows, which give a sill and a lintel each
3.4 m floor, 1.7 m apart (in stone surrounds, whose openings are taller, 2.18 and 1.22 m in turn). So what's climbed is
the grid the shader paints, in metres of the world, from the same class, ID and `facade_layout.gd` (Building materials,
above): taking hold moves the walker to the middle of the nearest bay, and a hand goes to each hold in turn. The mesh's walls are filed by place the
first time a tile is read (`Walker.Facades`). The rate is 508 m in 92 minutes, 5.52 m/min, Alex Honnold up Taipei 101
with no rope on 2026-01-25 (CNN); Alain Robert took nearly four hours there in the wet with an injured elbow (*Climbing*),
about 2.1 m/min. Honnold wore climbing shoes and had no skis on his back, so this is the most it could be. A 13.5 m
climb in the test took 146.7 s at 5.52 m/min and passed 8 holds in its 4.0 floors.

**How long a tower takes.** The stretch that makes towers up to 2× taller (Vertical exaggeration, above) makes more
metres, not bigger moves, since the shader paints a window every 3.4 m of the world whatever the stretch. Smith Tower's
punched facade rises 215 m over the street in the engine: 39 minutes at 5.52 m/min, or 102 at Robert's rate. Its crown is
painted and has no holds, so the climb stops under it.

**Modes and locks (task I8).** Walking, the steps, a climb and a mantle are `walker.gd`'s `Mode`, and one function,
`_enter()`, goes between them, with each one's entry and exit; before, eight places wrote the mode, each with its own
exit. Walking always starts on the floor that is under it then: a walker that let go of a wall used to walk its first
frame on the ground it took hold from, and now it falls from its first frame. Going round something built on a
stairway's side of its line moves the walker 0.9 m across in a frame, which read as 54 m/s to the chase camera, the
HUD's km/h and the figure's stride; the speed is now the walk's own, and the figure eases across. A stairway that
stopped it waits 3 s, counted in seconds whatever the walker does, and `place()` clears it; it used to count only
frames spent walking. Stepping out, clicking in and the 2 s down after a fall are one `Lock` with one timer, and the last
one set holds: a fall over 3 m in the 2 s of clicking in (off a roof's edge, still moving as F was pressed) puts the walker
down and calls the click-in off, so F has to be pressed again, where before it clicked a downed walker in. Space is
a press when it goes down, read before a lock takes the keys, so Space held through the bindings or a fall starts no
climb or mantle when the lock lifts. Down, the HUD says "Down: up again in 2 s" where it used to offer F, which then
refused. F is refused down and in over the knees, as stepping out is in the water, and refused on a stairway where its
ground is too steep to stand on, which leaves the walker on the steps where it was; before, the refusal had already
taken it off them. The click-in ends with the walker's `clicked_in` signal, in its own physics step, where `ride.gd`
used to poll a flag the frame after.

**Clicking in.** The rider takes the walker's place and heading at 0 m/s, on the same capsule, and meets the floor
there first, since `is_on_floor()` and its normal otherwise stay where the rider last was. That stale normal showed as a
jump to 0.78 m/s on the first frame, by the rule for stepping up a rise. On a roof the speed now goes from 0.00 m/s
and rises by at most 0.119 m/s a frame until it leaves the roof, on all three planks.

**Known limits.** The buildings' colliders are one-sided: a body or a ray from inside one passes out through its walls.
Nothing puts a walker in one in the test's 15 minutes of random walks, and a ledge has to be under open sky for a mantle
to take it, because a lower part's roof can run on inside a taller part where nothing would stop the body. That also
turns down a ledge under a bridge. Clicking in on a stairway's ramp is allowed where the ramp is a floor (55° or less),
and the rider then does what any rider does there: on the Blaine stairs, 128 m up, the ride review's probe had it
slide and crash within 3 s.
Facing a rise, the first push after a click-in steps up at the rider's own 1 m/s (`WALK_V`), as it does anywhere. Falls
cost 2 s and nothing else. The climbing pose and the plank on the back are checked by where the joints are and by the
chase camera's lines past the plank (H2, The rider's figure); nobody has seen H2's carry on a display yet. At a ski area there's nothing to climb, since no building there has the
facade shader.

### James Street in blue hour (V3, separate experiment)

In a fresh worktree follow “Running it” below, starting with `tools/link_main_data.sh`. Check
`tools/check_scenes.py` and follow its rebuild command if needed. With a display, from the checkout root:

```sh
SKIATTLE_PRESET=high godot --path game --resolution 1920x1080 -s res://v3/descent.gd -- play
```

This loads Seattle with scratch saves and settings, selects skis and starts First Hill to Smith Tower in the chase
camera. P hands the ride to the pilot. Add `morning` or `overcast` after `play` for low sun or snowfall.

For a minute of linked turns and braking, replace `play` with `carve`. This takes Interlaken Drive East
into the ravine without the James Street shop and traffic props. The demo adds a 14 m steering cycle
between 145 and 240 m along the line, easing in and out. The pilot still picks braking points and has
the footway to itself. Each second the log counts grounded ticks with more than 60% steering left or
right (L/R), braking ticks on snow (B, counted separately) and ticks fallen (down). Add `plain` to
compare the stock pilot on the same route, or use `carve play` to ski it yourself.

On Interlaken at stage 2 or higher, the demo dresses trees within 80 m of points sampled
every 8 m along the run. It reuses each lidar tree's position, yaw, height and crown scale.
Three evergreen meshes carry twelve tiers of drooping boughs with snow on their upper faces.
Three bare winter crowns fork into finer twigs. Stands share meshes in 96 m cells so the camera
can cull them around bends. The crowns stay fixed through the ride. Farther trees keep their
original silhouettes. Collision still uses the existing trunks and small-tree boughs.

The ordinary launch never loads the experiment. The reference is the owner's V4 decision. The sky,
snow and window shaders adapt the V4 photoreal study. All materials and street pieces are procedural.
The shop positions come from sideways rays at the game's walls. Cars, shop types, trees and lamps are
illustrative, with no new collisions. The James Street demo uses three shop fronts. Look for
striped café awnings and pendant lights, bookshop shelves, and vertical hotel signs above
curtained windows. The two sides share a list of occupied sites to avoid matching shops at
the same station or the next 16 m sample. Projecting signs share text meshes. The facade
shader uses wall colour as a stand-in for building identity. Some warm warehouses have
arched openings, others have square industrial panes, and narrower residential bays have
stone surrounds. These are design choices, not a survey of businesses or historic buildings.

The James Street shop windows project 0.55 m in front of the door line. Returned jambs,
lit soffits and thresholds give the entrances depth without cutting the collision wall.
Four downward rays check for a level roof and three wall samples check each landing.
The demo adds snow-capped parapets, paired chimneys or rooftop plant with occasional
aerials. Up to six levels of balconies or steel stairs follow the 3.4 m masonry grid.
These pieces are decorative. They can miss individual windows, particularly on glass
buildings, and give the rider no new footholds.

Repeated pieces share meshes. Each ski samples the terrain separately. The trail holds 12,000 individual
groove segments (the game's own tracks, V11, stand down while the study runs). A shaded centre between two raised lips suggests a cut in the snow. The lips
spread under sideways load and sink out of view right under the lens on a crest. Each ski leaves
a separate plume in world space. Its size and direction depend on speed, steering, lateral slip
and braking. Both effects stop in the air and on water. They leave the terrain and grip unchanged.
Wind ripples and grains stay fixed on the ground, fading with distance. The chase camera keeps
its normal speed response.

Cars follow the curb grade and are omitted on steep or missing ground. Conifers
within 23 m of the line use layered snow-covered branches scaled by the original tree transforms
(`pipeline/treekit.py`). Distant trees keep the original mesh. This is a test of one descent, including its approach from First Hill.

Each shop uses its place along the run and side of the street to pick a repeatable layout. Three to
five bays sit under a fabric awning, a stone cornice or a smaller entrance canopy. Above street level,
the facade colour stands in for a building ID on the merged meshes. It selects the spacing of the
windows and the trim, so two buildings painted alike may still share a pattern. These are invented
details. Each curb or shop drift samples a 17 by 9 grid on Terrain3D, dipping below the surface at
the ends. The shop drifts stop short of the door. A missing height or a step over 1.2 m from the
local plane skips that drift. These dimensions are choices for this study.

To measure the first minute, omit `play` and use a timeout. Run once for each stage, one process at a time:

```sh
for n in 0 1 2 3 4 5; do
  SKIATTLE_PRESET=high timeout 200 godot --path game --resolution 1920x1080 -s res://v3/descent.gd -- stage="$n"
done
```

Stage 0 is the shipped game, which wears Seattle's own snow surface since V10 and has a light of its own since V6
(Graphics settings, below): `SKIATTLE_LIGHT=day` gives it the daylight these stages were measured against. Every other stage
puts the city's light back to day before it brings its own, so it looks as it did before V6. Each next stage adds snow and tracks, street pieces, lighting, facade materials,
then distant haze. Each run logs its position at physics ticks 600, 1200, 1800, 2400, 3000 and 3600, so two
logs of one route compare line by line, timed or recorded. The log gives the load time to the countdown, wall frame times after the first three
seconds, ten-second intervals, and Godot's static and video memory counters at the end. These counters
can overlap on unified memory. Repeat runs before treating a small difference as an effect's cost.

For stills set `V3_FRAMES` to a fresh absolute directory, add `--fixed-fps 60` before `--` and
`stills` after it. Compare stages 0 and 5 with `SKIATTLE_PRESET` set to medium, high and ultra.
Each run saves six chase views and Kerry Park from `captures.json`. For video use `--fixed-fps 30`
and omit `stills` to save 1,800 JPEGs. Encode at 30 fps. Keep capture separate from timing.

### Repeating both descents (V9)

`tools/v3_compare.py` turns the commands above into one pass over both routes. It runs `game/v3/descent.gd` as it
stands, so the launcher and the shipped game are unchanged. For James Street and for Interlaken (`carve`, both
sides of the road) it runs stage 0 and stage 5 twice at High, 1920 × 1080: first uncaptured in real time, then at
`--fixed-fps 30` with `V3_FRAMES` set, which saves 1,800 JPEGs. The timing runs never set `V3_FRAMES`, and the two
kinds never share a process. One run at a time, in a fixed order (timing, then video; James before Interlaken;
stage 0 before stage 5), with the elapsed time of each run printed.

```sh
# Mac, from the checkout root, after tools/link_main_data.sh and a passing python3 -I tools/check_scenes.py
python3 -I tools/v3_compare.py --out "$TMPDIR/v3/baseline"                 # both routes, stages 0 and 5, timed and recorded
python3 -I tools/v3_compare.py --light morning --preset high --only-timing # one light, no recording
python3 -I tools/v3_compare.py --routes james --only-video                 # recordings only, kept apart from any timing pass
python3 -I tools/v3_compare.py --production --out "$TMPDIR/v3/prod-before" # stage 0, no v3/winter.gd: the benchmark for V10-V16
python3 -I tools/v3_compare.py report "$TMPDIR/v3/baseline"                # summarise a saved pass again, offline
python3 -I tools/v3_compare.py compare "$TMPDIR/v3/prod-before" "$TMPDIR/v3/prod-after"   # B against A, offline (also --compare A B)
```

```sh
# Windows (your-desktop), Git Bash, checkout D:\dev\skiattle; everything on D:, nothing written to C:
cd /d/dev/skiattle
. .tools/windows.env                              # TMP, TEMP, TMPDIR, caches and $GODOT on D: (Windows, above)
# D:\dev\skiattle is the main checkout, where tools/link_main_data.sh exits 1 (it is for worktrees): its data is already here.
# In a Windows worktree, run tools/link_main_data.sh first, as a command of its own.
python3 -I tools/check_scenes.py
export SKIATTLE_WINDOW=fullscreen                 # windowed, 1920 x 1080 is clamped to 1920 x 1032 on a 1080p monitor
python3 -I tools/v3_compare.py --out D:/captures/v3/win-baseline --godot "$GODOT"
python3 -I tools/v3_compare.py compare D:/captures/v3/mac-baseline D:/captures/v3/win-baseline   # adapters differ: it says so
```

`--godot` defaults to `$GODOT`, then to what `tools/godot.sh` finds. The command line is checked before anything is
written: a `--godot` that isn't an executable file, a `--stages` that isn't numbers from 0 to 5, an unknown route,
preset or light and a `--resolution` that isn't `WIDTHxHEIGHT` each stop with their own message and no folder made.
`--out` must be a folder that doesn't exist or is empty: a pass is written once, and a second run into it stops before Godot starts. The default is a timestamped
folder under the temp directory, and a folder inside the checkout is refused unless git ignores it, so no frame or log
reaches git. Each pass holds `pass.json` (commit, dirty flag, Godot version, platform, preset, light, resolution),
`timing/` and `video/` with a log, a `.run.json` (exit code, wall seconds, timeout and, for a recording that passed, the
`frame_count` and `frame_size` it verified) and, for a recording, its frames folder per run (`james-s0`,
`interlaken-s5`, ...), then `report.md` and `report.json`. `pass.json` also records `SKIATTLE_WINDOW` when it is set.
`--light` takes `dusk` (the default for V3 stages), `morning` or `overcast`, and, with `--production` only, `day`
(`winter.gd` has no day); it sets `SKIATTLE_LIGHT`, which lights stage 0 and `--production` (Seattle's light, below). A `SKIATTLE_LIGHT` already in the shell is dropped, so a
default pass never carries a light nobody asked for (a line says so). `--timeout` defaults to 300 s
for a timing run and 900 s for a recording, both choices of this tool. `--stages` picks other stages;
`--keep-going` rides on past a failed run, where the default stops at the first.

The report gives, per run, the adapter, load ms, median, p95, the worst of the six ten-second p95s, Godot's static and
video memory in MB (10^6 bytes; the counters can overlap on unified memory), and for a recording the frames saved. It
lists the six checkpoint samples (tick, `s` along the line and position) of each route, and sets stage 5 against
stage 0, timed and recorded, and each timed run against its recorded twin, **sample by sample within 1 physics tick**.
The route drift (the largest position gap, to 0.01 m as Godot prints a position, and the largest gap in `s`, to
1 mm) comes out on its own line for every pair, recorded ones included, apart from the frame-time deltas: a
ride that parted from its twin is another ride, and its frame times answer another question. Over `--max-drift`
(1 m, a choice of this tool) the line reads `DRIFT`; `--fail-on-drift` makes that exit 1. Memory and frame times
still show for a drifted pair, so read them with the drift beside them. Repeat a noisy pair as separate passes and
compare those; one pass holds one run of each.

A run fails with its reason, and the pass exits 1:

- **Script error**: `SCRIPT ERROR:`, `Parse Error:`, `Compile Error:` or `Failed to load script` in the log (the
  markers `tools/godot.sh` uses), or one of `descent.gd`'s own `ERROR:` lines.
- **Timeout or non-zero exit**: Godot's process group is killed at the timeout (on Windows `taskkill /T /F` takes
  the process tree, with `proc.kill()` if that fails), and so is Godot on a Ctrl-C, before the interrupt goes on up. A
  log that names a script error says that first, with `(killed after N s)` or the exit code after it, because the
  error is why the run stalled. A non-finite checkpoint (`s` or a position of `inf` or `nan`) is reported as that.
- **Missing checkpoint or segment**: fewer than six `V3 tick=` lines (600 to 3600, each within 1 tick) in a timed or a
  recorded log, or fewer than six `segment` lines in a timed one.
- **Empty timing samples**: no final `V3 median_ms=` line, or a zero median or p95.
- **Truncated recording**: a frames folder without every `0000.jpg` to `1799.jpg`, or with others beside them.
  The folder is always recounted when it is there. A copy of a pass that left the frames behind (logs only, for
  `report` and `compare` with no GPU) takes the count the run verified from its `.run.json` and says
  `(from run metadata, frames folder absent)`; a run with no such count fails.
- **Wrong frame size**: the width and height read from `0000.jpg`'s JPEG header, shown in the report, must equal
  `--resolution`. Windowed, Godot clamps the window to the screen (1920 × 1032 on a 1080p monitor), so a Mac or
  Windows pass at 1080p sets `SKIATTLE_WINDOW=fullscreen`, as for `game/captures-high`. Two passes with different
  sizes don't compare unless `--allow-mixed`, which notes it.
- **Mismatched route**: a James Street log with Interlaken's `edge` samples or the reverse, or two runs of one
  route whose course lengths differ by more than 0.01 m. Comparing passes also fails for different runs, and for a
  different preset, light, resolution or production setting unless `--allow-mixed`. Different adapters only get a
  note: their frame times aren't comparable.

`--production` runs stage 0 alone, so `descent.gd` loads `seattle.tscn` and never `v3/winter.gd`, and leaves `--light`
unset unless given. It is for the V10 to V16 waves: run it before and after a change, both routes, and `compare` the
two folders. It is still `descent.gd`'s launcher, with its scratch saves and its pilot, so it times the production
scene and settings but not a player's own start-up. `docs/V3-ROLLOUT.md`, "Handoff between agents", asks for a direct
production path once the wave work needs one.

What has run: `tools/test_v3_compare.py` (in `tools/test_tools.sh`, so in `tools/validate.sh quick`) checks the parser,
the comparison and the command line on fixture logs and against a stub Godot, with no GPU. On the Mac, V8 timed nine
`--production` passes and recorded stage 5 once on each route ("One look across Seattle", below). On `your-desktop`
(`D:\dev\skiattle`, RTX 4070 SUPER, Ryzen 7 5800X3D, Windows 11, Godot 4.7-stable Vulkan Forward+, commit `db20726`),
`SKIATTLE_WINDOW=fullscreen python3 -I tools/v3_compare.py --production` passed on 2026-12-14 with 1,800 `1920 × 1080`
frames per route and `0.00 m` position drift across all six checkpoints ("One look across Seattle", below). Stages 0 and 5
haven't been timed side by side with it yet. `report.md` and `report.json` are derived from the saved files, and `report` prints the same text again.

### Near-detail cells (V12)

`game/scripts/visual_cells.gd` decides which 64 m cells around the camera show near detail. It ships no detail of its own:
the winter trees (V13) and the street kits (V7), both below, register a provider each. `seattle.gd` attaches it as the map's
`VisualCells` node, and with no provider it runs no frames. `resort.gd` attaches it at the ski areas, with the winter trees
alone ("The winter pass", V16, below).

**Coordinates.** A cell is `Vector2i(floori(x / 64.0), floori(z / 64.0))` on the engine's world metres, counted from the
world origin; a point on an edge belongs to the cell on its +x or +z side. `cell_of()`, `cell_rect()` and `tile_of()` are
the one copy of that sum. 16 × 16 cells fill a 1,024 m tree tile: the test checks it against the manifest's 890 tiles and
`TreeCollision`'s origin, (-10240, -16384). `tile_of()` counts tiles from the world origin, where the `t_<i>_<j>` files
count from that corner, so add (10, 16) for a file's indices. `metadata()` is the header a data file keyed by cell has to
carry: `{"schema_version": 1, "cell_m": 64.0, "origin_xz": [0.0, 0.0], "units": "m"}`. `mismatch(header)` names the first
difference, and `add_provider()` refuses a provider whose header has one. A file that has a header of its own, as V14's
`index.json` does with its `format_version` and CRS origin, carries the four keys above under `grid`, and `mismatch()`
checks that dictionary (its message begins `grid:`) and ignores the file's other keys; a flat header is checked directly.
`metadata()` itself stays flat and at schema 1. 128 m cells, the task's alternative, were not tried.

**A provider** extends `VisualCells.Provider` and registers with `add_provider(&"trees", provider)`; `provider(&"trees")` returns it:

| Method | When | What it does |
|---|---|---|
| `metadata()` | on registering | Returns its data's header; the default is the contract itself |
| `has_cell(cell)` | on a plan, for each cell in the window and each one held past it | Answers from an index, never by a search |
| `build(ticket)` | a wanted cell's turn | Starts the work with the distant visual still up; answers once with `ticket.finish(payload, bytes)`, at once, frames later or from a worker thread. A null payload means nothing to show |
| `cancel(ticket)` | the camera left, in the middle of play, or the map did | Returns true if the build stopped. Otherwise it still has to answer |
| `activate(cell, payload)` | a finished build's turn | Shows the payload and hides the distant visual in the same call |
| `evict(cell, payload)` | past `unload_m`, switched off or the map leaving | Brings the distant visual back and frees the payload |
| `discard(cell, payload)` | a finished build nobody wants | Frees a payload that was never shown |

`load_m` (160) and `unload_m` (224) are the provider's own, up to 512 m. Every request has its own generation number, so an
old answer is thrown away even when the same cell has been asked for again. `request_replan()` makes the next update plan again
without moving the camera, for a provider whose `has_cell()` answers have changed (V13 loading its index, V7 a street kit); it
builds and takes down nothing itself, so other providers' cells stay as they are. A held cell whose answer has turned false is
let go at the next plan, however near it is.

**Two rules for a provider's teardown.** Leaving the tree calls `evict` and `discard` for every cell at once and cancels the
builds still running, so:

1. *Parent a provider's nodes under the `VisualCells` node, or free them with `queue_free()` in `evict` and `discard`.* A
   synchronous `free()` of a child of the map's root while `VisualCells` is in `_exit_tree()` frees a node the root is in the
   middle of leaving.
2. *A provider that starts `WorkerThreadPool` tasks waits for each one with `wait_for_task_completion()` in `cancel()` as well as
   in `activate` and `discard`.* A cancelled build is not always answered: when `cancel()` returns true, or the answer is a null
   payload, neither `activate` nor `discard` is called for it, and a task nobody waits for crashed Godot 4.7.2 on every quit
   (signal 11, 4 of 4) in the test until its fixture did. A `cancel()` that waits for a task whose answer is on its way returns
   false, and the answer then goes to `discard`. The test quits with eight 80 ms tasks in flight and a fixture that waits in
   `cancel()`: the node leaves the tree in about 250 ms, every task is waited for and every node made is freed.

Two cases of the second rule happen without the map leaving:

- *A task that answers null.* A build nobody cancelled can find nothing to show. Its cell is then held empty, and none of
  `activate`, `evict`, `discard` and `cancel` is called for it, not then and not as the node leaves. The provider keeps the task's
  ID and waits for it on the main thread itself: at its next `build()`, say, and for any left when the provider is freed.
- *`cancel()` in the middle of play.* It is called whenever the camera leaves a cell that is still building, not only as the map
  closes, and a wait in it holds that frame for the rest of the task. Keep tasks short and have them read
  `ticket.is_cancelled()`, which is already true when `cancel()` is called, and answer null early.

**The camera** is the viewport's active one, whichever that is, or the `target` a test sets. Cells are planned again when it
has moved 8 m. Its velocity, smoothed over 0.25 s, sets a second point 2 s ahead, at most 128 m, and cells round that point are
built too, after the ones round the camera. A move of more than 64 m plus 200 m/s of the frame's length is a jump and counts as
no speed: 100 m in one 60 Hz frame is a jump, 75 m over a 3 s hitch (25 m/s) is travel. A frame whose camera position is
NaN or infinite changes nothing (`bad_frames` counts it, and no cell is planned before the first good position), and its time
is counted in with the next good frame, so the velocity never reads the gap as speed. At most 5 s of it counts (`LOST_MAX_S`),
so a camera that comes back 2 km away after a minute has jumped.

| Budget, over all providers | Default |
|---|---|
| `max_resident`, cells held in any state; the nearest win | 160 |
| `max_pending`, builds unanswered or waiting to be shown, with cancelled ones still running | 8 |
| `max_builds_per_frame`, `max_activations_per_frame` | 2, 2 |
| `max_evicts_per_frame` | 4 |

When `max_resident` leaves out some wanted cells, the nearest are kept, and a cell already held is ranked 32 m (`HOLD_M`, half a
cell) nearer than it is, so a camera dithering over a tie keeps the cells it has: the test dithers 10 m over a tie with a cap of
10, and builds and takes down none in 73 plans (96 and 96 without the bonus). Held cells in the band from `load_m` to `unload_m`
are ranked the same way among the ones inside `load_m`, so the band still holds when the cap binds: with a cap of 28 and 3 cells
crossing `load_m` on each 10 m dither, none is built or taken down in 24 plans (71 and 72 when the band was ranked last). The
cells round the camera, those held ones included, come before the ones wanted only ahead of it.

**Off.** Detail needs shadows of Medium or better (High until V19). Each preset has its own tier, so Low goes without, and a custom
mix goes by its shadows. `SKIATTLE_NEAR_DETAIL=off` or `on` overrides that for one run, `set_mode()` in code. Turning it off
takes every cell down in that frame and leaves the distant visuals.

**Counters** are in `stats`: `resident`, `pending`, `draining`, `queued` and `resident_bytes` now; their peaks; `frame_touched`,
`frame_builds`, `frame_activations` and `frame_evicts` for the last update; totals such as `plans`, `builds`, `evicts`, `stale`,
`over_cap`, `jumps`, `camera_changes` and `bad_frames`; and `last_update_usec` and `max_update_usec`. `is_settled()` says when a
still camera's cells are all up, and is true at once while the node is off or has no provider, so a capture that waits on it
at Low doesn't hang.

What the test measured on an M3 Pro, headless, on 2026-12-12, with a provider whose cells are empty nodes that say they
weigh 1,000 bytes:

| Ride | Result |
|---|---|
| 1.8 km at 25 m/s, 2,816 cells with detail and then 20,816, the extra ones far off | The same both times: 223 plans in 4,244 updates, 4.0 cells touched an update, 80 in the largest plan, 38,000 bytes at the peak. About 6 µs an update each, 0.09–0.18 ms at worst over four runs |
| Across a tile's corner and back, round it and a 5.7 km jump, each build 7 updates late | At most 52 cells held, 8 pending and 32 queued; the cells up 34 updates after the jump |
| At 25 m/s, builds start | Up to 210 m ahead and none behind, either way |

Known limits:

- **The times are the manager's own,** with empty cells. "Winter trees" (V13) and "Street kits" (V7), below, have what a real cell
  takes to build, and "One look across Seattle" (V8), below, what they cost to draw. V8 rode with both kinds up and kept the defaults.
- **Height doesn't count.** Distances are in plan, so a free camera 500 m up loads the cells under it as a skier would.
- **No spectator camera exists yet.** The test swaps three plain cameras in the viewport, not the game's own.
- **A provider that never answers keeps its place** in `max_pending`. `draining` shows it.

### Winter trees near the camera (V13)

On Medium, High and Ultra, `game/scripts/winter_trees.gd` draws the lidar trees round the camera as winter crowns:
snow-laden conifers and snow-dusted bare broadleaves, three shapes of each. They were the V3 study's (`game/v3/forest.gd`) until V19 built them again of scanned boughs. It is a provider on the
near-detail cells, registered by `seattle.gd`, so every wood, park and street tree in the city gets them and no course is
needed. The ski areas' trees have them too ("The winter pass", V16, below). Low draws the trees past the crowns' reach, V19's cards, at every distance.

**The same trees.** A crown wears the transform the pipeline gave its tree, so foot, height, crown width and yaw are the
kilometre tile's. Nothing is planted. A tree's stable ID is its tile, its kind and its place in that kind's `.bin` file, and
its shape comes from a hash of its foot, as in the study, so it is the same tree on the way back. `TreeCollision` is neither
read for this nor changed: its cells, trunks and boughs at Interlaken are the same with the crowns up and without them.

| Level | Drawn | Conifer | Broadleaf | Shadow |
|---|---|---:|---:|---|
| Detailed crown | to 80 m, gone by 100 m | 2,354 | 3,156 | none |
| Middle crown | from 80–100 m to 150–180 m | 684 | 796 | to 165 m, for both |
| The tile's card, a photograph of the crown (V19) | from 150–180 m out | 2 | 2 | past 165 m |

`game/scripts/tree_crowns.gd` makes both crowns. A fir is a trunk with 104 boughs round it, each a card of scanned needles that bends under its snow and folds along
its stem like a roof, with a second one hanging from it so that it has a side. A broadleaf has a trunk, forks and branches of real thickness that end in cards of twigs.
The middle crown is the same walk with 64 boughs and fewer bends, so the change between them moves nothing. **The shadow budget** follows from that:
the middle crown casts for both, at under a third of the detailed one's triangles, and the detailed crown casts none.

**The change from level to level** goes by each tree's own distance from the camera, height included. Across a band the two
drawings share the tree's pixels by a dither (blue noise, which moves on each frame where frames are averaged, V19), one taking exactly those the
other leaves, so their shares always add up to one tree. `shares()` in GDScript and `shaders/tree_levels.gdshaderinc` hold the
same sum, and the script sets the shader's distances. A cell is built 196 m out and kept to 240 m, past the last band, so when
it comes up or goes the camera is too far off for any of its trees to look different. A map with thicker woods can shorten all of these together
(`attach()`'s `at_reach`; Crystal does, "The winter pass", V16).

**The distant tree stays until its crown is there.** No tile's `MultiMesh` is ever written. Each tile's node carries a 16 × 16 bit
mask of its 64 m cells, in four instance uniforms of `shaders/tree_tile.gdshader`, and the shader leaves a marked cell's trees
out of the tile inside the far band. `activate` adds the crowns and sets the bit in one call; `evict` clears it and frees them.
A cell that isn't built is not marked, so its trees are the tile's. The first mark in a tile puts that shader on, and the
last one leaving gives the tile its own material back, so Low and a map on its way out have the plain cards.

**The work.** The crowns' meshes (about 30 ms of work) and each tile's trees sorted by cell (4.8 ms for the fullest, 4,519
trees) are made on worker threads from the files beside the tiles, the first time a plan asks. `has_cell()` is a table
lookup, and answers no until they are ready, when the provider asks for a new plan. At most 8 tiles stay indexed. A cell's own
build has no task: it slices the sorted buffer into at most 12 batches, and reads the height and slope of the ground at each tree for the shader to stand it on (V19). Each batch has the box of its own trees, which the camera
and the shadow cascades cull by, and it goes a band's end past that box. The `WinterTrees` node under `VisualCells` owns the
tasks and waits for each one before it leaves the tree.

What `test_winter_trees.gd` found, headless, on 2026-12-12, with the crowns before V19's:

| Standing at | Trees within 300 m | Cells, trees with crowns | Batches | In reach before the frustum: detailed, middle, triangles | Middle crowns that cast |
|---|---:|---|---:|---|---:|
| Interlaken | 1,210 | 42, 789 | 462 | 61, 158, 1.38 M | 0.38 M triangles |
| Kinnear Park | 939 | 43, 522 | 386 | 47, 121, 0.54 M | 0.25 M |
| First Hill's street trees | 821 | 43, 503 | 328 | 52, 127, 0.68 M | 0.24 M |
| The densest conifers, off every course (6816, -12384) | 1,521 | 45, 1,090 | 348 | 60, 137, 4.10 M | 0.53 M |

With one box for a whole cell, as first built, 92 detailed and 187 middle batches were in reach at Interlaken.

Along the Interlaken ravine's line and back at 40, 25 and 25 m/s (16,093 updates), each of 1,802 cells up or down wrote one
mask, in its own tile and no other, with the camera never nearer than 180 m. At most 4 tiles were marked. The cells, trees,
batches, bytes and nodes were the same after the second and third loop: 55 cells, 668 trees, 480 batches and 64 kB of
transforms. A still camera writes nothing. The slowest updates of three runs took 0.8 to 6.5 ms on a busy machine.

A display run on the M3 Pro (High, 1920 × 1080, a still camera, 2026-12-12, other work on the machine, one box a cell) compiled the
shaders with no error. With the crowns on, what it drew went from 97 to 258 draws at Interlaken and from 71 to 154 in the densest
conifers; the shadow passes went from 315 to 1,060 draws and 8.5 to 9.8 M triangles, and from 173 to 323 and 4.2 to 4.8 M.
Frames there sat at 6.9 ms, the display's 144 Hz cap, with the crowns, without them and without the dither, in 28 of 32
short samples; the other four took 8.3 to 9.5 ms. In an earlier and busier minute the same views took 15.7 to 19.3 ms with crowns and 6.9 to 16.6 ms without. Neither is a benchmark of a moving run.

The V3 study plants its own crowns from its stage 2 on, so `v3/winter.gd` calls `WinterTrees.detach()` first, which waits for the
tasks still running and leaves nothing behind.

Known limits:

- **After a jump the crowns come in over about 22 updates** (a third of a second), 2 cells an update, and near trees change
  in view. A ride up to 40 m/s never shows it.
- **A scope's zoom doesn't count.** The levels go by distance, so a tree 200 m off is the tile's mesh through the biathlon scope too.
- **Batches are small,** 3.4 trees each at Interlaken: each holds one shape in one cell, for culling.

### Street kits (V7)

Near the camera, Seattle's plain walls get shop fronts, porches, fire escapes, balconies, signs, street lamps and roof pieces.
`game/scripts/street_detail.gd` registers them with the near-detail cells above, and `game/scripts/street_kits.gd` works out
what stands where. The shapes and colours are V3's (`game/v3/street.gd`); the places come from V14's street sites and the
windows from V5's `facade_layout.gd`. The walls stay whole and each piece stands in front of them, so past the cells, on Low and
Medium, or without the data, a street shows V5's facades as before. It adds no collider.

**What a site gets**, dealt a tile at a time in the order of the sites' names, so it never depends on which cells are up:

| Piece | Where |
|---|---|
| Shop front: café, bookshop or hotel | OSM `retail`, `commercial`, `hotel`, `office` or `restaurant`; an untagged building on a busy street (tertiary or above, pedestrian or living street) with 350 m² of roof or more; apartments there with 600 m². All the `retail` sites and 65 % of the others. Whole bays, 2.9 to 8 m wide. A stretch's neighbours on its wall have another style |
| Door with steps and a porch, or a canopy on braces | One for each house (tagged, or untagged with 70 to 350 m² of roof) and apartment building, at its flattest site, between two windows, up to three steps of 0.19 m |
| Fire escape, balconies | Over a front or a canopy on 70 % of the walls with punched windows, where the roof is known, at most six floors of them. On brick 45 % have a fire escape, whose platforms hang under two windows, and the rest balconies, each under one |
| Sign | V3's CAFE, BOOKS and HOTEL, where the wall holds it and its outer edge is 0.5 m short of the kerb. An office or a shop by its tag gets no HOTEL |
| Street lamp | 0.6 m behind the kerb, 24 m or more from the next, 3 m from a course's line and 0.9 m from the middle of a mapped sidewalk |
| Roof | Parapets, and one of paired chimneys, a plant room, or one with an aerial, inside the roof's free circle. A house has a chimney and a vent |

An `uncertain` site gets nothing at its foot, only a parapet, and one whose roof is in another tile keeps its front and loses
what stands above it. Foundations go 0.3 m under the lowest ground a piece stands on. Nothing but a lamp reaches past the 1.6 m V14
found clear unless it is over 2.1 m up ([PROWAG R402.2](https://www.access-board.gov/prowag/technical.html) asks 80 in,
2.03 m). Over the city that deals 11,225 shops, 122,640 doors (one is left out where the ground is too steep for its steps) and
36,698 lamps, 5.4 million pieces of which a camera has 3,000 to 28,000 round it.

**Draw calls.** A cell is at most six `MultiMeshInstance3D` nodes: painted boxes, fine boxes, glass, snow, letters and roof pieces.
Each tint is an instance colour, so a paint costs no batch; V3 made 23 on James Street. Of the 51,280 cells 37,817 need five,
3,637 six, 9,241 fewer and 585 have nothing to show and give their place back. Each batch fades out at its own distance over the
ground: the fine boxes from 70 to 100 m, snow and letters from 90 to 130 m, and the painted boxes, glass and roof pieces from 120 to 160 m.
A cell is first built as its edge comes within 160 m, so every piece fades in from nothing. The distance is to the middle of a
batch as seen from a viewer 20 m over the ground under it (`VIEWER_M` in `street_detail.gd`), who stands nearer a tower's roof than one
on the ground. So from 20 m up a tower's roof pieces go as far off as its shop fronts. From lower down they go sooner, the more so the
taller the tower: for the chase camera 2.5 m over the street, pieces 113 m up fade from 104 to 148 m by the same sum, still after the
fine props. (Until V8 the sum took half the batch's own height for its height over the ground. The pieces of a roof 113 m up were
then down to 10 % from 86 m away, with the fine props at its foot still whole. V8's first fix measured from the ground, and a camera
45 m up along James Street then met the roof pieces drawn whole, 1.000, as their cell came up.) A camera higher than 20 m is a known limit:
at the 160 m a cell first comes up, one 45 m up sees a batch whose middle is 113 m over the street about a third drawn
(`(far − d) / (far − near)` with the slants from 45 m up and from 20 m up: 0.34, by arithmetic and not by a flight), and a taller one
more: 0.74 at 200 m, and whole from 257 m. The 45 m flight along James Street below drew none of any batch at arrival, since its cells came up 166 m or
further off. Only the painted boxes and the roof pieces cast shadows.

**What a camera has round it**, at `load_m` 160, still, headless:

| Place (x, z) | Cells | Pieces, most in a cell | Draw calls, before shadows and fading | Lamps | Buffers |
|---|---|---|---|---|---|
| James Street (60, −780) | 29 | 14,552, 2,241 | 156 | 37 | 0.93 MB |
| Houses on Capitol Hill (1806, −2850) | 25 | 3,341, 750 | 107 | 25 | 0.21 MB |
| A junction downtown (−460, −1685) | 30 | 28,023, 2,240 | 179 | 46 | 1.80 MB |
| The edge of Cal Anderson Park (920, −2345) | 26 | 7,385, 1,026 | 121 | 41 | 0.47 MB |

The cells' cap of 160 is shared with the winter trees (V13). With both up these places hold 76 cells at most, and none is left out.
Moving, the two hold at most 110 (V8, below).

The fullest cell of the city has 3,663 pieces. Moving, the cells ahead are up too: from the junction to the houses on Capitol Hill,
2.5 km at 25 m/s, at most 46 cells, 41,892 pieces and 2.7 MB at once. The cells' update takes 9 µs of a frame at the median, 0.13 ms
at the 95th percentile and 0.65 ms at worst, and 1.4 ms at worst back the same way at 40 m/s. The nine cells round the
camera were up in every frame of both, and no build was called off.

**Rides.** The city's 21 runs on skis and on the board, recorded with `SKIATTLE_NEAR_DETAIL=on` so that the kits stream round every rider,
are byte for byte the traces from before them (`tools/ride_trace.sh diff`), and all 42 pass.

**Building a cell.** `has_cell()` reads a bit of the index's masks in memory, 160,000 of them in about 65 ms, and opens no file. A
worker thread parses a tile's file once and deals it, 40 ms on an M3 Pro, and the last six tiles are kept. A cell's pieces then take
0.2 ms on average and 3.7 ms at most. `cancel()` waits for the worker, so a camera that jumps while a tile is being read can hold a
frame for the rest of it: 32 ms at most over 40 jumps three frames apart.

**Lights.** Windows, signs and lamp heads glow by one uniform on two shared materials, and the nearest lamps get a real light
from a pool of `LAMP_CAP` (8) `OmniLight3D` nodes, without shadows, 11 m in range and only within 70 m. A light fades in over the last
14 m, or as its lamp becomes one of the nearest eight. They are on at the blue hour alone, as in V3: the morning's sun is bright
enough without them. The node takes its light from the map's `CityLight` ("Seattle's light", below), which signals `lit` at each
change of the setting. While a study holds the map's day, that is day, so the lamps stay off too. `set_lamps_lit(on)` sets them
by hand.

**In the V3 study** (`v3/winter.gd`) the kits stand down (`StreetDetail.stood_down`), since it builds a street of its own, and
come back when it leaves. The winter trees stay at its stage 1 and go from stage 2, where it plants its own.

Known limits:

- **Looked at in stills and in two rides,** not in every street: "One look across Seattle" (V8), below, has the views and the
  frame times.
- **The lamp cap is a choice.** The task asks for one timed at a dense junction. None of the four places above has more than
  eight lamps in reach.
- **Trees, poles and cars aren't looked at** (Street sites, above), so a crown can hide a sign.
- **Most buildings are untagged,** so their street and their roof's area say what they are, and a warehouse on a busy street can
  get a café. There are three shops and three words for all of Seattle.
- **Tiles are dealt apart,** so two shops or two lamps each side of a 1,024 m tile's edge don't know of each other.
- **On a wall that bends,** a front is laid on the windows at its site's middle. 13 of 36,125 dressed sites sampled over the whole
  city have an edge of theirs in a drawn window, mostly where a tower stands flush on its podium with windows of its own.
- **V3's windrows, wires, cars, benches and curb trees aren't here.** The trees are V13's.

## Graphics settings

**Settings: graphics and sound**, under the run picker, sets the window and the look (`scripts/settings.gd`, the
Settings autoload, and `scripts/settings_screen.gd`). A change applies at once and is saved in
`settings.json` beside `best_times.json`. With no file, or one that isn't a settings file, the game starts
on High, and a setting the file gets wrong takes High's value. Everything is applied at run time: the
window and the 3D viewport when a setting changes, and each map's sun, shadows and environment as the map
loads, Seattle and the three ski areas alike. Each map gets its own copy of `assets/environment.tres`
(`scripts/city_light.gd`). Neither the scene files nor that file, on disk or as the maps share it, is ever
changed, so `build_scene.gd` and `build_resort_scene.gd` build what they always did.

| Setting | Choices | |
|---|---|---|
| Window, resolution, vsync | windowed at 1280×720 to 3840×2160, fullscreen, exclusive fullscreen | Fullscreen draws at the screen's own size, which on a Retina screen is far over 1080p. The HUD scales with the window |
| Render scale, upscaler | 50, 59, 67, 77, 100 %; bilinear, AMD FSR 1 and 2, MetalFX spatial and temporal | The 3D image's resolution and how it is scaled up to the window. MetalFX needs Godot's Metal driver, the default on macOS |
| MSAA, TAA, screen-space AA | off to 8×; off, on; off, FXAA, SMAA | |
| Shadow quality, distance | Low to Ultra (below); 1 to 5 km | The snow's surface, the near trees and kits, the tracks and the rooms follow it too: every choice but Low has them |
| Ambient occlusion | off, low, medium, high | Godot's SSAO over 2 m (an eave, a deck over the street, a crown over the snow), fading out from 50 to 300 m. It darkens the sky's light, not the sun's |
| Indirect light | off, on | Godot's SSIL: light off sunlit snow and walls onto what faces them |
| Contact shadows | off, on | Short shadows traced on the screen, where a thing meets the ground ("The rendering pipeline", below, as are the next four) |
| Reflections | sky only; the screen at half size; the screen | On water, glass and wet or polished surfaces |
| Haze | simple, full, full and lit by lamps | Godot's fog; the air worked out by height; the same with a halo round each street lamp |
| Bloom | off, on | |
| Motion blur | off, low, high | Half of a 1/144 s shutter's, or all of it |
| Light | day, blue hour, morning, overcast | Seattle's alone (Seattle's light, below) |

| Preset | Low | Medium | High (the default) | Ultra |
|---|---|---|---|---|
| 3D resolution | 67 %, FSR 1 | 100 % | 100 % | 100 % |
| Anti-aliasing | FXAA | 2× MSAA and TAA | 2× MSAA and TAA | 4× MSAA and TAA |
| Shadow cascades | 2 over 1.5 km, the first to 300 m | 4 over 3 km, the first to 300 m | 4 over 3 km, the first to 60 m, blended | 4 over 3 km, the first to 24 m, blended |
| Shadow atlas, filter | 2048, hard | 4096, soft low | 4096, soft low | 8192, soft high |
| Contact shadows | off | off | on | on |
| Snow's surface, near trees, street kits, tracks, rooms | off | on | on | on |
| Ambient occlusion | off | off | medium, half resolution | high, full resolution |
| Indirect light | off | off | off | on |
| Reflections | sky only | sky only | the screen at half size | the screen |
| Haze | simple | simple | full | full, lit by lamps |
| Bloom | off | on | on | on |
| Motion blur | off | off | low | high |
| Light | day | day | blue hour | blue hour |

Every preset has the photographed skies, the scanned surfaces and the film curve. High's nearest cascade ends at 60 m instead of 300 m, so
on the same atlas the shadows round the skier are five times sharper, while the far cascades still reach
the hills 3 km off. Ultra's twice-as-wide atlas and 24 m first cascade make them five times sharper again. The sun is a point on every preset. Until V19
Ultra gave it its real width of 0.53°, for which Godot looks for what blocks it across the depth of the whole map, 28 m to either side at 3 km, and the shadows of trees and riders were blurred away.
What each preset costs is under "The rendering pipeline (V19)", below. V8's and V15's tables are of the picture before it.

**The sun** stands where NOAA's solar calculator puts it (`scripts/sun.gd`: NOAA's equations, after
Meeus, with its refraction) on 20 Feb 2027 at 14:00 PST, the date and hour the pipeline already uses
(`config.SUN_ALTITUDE_AZIMUTH_DEG`): over the Space Needle, 27.81° up, from 207.11°. The maps' −z is UTM
zone 10's grid north, 0.48° east of true north at the Needle (grid convergence, Snyder, Map Projections:
A Working Manual, 1987), so on the map the sun comes from 206.63°, 0.42° off where the scene builders
point it. Each ski area is lit from its base lodge at the same date and hour: Baker 26.51° up from 207.52°
(206.53° on its grid), Stevens 27.31° from 208.40° (206.99°), Crystal 28.14° from 208.20° (207.09°).

### The rendering pipeline (V19)

V19 rebuilt how every map is lit, shaded and photographed: skies from photographs light it, scanned surfaces cover it, and the picture goes through
a camera's own steps: haze, motion blur, bloom, a film curve and temporal anti-aliasing. It changes no height, collision or ride. The look it goes for is the
game's own shapes in real light, not a photograph. The sections after this one describe the layers it took over (V5 to V16);
where V19 changed one, this section has how it is now.

**The sky lights everything.** `pipeline/58_skies.py` bakes five of Poly Haven's 8K "pure sky" photographs, one for each of Seattle's lights and
one for the mountains, into `game/assets/sky/`. Each is turned until its sun stands at the game's azimuth and its elevations are bent until it stands at the game's
height (27.81° by day). The disk comes off, since the game's `DirectionalLight3D` is the sun. Each is scaled until a level white surface under it has
a radiance of 1, so one energy means the same light in every sky. Godot filters the picture into the ambient light and every rough reflection;
below the horizon the light sees snow, at an albedo of 0.42 (aged snow's 0.8, Warren 1982, less the half of a town that is wall, street or shade), which fills the undersides of eaves and boughs.

| | Day | Blue hour | Morning | Overcast | Ski areas |
|---|---|---|---|---|---|
| Sun's energy, colour | 3.6, warm white | down | 3.6, orange | 0.25 | 3.8, warm white |
| Radiance of level white under the sky | 0.62 | 0.20 | 0.62 | 0.90 | 0.60 |
| Exposure, AgX | 0.75 | 1.08 | 0.80 | 0.80 | 0.72 |
| Haze at sea level, per metre | 0.000020 | 0.000032 | 0.000036 | 0.000100 | 0.000008 |

With the sun 28° up that puts a quarter of the day's light on level snow down to the sky, near the fifth that Bird and Hulstrom's clear-sky model
(1981) gives. The film curve is AgX (Troy Sobotka's, as Godot ships it) in every light; `environment.tres`'s filmic curve and the procedural and physical skies are no longer used, and the
Sky setting is gone.

**The surfaces.** `pipeline/59_surfaces.py` packs nine of Poly Haven's scans (two bricks, concrete, sandstone, plaster, plank siding, rock and two barks, 1,024 px each) into two
texture arrays: how much brighter or darker each point is than the material's mean, and its normal and roughness. A material multiplies its own
colour by the first, so one scan serves every brick building in its own red. Snow, sea and mountain gullies are made there too, as height fields with their slopes.
`shaders/surface.gdshaderinc` reads them for everything:

| What | How it is drawn now |
|---|---|
| Buildings (`building.gdshader`) | Scanned walls, a room behind each near pane, coated glass by its real reflectance, streaks, joints and snowy sills. Towers have frames of pale stone, metal or concrete by lot. Over 25 m the bays are fitted between a wall's own corners (below). Shop windows have goods, shelves and lamps behind them, and drawn blinds and curtains glow from a lamp to one side |
| Everything modelled in plain colour (`look.gd`, `painted.gdshader`) | Landmarks, bridges, piers, lifts, features, markers and the helicopter: the scan that suits the colour, snow with grain on what faces up |
| The landmarks' own facades | The same walls and windows as the city's. The Space Needle's legs are three pairs of beams (`needle.gd`), where the lidar's outline had an elevator car and trees in them |
| Trees (`tree_crowns.gd`, `tree_crown.gdshader`) | Boughs and twigs cut out of `pipeline/60_sprays.py`'s pictures (Poly Haven's fir sprigs, and bare twigs drawn there), lit through and from behind, with snow on the boughs that crumbles at its edge into dusted needles. Limbs bend and fork in curves and trunks spread into roots, in scanned bark whose grain runs up them. The pipeline sets a tree's foot 0.3 m or more under the lowest ground round it, so each trunk is stood on the snow it is drawn in, along its slope, with snow banked against it up to a slope of some 40° |
| Trees from 150 m out (`tree_tile.gdshader`) | One card each, which shows a photograph of the near crown from that side, 8 sides at 3 heights (`tools/bake_trees.gd`), with its normals. The change at 180 m barely shows |
| The Quad's cherries (`blossoms.gd`) | 28 branching crowns in blossom at OpenStreetMap's trunks, and petals on the snow under them |
| Water (`water.gdshader`) | Four sizes of wave, each at its own speed, with what is too small for a pixel kept as roughness (slopes after Cox and Munk 1954), and the skyline and shore reflected on the screen |
| Mountains (`backdrop.gdshader`) | Gullies, stands and clearings between the mesh's points, 150 to 600 m apart, snow that slides off what is steep, and the last red light on the peaks at the blue hour |
| Ski areas' buildings (`lodges.gd`, `lodge.gdshader`) | "Baker's lodges" and "The winter pass", below |

**The snow** keeps V10's mask, glints and light. V19 adds: wind-worked form at two scales, whose normals fade by the pixel's size; grain laid from three sides on slopes over
28°, since Terrain3D turns its picture of the snow one 2 m square at a time and each square's edge showed (`enable_projection` is off while the snow is on);
glacial till where a bluff is too steep to hold snow (over 53 to 65°); brick, petals and forest litter where the exporters paint them; and the ski areas' ploughed roads. The
same grain covers roofs, decks, piers, lodge roofs and the street kits' heaps. The sun and the lamps show all of the grain's relief and the sky two fifths of it, since skylight
goes into the pack and comes out centimetres away: lit in full by a blue sky on one side and a red one on the other, the snow at the blue hour came out in two colours of blotch. Where no sun falls the hollows
are shaded half as much again, for a rider to read the ground by. Both are choices by eye.

**Tracks** are no longer raised grooves. `snow_contact.gd` lays a flat card for each step at the height of the lips, and `shaders/snow_track.gdshader` follows each pixel's line of sight down into the
cut's cross-section, 6.8 cm deep with crumbled lips, and shades what it meets, with the lip's own shadow on the floor. The snow in a cut lights itself:
at an albedo near 0.9, a floor that sees 55 % of the sky is a fifth darker than flat snow and bluer, not half as bright.
A card stands on the triangle Terrain3D draws there and not on the smooth sheet `get_height()` gives, which are a hand apart on a hump, and on a roof, a pier or a banked turn on the face a ray meets. Down a pitch of 22° or more the chase camera skims the snow, so within
1.8 m of the lens the cut grows shallow and fades out. Thrown snow between the camera and the rider thins to an eighth over their back: a board throws its plume straight at the camera, and at 77 km/h it hid the rider.

**The camera's steps,** in order. `scripts/lens.gd` is a `CompositorEffect` that runs those marked * as compute shaders.

| Step | What it is | Presets |
|---|---|---|
| Contact shadows * (`contact_shadow.glsl`) | 14 steps from every pixel toward the sun through the depth the camera sees, for what the shadow map is too coarse for: a ski on the snow, a sill, the foot of a trunk. Every material multiplies the sun by it | High, Ultra |
| Ambient occlusion, bounced light | Godot's SSAO, and SSIL on Ultra. Godot 4.7's leaves the last column of pixels black at every quality, so the air's step writes the column before it to both | High, Ultra |
| Reflections | Godot's screen-space reflections: 32 steps at half size on High, 96 at full size on Ultra. What is not on the screen comes from the sky | High, Ultra |
| Air * (`air.glsl`) | Haze that thins with height and clear air that scatters blue (Rayleigh's wavelength to the −4, Bucholtz 1995), each integrated in closed form along the line of sight. What it adds is the sky's own colour on the horizon that way round, so the last ridge fades into the sky behind it, with a glow round the sun (Henyey and Greenstein 1941). Low and Medium have Godot's fog in the same colours | High, Ultra |
| Street lamps' halos (in `air.glsl`) | The light each of the 24 nearest lamps within 150 m scatters toward the camera out of the cold air, in closed form (after Sun, Ramamoorthi, Narasimhan and Nayar 2005), which fades over the last 40 m. 0.3 ms on James Street at the blue hour | Ultra |
| Motion blur * (`motion_blur.glsl`) | A shutter open for 1/144 s, from each pixel's own velocity (McGuire et al. 2012). The rider moves with the camera and stays sharp. High draws half of it, Ultra all | High, Ultra |
| Bloom | 4.5 % of the light spread over six sizes, with no threshold, as a lens does it: only what is far brighter than the picture shows a halo | Medium up |
| Film curve | AgX | all |
| Anti-aliasing | Temporal, over 2x MSAA, or 4x on Ultra. FXAA on Low | Medium up |

**Where the picture is averaged over frames, nothing may jitter.** Twigs, crowns that change level and clouded peaks are cut out by blue noise that moves on each frame (void and cluster, Ulichney
1993; `dither.gdshaderinc`). Terrain3D's mesh stays under the camera by jumping a cell at a time, which Godot took for motion of the ground: the snow smeared for two frames in every eight at 50 km/h.
`snow_surface.gd` now tells the shader where the mesh jumped from.

**Windows between corners, and under the roof.** V5's bays count from the world's origin, so a corner could cut a window. `meshkit.wall_spans()` now writes into UV2 of every building over 25 m
how far each vertex is from its wall's right-hand end, with the wall's width and number, and the shader fits a whole number of bays to it. Lower buildings
keep V5's grid, which the walker climbs. V5's floors count from the ground up, so the roof cut through the top row on most houses and mid-rises: `building_id.punched_alpha()` now writes the last floor that fits
under the roof, with 0.25 m over its heads, into the wall's vertex alpha, and the wall above it is blank. A city built before V19 needs `50_export_engine.py --buildings-only` (about 1 min) and an import; until then its walls draw as they did.

**Jumps, banked turns and stadiums.** The features `features.gd` builds had one flat colour. `look.gd` gives them `shaders/feature.gdshader`: the ground's own snow on what is ridden, steel, and a scaffold of tubes, drawn into the wall,
under a ramp. A banked turn is a twisted sheet of long strips, two triangles each, and lit flat they made it striped, so its drawn copy's normals run smoothly over every fold under 35°; what is ridden is the same mesh as before. The three stadiums' bowls came from the lidar as one bare
surface: `shaders/stands.gdshaderinc` puts rows of seats where it slopes, and decks with parapets, columns, doors and lamps where it stands. T-Mobile Park's seats are snowed on, and the other two keep dry ones under their roofs.

**Map-wide meshes are cut into tiles.** All of Seattle's bridges are one mesh of 622,920 triangles, and the mountains round each map one of 1.5 M. Godot culls and simplifies a mesh as a whole, and the camera always
stands inside these, so every pass and every shadow cascade drew all of them. `tools/godot.sh` now runs `pipeline/import_settings.py` before an import, which names `game/tools/cut_to_tiles.gd` in those models' `.import` files, and that cuts each into
tiles of at most 16,000 triangles with levels of detail of their own: 96 for the bridges and 202 for Seattle's mountains. Every triangle is kept, and the bridges' collision shape is the same face for face. It also ended a fault: Godot had packed the bridges' vertices to
1/65,536 of the mesh's 33 km, up to 25 cm off the deck the physics rides on. On James Street the view went from 4.55 to 2.76 M triangles and the shadows from 6.21 to 3.83 M.

**What it costs.** GPU time of a still camera on an RTX 4070 SUPER (`your-desktop`) at 1920 × 1080, median in ms, by day, when the sun's shadows make every preset dearest:

| Preset | James Street | Interlaken ravine | Kerry Park |
|---|---:|---:|---:|
| Low | 0.83 | 0.96 | 0.86 |
| Medium | 2.38 | 2.76 | 2.14 |
| High | 4.30 | 4.87 | 3.42 |
| Ultra | 6.17 | 7.01 | 5.54 |

Cutting the map-wide meshes into tiles (above) took 0.65 to 1.15 ms off every one of these.

**Making it again.** `make look` runs the four steps that make the pictures (`58` to `61`), which are in git: about 3 min once the sources (some 600 MB) are fetched. The far trees' pictures are
taken in Godot, on a display, and must be made again after a change to the near crowns.

Known limits:

- **The Mac hasn't been timed or looked at.** V8 measured the same ride at 8.9 ms there and 2.75 ms here, 3.2 times as long. By that ratio High would take 11 to 16 ms on the owner's M3 Pro at these three places and Ultra 18 to 22, against 16.7 ms for 60 frames a second.
- **The Compatibility renderer** has no compositor, so it gets Godot's fog and none of the steps marked *. It hasn't been looked at.
- **Reflections and contact shadows know only what is on the screen.** A tower that leaves the picture leaves the water with it.
- **Low is the plain game.** It has the skies, the scans, the haze's colours and the film curve, and none of the snow's surface, near trees, tracks or rooms, so its forest floor is the painted green.
- **Near conifers show their cards** at four times' zoom, as pads of needles. From the chase camera they read as boughs.
- **Bare twigs close to the camera break up into grain** while they rush past: they are finer than a pixel, cut out by noise, and averaged over frames that have moved on.
- **A low building's corner can still cut a window,** since its bays count from the world's origin, and the walker's holds go on up the blank wall under a roof.
- **The stadiums' stands have ragged edges,** where the lidar's outline of the seats is.
- **Tower roofs are bare** but for V7's roof pieces near the camera, and walls meet the snow in a hard line where no kit stands.

### Seattle's snow (V10)

On Medium, High and Ultra, Seattle's ground wears the snow of the V3 descents on every run and in free-ride: fine grain, broken
wind ridges, glints and light that comes back blue from inside the pack. Low keeps the plain ground the map was
built with. (Medium has had it since V19, which also drew the surface again: "The rendering pipeline", above.) `scripts/seattle.gd` attaches one `scripts/snow_surface.gd` as the map loads when the preset asks for it
(below). It has Terrain3D write out the shader of the `Terrain3DMaterial` the terrain wears, and splices
`shaders/snow.gdshaderinc` and `shaders/snow_light.gdshaderinc` into it. The pattern is fixed to world
coordinates, so it runs through Terrain3D's region edges, and each layer fades out before it falls under a couple of
pixels. Heights, collision and the scene file are unchanged. The material goes back to how it was when the map closes, or
at once, with an error in the log, if a later Terrain3D writes a shader the splice doesn't fit. The terrain wears one material
object throughout, because Terrain3D builds its collision body again for another one ("The winter pass", V16, below). Every
instance of a map's scene wears the one material its file holds, so the script counts the surfaces on each material: the first
puts the snow on, and the last to leave puts back the shader and parameters from before the first, whichever leaves first and
even when its terrain has been freed already.

**Presets.** The surface follows the shadow setting: `Settings.SNOW_SURFACE_SHADOWS` is `["medium", "high", "ultra"]`,
so a custom mix of settings behaves the same whichever preset it began from (a
Low preset with High shadows has the snow, a High preset with Low shadows does not). `Settings.apply_map()` attaches
the surface on those tiers and, on Low, frees it, which puts the terrain's material back as it was (Terrain3D's own
shader, the parameters it had) in `_exit_tree()`. A preset change in the settings screen does this live; a surface attached
again starts from the `PARAMS` defaults. `v3/winter.gd` (the V3 descents, stage 5) wears the snow on every preset: it
attaches the surface itself and pins it, so `Settings` leaves it through a preset change until the study leaves, and takes a
surface it attached away with it unless the preset then wants one. The ski
areas follow the same rule ("The winter pass", V16, below). `game/tools/test_snow.gd` switches Seattle Low, Medium, High, Ultra, Low and High and checks
the material and its parameters each time, and that the collision body is the one the map loaded with.

**Where there is snow.** `pr_snow_mask()` reads the terrain's colour map, which holds the exporters' flat colours. Snow is
bright in all three channels and no warmer than grey, so the mask rises from 0 to 1 as the darkest channel goes from 0.38
to 0.52 (linear), and falls back to 0 as blue drops from 8 to 20 % under red. Both limits sit in the gap between the
colours below and are choices, not measurements.

| Snow's surface (mask 1) | Its own colour and shading, as before (mask 0) |
|---|---|
| Open snow, the groomed streets and runs | Too dark: forest canopy, the ski areas' rock and plowed roads, Red Square's and the Quad's brick and granite, the Statue of Liberty plaza's pavers, the troll's dirt, Drumheller Fountain's liner, Colman Dock |
| The greyed snow under leafless crowns (`BARE`) | Too warm: the beaches, the petals on the Quad |

`BARE` stands for snow with twigs over it, seen from afar. The ground there is snow when a skier rides it, so it takes the
grain and the light and keeps its grey. Edges blend over the 2 m between two vertices, as the colours do. A `light()` in a
Godot shader replaces the light of the whole material, so for the ground outside the mask `snow_light.gdshaderinc` repeats
the engine's own (Burley diffuse and GGX specular, from Godot 4.7.2's `light_compute()`).

On a display (M3 Pro, High, 1920 × 1080, 2026-12-12), eleven still views, nine in Seattle and two at Baker with the surface
attached by hand, compared with the map's own material:

- With the mask held at 0 the picture is the built one to the last rounding: every pixel within 1 of 255, but for a
  single pixel in each of two views (13 and 24 of 255).
- The V3 study (`v3/winter.gd`) now uses this surface with `pr_everywhere` at 1, which dresses every pixel as it did. Its
  eleven views match the old splice, every pixel within 1 of 255.
- On a beach on the Sound, at Red Square and beside Baker's road and rock, the sand, brick, granite, canopy, rock and
  asphalt stay as built and the snow round them changes.

**Repeating the mask-at-0 check.** `pr_snow_scale` multiplies `pr_snow` after the mask and `pr_everywhere`, so
`surface.set_light_params({"pr_snow_scale": 0.0})` gives the built ground's look through the spliced shader, with no edit
to a shader (the V3 study's `pr_everywhere` is scaled to 0 too). Compare that view with the same view on Low, which has
the map's own material, after a Godot or Terrain3D upgrade, since the `light()` for the ground outside the mask is a
copy of Godot 4.7.2's. Every pixel should be within 1 of 255. `apply_light()` leaves `pr_snow_scale` and `pr_everywhere`
as they are, so the check survives a change of light.

**Lamps.** The blue of light that has travelled through the pack tints a sun's terminator and the edge of its shadow. A
lamp's `ATTENUATION` is distance falloff, so `snow_light.gdshaderinc` applies that tint to a directional light only
(`LIGHT_IS_DIRECTIONAL`), and street lamps (V7) light the snow without a blue ring at the edge of their pool. The snow's
specular is scaled by `SPECULAR_AMOUNT`, as the ground's is.

Median frame times at four still views, 300 frames each, the map's own material and the snow in turn three times, with
other work on the machine (load 6.5 to 8.4). The middle of the three:

| View | High, as built | High, snow | Low, as built | Low, snow |
|---|---|---|---|---|
| James Street | 9.40 ms | 9.78 ms | 4.95 ms | 5.12 ms |
| Queen Anne's slope | 10.76 ms | 12.08 ms | 6.26 ms | 6.46 ms |
| A wooded slope in West Seattle | 11.32 ms | 11.67 ms | 7.27 ms | 7.17 ms |
| Snow filling the frame, from eye height | 11.56 ms | 12.52 ms | 5.99 ms | 6.49 ms |

The passes of one view differ by up to 1.5 ms, so read this as roughly 0 to 1.5 ms on High and under 1 ms on Low.
Metal gives Godot no GPU timer here. Moving rides are timed in "One look across Seattle" (V8), below. The "Low, snow" column is the surface forced
on for the measurement, which Low doesn't ship; it is what a custom Low mix with High shadows pays.

`set_light_params()` sets the glints, the grain and the tint inside the pack, and `apply_light()` picks one of `day`,
`morning`, `dusk` and `overcast`, the V3 study's values with `day` as `morning`. A light first resets the parameters
lights change to their `PARAMS` defaults, so going from a modified tint back to `day` restores it. The game picks it with the
light setting (Seattle's light, below). The ski areas' snow wears `day`'s values in every light. Known limit: the colour map's 2 m steps still show at the edge of a
plaza. (Roofs, decks, bridges and features have had the grain since V19, and the ski areas' roads an edge of their own.)

### Tracks and powder (V11)

On Medium, High and Ultra the player cuts tracks in Seattle's snow and throws powder off the planks, on every run and in free-ride.
V19 draws the cut and the puffs anew ("The rendering pipeline", above); where the tracks lie, stop and start is as here.
`scripts/ride_setup.gd` adds one `scripts/snow_contact.gd` to the `Ride` node. After each tick of the rider's it reads where
the rider is, the snow's normal, the speed, the steering and the brake, and writes nothing back.

**The cut.** Each step of a track is one flat card, on which `shaders/snow_track.gdshader` draws the trench. A
MultiMesh draws up to 12,000 of them, V3's count, each at least 0.22 m long: 1.3 km of a pair of
skis' track at the shortest, 2.6 km of a board's. V3 stopped when they ran out. This is a ring, and the oldest step makes room for
the newest. Two steps in a row are mitred to each other, by half the angle between them each, so a bend has no notch. The shader widens the floor and leaves the lips as they are, so one card serves every plank:

| Profile | Tracks | Width | Where it comes from |
|---|---|---|---|
| `ski`, `ski_skins` | 2, 0.35 m apart | 9 cm | `plank_size`, and the skis of `rider_figure.gd`'s `build()` |
| `splitboard_skins` | 2, 0.35 m apart | 12.5 cm | the same |
| `snowboard`, `splitboard` | 1 | 25 cm | `rider_figure.gd`'s board |
| `snowskate` | 1 | 21.6 cm | `rider_figure.gd`'s deck |

**Where it lies.** Each groove lies on the plane the rider stands on, not on the terrain's height: from the soles, round the
body's 0.3 m end to where it meets the slope, and down the safe margin it rides over the snow. So tracks follow bridges, piers,
roofs and kickers, and a side slope doesn't lift one ski's out of the snow. Measured against the collision under them on five such
surfaces, skis and board, the floors lie 0.004 m under to 0.030 m over it, for a lift of 0.025 m.

**The powder.** Each ski throws V3's plume: 55 soft puffs that live 0.32 s, faster and larger with speed, sideways slip,
steering and the brake. A board throws one, off the edge it slides towards. A landing throws a burst of 90, full size at
the 3 m equivalent fall height a rider crashes from. The burst's sizes are choices. A pause stops the powder in the air.

The sun and the sky light each puff (`powder.gdshader`, V19), so it darkens in a building's shade and glows with a low sun behind it.
The V3 study keeps its own powder, unlit.

**Breaks.** The track stops where no plank cuts snow: in the air and from the tick of a jump's pop, on water, in a grind or a
wall ride, in a crash and on foot. It also stops at a curb or ledge over 0.1 m. After a respawn, a helicopter drop, a lift, a walk or a change of
profile it starts again at the new place with the old powder gone. A respawn keeps the tracks already cut; the count
at the start of a run, a stage or a free-ride clears them.

**Presets.** The tracks follow the snow surface's own rule, `Settings.wants_snow_surface()`, so Low and any mix with
its shadows have none. A change of preset frees the meshes and particles at once, and going back to High starts with
none laid. The V3 study (`v3/winter.gd`) draws its own tracks from the same mesh and powder, and the game's stand down while it runs.

**The ride is the same with them.** `tools/validate.sh` rides First Hill to Smith Tower on skis and on the board through the
`Ride` node, with a respawn, with the tracks and again without: every number, flag and vector the rider holds is the same over
3,962 ticks. `test_runs.gd` takes the `Ride` node out, so the ride runs have no tracks. The emitters keep fixed seeds, since a
`CPUParticles3D` otherwise draws one from the game's random numbers at each restart.

The ski areas have the same tracks and powder ("The winter pass", V16, below).

Known limits: rivals, ghosts and other players leave no tracks. Whatever the rider
stands on that isn't water takes the cut, an indoor floor included. Its frame times are in "One look across Seattle" (V8), below.

### Seattle's light (V6)

**Light** on the settings screen picks one of four looks for Seattle, and each applies at once. `day` is the game as it
was. The other three began as the V3 study's (`v3/winter.gd`), and V19 lit all four again from photographed skies: "The rendering pipeline", above, has their suns, skies,
haze and exposure. High and Ultra
start at the blue hour, V4's choice of look, and Low and Medium in the day. `scripts/city_light.gd` holds them all.

| | Day | Blue hour (`dusk`) | Morning | Overcast |
|---|---|---|---|---|
| Sun | NOAA's, 14:00 | below the horizon at 254° true, where it sets on 20 Feb: no light, no shadows | 19.7° up from 109° on the grid | NOAA's direction, shadows half as dark |
| Rooms lit | none | 30 % at 1.5 | 5 % at 0.12 | none |
| Street lamps, shop windows and signs (Medium up) | off | on | off | off |
| Glints on the snow (Medium up) | full | 7 % | full | 10 % |
| Falling snow (High, Ultra) | none | none | none | 2,400 flakes |

**Presets.** The glints, the street kits' lamps and the falling snow (`Settings.LIGHT_EFFECTS_SHADOWS`, High and Ultra alone) follow the shadow setting,
as the snow surface, the near-detail cells and the window rooms do. The sky, the sun, the haze and the lit windows are every
preset's. Pick the blue hour on Low and the windows light up as flat panes, with no room drawn behind them: two values in the
facade shader and no draw call. The sun's shadows stay the preset's in every light.

**Saved settings.** The light is saved with the rest, and changing it makes a preset Custom. A file saved before V6 has no light:
it takes the light of the preset it names, so a saved Medium stays Medium and a saved High moves to the blue hour, and a
custom mix keeps the day. An unknown light in a file is treated the same way. `SKIATTLE_LIGHT=day|dusk|morning|overcast`
sets the light for one run, over the file's or `SKIATTLE_PRESET`'s, and saves nothing; a change on the screen in that run
saves only what it changed. `tools/bench.gd` and `tools/v3_compare.py --light` use it too.

**One environment a map.** Every map loads the same `assets/environment.tres`, and until V6 a setting changed on one map was
written into the copy they share. Now each map has a `CityLight` node holding a deep copy of it. Each change starts by
putting every property a light can touch back to the shared file's value, so day after any other light is the same day.
When the node leaves the tree the map's built environment and sun go back on.

**Falling snow.** One `CPUParticles3D` keeps a 36 x 12 x 36 m box of flakes over whichever camera the viewport is using, and 6 m
before it (the study's box is 12 m before its camera): the chase camera, the free camera, the rifle's scope or the helicopter's.
It keeps the world's axes, so flakes fall straight down however the camera tilts. It moves after the cameras have, collides with
nothing and casts no shadow. A flake is a soft round quad, 5 cm to where it fades out, unshaded and as bright as the overcast
sky at its horizon, so it shows against walls and trees and melts into the sky. None is drawn within 0.6 m of the lens, and they
fade in to 1.5 m. Inside a secret building there are none: `secrets.gd`'s `is_indoors()` looks straight up from the camera for a
ceiling of the building's own. The Underground's open ramps and the Space Needle's deck count as outdoors.

**The V3 study** asks the map to hold its day (`hold_day()`) before it lights anything, and gives the light back when it leaves.
Its environment, sky, sun, snow parameters and snowfall at stages 1, 3 and 5, in its three lights on Medium, High and Ultra, were the
same as on the commit before V6, read from a headless run of each.

Known limits:

- **The owner has yet to judge it,** nor the snow falling at speed. "One look across Seattle" (V8), below, has the stills in each light,
  the rider and the HUD read against them, and the frame times.
- **The morning isn't a time of day.** The sun's direction is the study's, chosen for how it rakes the streets. On 20 Feb
  the sun stands 19.7° up at about 9:27, from 132° on the grid, 23° further south (`sun.gd`).
- **The blue hour on Low has no street lamps.** They come with the street kits (V7), which it doesn't have, so
  the sky and the windows are all that lights a street.
- **Snow goes by where the camera is.** It falls under a deck or a bridge, and from inside a secret building none falls past the
  windows.
- **Flakes travel with the camera.** They drift past a skier at a standstill as at 20 m/s, with no streaks.
- **The ski areas keep their own mountain day and sky** whatever the setting. V16 brought them the snow, the tracks and the
  trees, and left the light.

### One look across Seattle (V8)

The parts above run together: facades and rooms (V5), the light (V6), street kits (V7), snow (V10), tracks and powder (V11), cells
(V12), winter trees (V13) and sites (V14). V8 rode and drew them at once, changed what clashed and measured the whole, **before V19 changed the light and most of the
surfaces**: its frame times, costs and stills are of that picture, and "The rendering pipeline" (V19), above, has today's. What it changed:

- **The powder follows the light** ("Tracks and powder", above).
- **Roof pieces go as late as shop fronts.** The cells ride below found towers whose roof kits faded before the fine props at their
  foot, and the first fix, measuring from the ground, left the roof pieces whole as a cell came up to a camera 45 m up. The fades are now
  worked out from a viewer 20 m up ("Street kits", above).
- **The HUD's bars and the survival arrow read against snow.** The bars wore the theme's translucent greys, which put the filled part
  2.1 to 2.7:1 off its track over Seattle's snow. WCAG 2.2 asks [3:1 of a graphic](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast)
  (1.4.11). A dark track, 80 % opaque, and a near-white fill (`paint_bar()` in `hud.gd`) make it 8.3:1 or more for progress, 4.6:1 for the boost meter and 3.6:1
  for health, over anything from black to sunlit snow to pure white (Color.WHITE), the most a bright morning's snow can reach. The arrow was 1.3:1 against the day's sky. It has the black line the
  labels have, 16.6:1 off its yellow.

**The rider was left alone.** Read at 7 points of the two rides in each light, 28 stills, the dark legs stand 3.0 to 7.6:1 off whatever
is behind them, street lamps and overcast sky included. The jacket stands 1.9 to 6.2:1 off it and the white helmet 1.1 to 3.6:1, so
the helmet alone can melt into the snow.

**Cells with both kinds up.** `test_one_look.gd` rides the two V3 routes at 30 m/s with the winter trees and the street kits in the one
`VisualCells`, then turns back on James Street 200 m past a cell's edge, and paces 12 m to and fro over that edge:

| | James Street, 1,327 m | Interlaken, 691 m | There and back | Four paces |
|---|---|---|---|---|
| Cells held at most, of 160 | 110 | 96 | 96 | — |
| Turned away by the cap | 0 | 0 | 0 | 0 |
| Cells built | 267 | 128 | 83 out, 61 back | 0 |
| Built a second time, and the nearest of them | 5, 210 m off | 4, 229 m off | — | — |
| Nearest a street cell came up, to its edge; the kits are gone by 160 m | 166 m | 165 m | 169 m | — |
| Nearest a tree cell came up; the crowns hand over by 180 m | 218 m | 206 m | 218 m | — |

The cap can't bind at these distances: were every cell in reach to have both kinds, the most would be 76 standing still, 111 at
40 m/s and 121 at any speed. So neither kind starves the other, and the defaults of V12 stand. The slowest update was 1.0 ms headless, and 2.1 ms in the
real-time rides below.

**What fades first.** Read from the nodes on both routes, from the street and from 45 m up: the fine props go first (100 m), then snow and letters
(130 m), then awnings, balconies, stairs and roof pieces (160 m). A near crown hands over to its tile's tree by 180 m, the tiles' trees
start to go at 1,300 m and the first building at 3,200 m, so no roofline goes before what stands on it.

**What shows as a cell comes up.** On the frame each cell of kits came up, from where the camera really was, the test works out how much of
each of its batches Godot draws. On James Street (113 cells came up) and in the ravine (40), the most of any batch drawn was 0.000, so every
piece arrives from nothing. Flown again along James Street 45 m up (113 cells), the most was 0.000 too, and the test fails over 0.5. The measure does see a pop:
with the allowance set to 0, the roof pieces arrived at 1.000 on that flight.

**Frame times.** One-minute rides of the production scene in real time, `tools/v3_compare.py --production --only-timing`, on an M3 Pro at
1920 × 1080 on 2026-12-13, with ordinary desktop apps open. Median, p95 and the worst ten seconds' p95 in ms, then Godot's static and
video memory in MB:

| Preset, light | James Street | Interlaken | Static | Video |
|---|---|---|---|---|
| High, blue hour | 8.9, 11.4, 11.5 | 9.4, 12.4, 13.3 | 2,814 | 3,677 |
| High, blue hour, again | 8.7, 11.4, 11.7 | 9.2, 12.1, 12.5 | 2,814 | 3,677 |
| High, day | 10.5, 12.8, 13.5 | 13.0, 15.3, 15.6 | 2,815 | 3,675 |
| High, overcast | 10.6, 12.8, 13.3 | 12.9, 15.1, 15.6 | 2,817 | 3,713 |
| High, morning | 11.5, 13.8, 14.6 | 12.3, 14.8, 15.6 | 2,816 | 3,712 |
| High, day, near cells off | 9.8, 12.2, 12.6 | 11.0, 14.0, 14.4 | 2,788 | 3,672 |
| Ultra, blue hour | 13.1, 15.5, 16.0 | 13.7, 16.5, 17.0 | 2,837 | 3,872 |
| Medium, day | 7.7, 10.1, 10.4 | 9.7, 12.1, 12.6 | 2,782 | 3,578 |
| Low, day | 5.0, 7.1, 7.1 | 5.9, 8.3, 8.4 | 2,781 | 3,438 |

High holds the 14 ms aim at the median and 16.7 ms at p95 on both routes in all four lights. At the blue hour it is level with the
V3 study's own runs (8.96 and 8.96 ms at the median). Ultra passes at the blue hour with one ten-second stretch at 17.0 ms; by day it doesn't (V15, below). The sun's shadows make the day
dearer than the blue hour, which has none. Loading took 10.6 to 11.2 s.

Counted frame by frame on six more High rides, by day and at the blue hour, 4 to 24 frames of each minute ran over 16.7 ms and 0 to 3 over
33.3 ms. The longest took 69 ms. In five of the six the longest came within 20 m of the start, and the others fell at different places each
time. The cells held 98 at most.

`tools/bench.gd`'s three stops the same night, p50 and p95 in ms and the most draw calls:

| | Medium, day | Low, day | High, blue hour | Ultra, blue hour |
|---|---|---|---|---|
| Downtown, from the bay | 6.8, 7.6 (411) | 4.0, 4.6 | 6.1, 6.8 (123) | 10.2, 10.8 |
| Kerry Park | 7.3, 7.7 (280) | 4.3, 4.5 | 6.6, 6.8 (128) | 10.7, 11.8 |
| Crystal's base (always day) | 7.6, 8.0 | 4.9, 5.4 | 9.0, 9.3 | 14.8, 15.3 |

On Windows (`your-desktop`: RTX 4070 SUPER, Ryzen 7 5800X3D, 24 GB RAM, Windows 11, Godot 4.7-stable Vulkan Forward+,
commit `db20726` on 2026-12-14, all data and outputs on `D:`):

- `SKIATTLE_WINDOW=fullscreen python3 -I tools/v3_compare.py --production` (High, `1920 × 1080`, preset default light) passed with
  `0.00 m` position drift and 1,800 frames per route: James Street 2.75 / 3.93 / 4.05 ms (median / p95 / worst 10 s p95, load 19.1 s,
  2,845 MB static, 3,647 MB video); Interlaken 3.12 / 4.43 / 4.53 ms (load 18.9 s, 2,843 MB static, 3,646 MB video).
- `tools/bench.gd` (1920 × 1032 windowed, vsync off) held 60 fps (`p95 < 16.7 ms`) on every preset and stop, with negligible thermal
  drift across the first and second Medium passes:

| | Medium, day | Low, day | High, blue hour | Ultra, blue hour |
|---|---|---|---|---|
| Downtown, from the bay | 2.65, 3.12 (409) | 1.81, 2.21 | 2.28, 2.73 (124) | 2.90, 3.44 |
| Kerry Park | 2.75, 3.14 (280) | 1.88, 2.23 | 2.37, 2.76 (128) | 2.96, 3.38 |
| Crystal's base (always day) | 2.34, 2.73 | 1.84, 2.20 | 2.93, 3.32 | 4.49, 5.06 |
| All stops | 2.64, 3.10 | 1.85, 2.21 | 2.42, 3.22 | 3.09, 4.73 |

**What each layer costs,** at three stills on High with one layer at a time turned off by its own control (`capture_look.gd -- --layers`). ms, then
draw calls:

| Off | James Street, day | Ravine, day | East Olive Way, day | James Street, blue hour | Ravine, blue hour | East Olive Way, blue hour |
|---|---|---|---|---|---|---|
| Nothing: the whole frame | 10.9, 815 | 12.3, 832 | 11.0, 438 | 9.1, 294 | 9.0, 217 | 8.9, 122 |
| Street kits | −0.3 | 0.0 | −0.2 | −0.7 | 0.0 | −0.6 |
| Winter trees | −0.6 | −1.9 | −0.5 | −0.4 | −1.3 | −0.4 |
| Both, with the cells | −0.9, −259 | −1.9, −431 | −0.8, −221 | −1.0, −104 | −1.3, −105 | −1.0, −70 |
| Snow surface | −0.4 | −0.4 | −0.6 | −0.5 | −0.4 | −0.8 |
| Tracks and powder; rooms behind the panes | in the noise | in the noise | in the noise | in the noise | in the noise | in the noise |

**The first layer to reduce is the near cells.** They cost the most and leave a whole city behind: the tiles' plain trees and bare
walls. With them off, High's day drops 0.7 ms on James Street and 2.0 ms in the ravine, retested above. Each layer has its own way off:

| Layer | Off for a player | Off for one run, or in code |
|---|---|---|
| Near cells: both kinds | Shadows on Low | `SKIATTLE_NEAR_DETAIL=off`; `VisualCells.set_mode(VisualCells.Mode.OFF)` |
| Street kits alone | — | `StreetDetail.stood_down = true`. Without `game/assets/street_sites/` there are none either |
| Winter trees alone | — | `WinterTrees.detach(cells)`, and `attach(cells, trees, origin_xz)` to bring them back |
| Snow surface | Shadows on Low | `SnowSurface.detach(map)`, and `attach(map)` |
| Tracks and powder | Shadows on Low | `SnowContact.stood_down = true` |
| Street lamps and falling snow | Shadows on Low (the falling snow, below High), or Light to Day | `SKIATTLE_LIGHT=day` |
| Glints on the snow | Shadows on Low | `SnowSurface.set_light_params()` |
| Rooms behind the panes | Shadows on Low | `seattle.gd`'s `set_facade_detail()` |
| Sky, sun and haze | Light to Day | `SKIATTLE_LIGHT=day` |

Low has none of them but the last, and that only when a player picks another light, so it is the fallback for a
slower machine. A missing layer changes no height, collision or ride.

**Stills.** `tools/capture_look.gd` draws six views in each light from one ride: James Street at the V3 film's frames 270 and 525, the ravine at
its frame 300, over the roofs to Smith Tower from 45 m above James Street, a block of East Olive Way 660 m from any run, and Kerry Park.
These were looked at on 2026-12-13, with `capture.gd`'s 53 views by day and at the blue hour, a survival, and a helicopter
hop of 10 km in a free-ride, which landed among near trees already up. The snow, streets, forests, waterfront and skyline read as one place in all of them.

Beside V3's own stage 5 at the blue hour, recorded the same day, the ravine's frame matches tree for tree. James Street matches in light, snow,
brick and lit rooms, and its kits stand elsewhere: V3 put a café and a bookshop at frame 270, where the city shows
a lamp and plain walls. The city's bookshop, café and awnings come at frame 525. The street trees are lidar's, darker than V3's white ones.

Known limits:

- **Windows isn't timed.** The rides on `your-desktop` are still to do, with the commands under "Repeating both descents" and `--production`.
- **The owner hasn't judged it.** An agent read the stills and the numbers; nobody has ridden the whole look with a controller for V8.
- **A bough can fill the view.** Near conifers have real branches, and the chase camera doesn't avoid them. At the ravine's frame 300 one
  covers the lower left of the picture for a moment, as it does in V3.
- **One machine, one night.** The two passes at the blue hour differ by 0.2 ms. The layers' costs are single readings, and taking away the tracks or the
  rooms read anywhere from 0.1 ms faster to 0.2 ms slower, so take less than 0.2 ms as none. Metal reports no GPU time, so these are whole frames.

### Optional lighting, measured (V15)

V15 tried six effects the game didn't have over V8's finished look, on Ultra, the one preset that could take them. **None was kept then.** V19 has since put in two of them, bloom and
screen-space reflections, over a cheaper frame ("The rendering pipeline", above); the figures here are the reasons as they stood. Glow is the one worth having. It needs about 0.4 ms that Ultra doesn't have on its slowest route.

**The defects,** ranked from Ultra's stills in all four lights (James Street, the ravine, the roofs, East Olive Way and Kerry Park):

1. At the blue hour, lamps and shop windows are flat cream shapes. Nothing spreads from them, so they don't look lit.
2. Lit shops throw no light on the snow in front of them. Only the lamps do.
3. The bay is a flat violet sheet from the roofs: no towers and no lights in it.
4. Shaded streets are evenly blue by day, with no light off the sunlit walls.
5. Haze is the same everywhere, with no cone under a lamp.

**Each effect over the same stopped frame,** at the blue hour on an M3 Pro at 1920 × 1080: the median frame with it on, less the mean of off before
and off after. "Moved" is the picture's RMSE in 255 levels against off, where two pictures without any effect are 0.3 to 0.8 apart.

| Effect, and the defect it is for | James Street, ms | Ravine, ms | Kerry Park, ms | Video memory | Moved: James Street, ravine, Kerry Park | What it did |
|---|---|---|---|---|---|---|
| Glow (1) | +0.5 | +0.4 | +0.2 | +27 MB | 5.8, 0.9, 0.8 | Halos on lamps, shops and bright rooms |
| Glow, two levels, bilinear (1) | +0.3 | +0.3 | +0.3 | +27 MB | 6.2, 0.9, 0.8 | The same to the eye |
| Volumetric fog, 128 m (5) | +0.4 | +0.3 | +0.3 | +18 MB | 8.6, 5.5, 13.8 | No cones; turns the violet skyline blue |
| Screen-space reflections (3) | +1.0 | +1.0 | +1.2 | 0 to +14 MB | 1.0, 0.6, 1.0 | The bay stays flat; patches on a few towers |
| Area lights in up to 8 shop windows (2) | +3.2 | 0.0 | 0.0 | 0 | 4.5, 0.5, 0.8 | Warm snow by the shops; costs only where there are some |
| SDFGI (4) | +2.7 | +2.2 | +1.5 | +341 MB | 67, 96, 0.8 | Streets go nearly black: it replaces the blue hour's own skylight |
| VoxelGI, one 200 m box (4) | +4.5 | — | — | +547 MB | 27 | Walls and doorways darken, with 0.78 m cells |

Glow's 27 MB is from the rides below. The stills took the video memory against off *after*, and read 0 for glow, because Godot keeps its buffers once
it has been on. The tool now takes it against off before, and a still of James Street reads +27 MB for glow. An effect tried after another that left buffers behind still reads less than its own, so try
one at a time for its memory.

**Glow was ridden,** since it answers the first defect for the least. V3's minute on each route in real time, off, on, on and off, twice over, with no
other Godot drawing. Each figure is the mean of four passes, in ms; the frame is 16.67 ms:

| Route, blue hour | | Median | p95 | Worst ten seconds' p95 | Frames over 16.7 ms |
|---|---|---|---|---|---|
| James Street | off | 13.21 | 14.95 | 15.46 | 20 |
| | glow | 13.77 | 15.31 | 15.66 | 27 |
| Interlaken | off | 13.64 | 16.39 | 16.87 | 141 |
| | glow | 14.07 | **16.74** | 17.16 | 225 |
| Interlaken, again | off | 13.66 | 16.43 | 16.89 | 137 |
| | glow, two levels | 13.97 | 16.63 | 17.22 | 195 |

Static memory was the same with and without, 2,709 MB in the ravine and 2,712 MB on James Street. Video memory went from 3,674 to 3,701 MB in the ravine, and
Godot kept the 27 MB after glow went off. The two-level glow was ridden on Interlaken only.

James Street's figures are the looser ones. The machine's load average went from 4.5 to 16.3 over those eight minutes, and the four medians with glow
spread over 0.7 ms (13.46 to 14.20) against 0.3 ms without (13.06 to 13.33). So its +0.56 ms is the mean of a range of 0.1 to 1.1. Interlaken's eight
passes stayed within 0.1 ms, the four with glow and the four without each among themselves, and the decision rests on them.

**Why it was turned down.** Glow missed the frame on Interlaken in all four passes (16.72 to 16.77 ms). The two-level one made it by 0.04 ms, less than the
0.1 ms between V8's reading of the same ride (16.5 ms) and this one, and pushed another 58 frames of the minute over. The cost is spent where glow doesn't show: in the ravine and from
Kerry Park the picture moves hardly more than it does by itself. By day it changes nothing, and in the morning it turns the sun's glints on the towers into white flares, so it would
be for the blue hour alone. It also softens the goods in the shop windows. In ten seconds of film on James Street the picture changed no more from frame to
frame with it than without (16.2 and 16.3 levels), and three pairs of frames showed no artifact. The two films aren't one ride, though: at `--fixed-fps 60`
their cameras were up to 0.306 m apart. The first ride after loading parts from every later one, glow or no glow. In the timed rides too, the first pass
ended 0.2 m from the other seven, which all ended on one spot. So the films were compared each with itself, frame to frame, and not pixel by pixel.

**The others are deferred:**

- **Volumetric fog** costs what glow does and takes the colour out of the skyline. One setting was tried. A thinner fog with brighter lamps could
  draw cones, and should cost the same, since the haze is worked out over the same grid.
- **Reflections** need what they reflect to be [on the screen](https://docs.godotengine.org/en/4.7/classes/class_environment.html), and from the roofs the bay's
  towers mostly aren't. 1 ms for a few patches.
- **Area lights** put Godot's [extra cost on every object](https://docs.godotengine.org/en/4.7/classes/class_arealight3d.html) as soon as one is in view. Widening V7's pool of
  plain lamps to the shops is the cheaper thing to try. It wasn't tried here.
- **SDFGI** would need the blue hour lit again from scratch, and is out of the budget before that.
- **VoxelGI** has to be baked where it stands: 3.5 s for one box. The map is 20 × 30 km and its near detail comes and goes with the camera.

**Other hardware.** The same six were turned on with Godot's lesser renderers forced on this Mac (`--rendering-method mobile` and `gl_compatibility`). Fog,
reflections and SDFGI did nothing there, a picture 0.00 different, with one warning each and no error. Glow and the area lights do draw on both, in their own way, so a
glow that shipped would have to ask `RenderingServer.get_current_rendering_method()` first. **No machine that lacks Forward+ was tried, and nothing ran on the RTX 4070 SUPER of
`your-desktop`,** which may well have the room this Mac lacks.

**What would change the answer.** 0.5 ms off Ultra's ravine, or Windows figures good enough to offer glow as a choice that no preset turns on. Its
numbers are ready in `EFFECTS` in `tools/trial_light.gd`.

Found on the way, and left alone:

- **Ultra by day is far over the frame.** V8 timed Ultra at the blue hour only. By day, with no effect added, James Street takes 17.2 ms at the median and 23.4 at p95, and
  Interlaken 20.7 and 27.0 (two passes each). The blue hour has no sun and so no shadows to draw. High by day is inside (V8, above).
- **The Compatibility renderer draws the tracks black,** and the bare trees' bark nearly so. Godot falls back to it on a machine with no Vulkan, Metal or Direct3D 12.

```
$G --path game --script res://tools/trial_light.gd                                      # every effect but VoxelGI, six views, about 8 min
$G --path game --script res://tools/trial_light.gd -- --effects voxelgi --views james_525          # VoxelGI's row: one box, one view, stills only
$G --path game --script res://tools/trial_light.gd -- --effects glow --ride ravine --passes 2     # 8 min; nothing else on the GPU
$G --fixed-fps 60 --path game --script res://tools/trial_light.gd -- --effects glow --film james
$G --rendering-method mobile --path game --script res://tools/trial_light.gd -- --views james_525
```

`G` is as in "Running the bench and the captures", below. Nothing in the game loads the tool, and its saves and settings go to a scratch folder. It stops at
the first thing it can't do, such as a picture that won't save, with an error and exit code 1.

### The ground at 1 m

The ground is surveyed at 1 m (`dem_1m.tif`) and drawn at 2 m. To see what 1 m would cost,
`tools/terrain_block.py` cuts an 8 × 8 km block (downtown, the waterfront, Queen Anne, Capitol Hill and
part of Elliott Bay) at 2 m from the game's own heights, and at 1 m from the master DEM through the same
`engine_y`. The two agree exactly on the vertices they share, since both average the four 1 m cells round
a vertex. `game/tools/bench_terrain.gd` imports each into Terrain3D, then loads it in a fresh process,
twice each, from a warm disk cache:

| | Regions | Disk | Load | Memory | GPU copy |
|---|---|---|---|---|---|
| The block at 2 m | 16 | 58 MB | 0.33–0.42 s | 213 MB | 213 MB |
| The block at 1 m | 64 | 211 MB | 1.19–1.34 s | 854 MB | 853 MB |
| Seattle as built, 2 m | 150 | 415 MB | 3.14–3.17 s | 2,001 MB | 2,000 MB |
| Seattle at 1 m, from the block | 600 | about 1.5 GB | about 12 s | about 8.0 GB | about 8.0 GB |

A region is 1024 × 1024 vertices at any spacing and holds 13.3 MB in memory: the 32-bit height and
control maps, and the colour map with its mipmaps. So 1 m costs four times as much for the same ground.
Terrain3D 1.0 keeps every region in memory and on the GPU. The GPU column is those same maps, since
headless Godot makes no GPU copies to measure. The whole map at 1 m would need about 16 GB of the M3
Pro's 18 GB of unified memory for the ground alone. It doesn't fit, so the switch stays with the City
map lane. Frame time at 1 m is for the bench, on the same block at both spacings (commands below).

### Running the bench and the captures

On a display, in a worktree of this branch (`tools/link_main_data.sh` first):

```sh
G=/Applications/Godot_mono.app/Contents/MacOS/Godot
$G --path game --script res://tools/bench.gd                 # ~4 min, vsync off, 1920x1080 window
cat game/bench/bench-*.md                                     # the table to paste back
# frame time on the 8 km block at 2 m and at 1 m (under a minute to cut and import, about 1 min each to time)
.tools/env/bin/python tools/terrain_block.py /tmp/skiattle-block
$G --headless --path game --script res://tools/bench_terrain.gd -- import /tmp/skiattle-block
$G --path game --script res://tools/bench.gd -- --presets high --terrain /tmp/skiattle-block/terrain_2m --spacing 2
$G --path game --script res://tools/bench.gd -- --presets high --terrain /tmp/skiattle-block/terrain_1m --spacing 1
# before and after: main's captures, then this branch's at Medium (main's look, the sun 0.42° round) and High
(cd ~/.t3/projects/skiattle && $G --path game --script res://tools/capture.gd)   # main: game/captures there
for p in medium high; do SKIATTLE_PRESET=$p $G --path game --script res://tools/capture.gd && mv game/captures game/captures-$p; done
SKIATTLE_PRESET=high $G --path game --script res://tools/capture_resorts.gd -- crystal
# Seattle's six views in every light with every layer on, in game/captures/look/ (about a minute), and what each layer costs at two of them
$G --fixed-fps 60 --path game --script res://tools/capture_look.gd
$G --path game --script res://tools/capture_look.gd -- --layers --views james_525,ravine_300 --lights day   # nothing else on the machine
# the rider's figure: eight poses on each of three profiles, from two sides, in game/captures/rider_*.png (about a minute)
$G --path game --script res://tools/capture.gd -- --riders
```

The bench flies three stops: the Elliott Bay waterfront from Pier 66 to Colman Dock, 40 m up, facing the
towers; the Kerry Park view, panning 12° either way; and Crystal Mountain's base lodge, rising 40 m toward
the summit. At each stop it runs Medium, Low, High, Ultra and Medium again, for 10 s each after 120
frames to settle. The two Medium passes show any slowdown from heat. It writes frame and GPU p50 and p95
per preset and stop, with the light the map wore, and over all stops, to `game/bench/`. Headless it only checks that the path runs.
The captures and the bench wear the preset's light, so High's are at the blue hour: add `SKIATTLE_LIGHT=day` to compare with
a set from before V6.

`SKIATTLE_PRESET` sets a preset for one run of any tool without saving it, and `SKIATTLE_LIGHT` a light (Seattle's light,
above). A change on the settings screen in that run saves only what it changed over the file's own values, the owner's call of 2026-11-06: a setting saves itself alone, a preset its
own eleven settings, and the window, resolution and volumes stay as the file has them. The run's preset never reaches the file.

Known limits:

- GPU times read 0.00 ms under Metal, so the bench's numbers are whole frames and don't say whether
  the CPU or the GPU sets them.
- The captures at Medium (main's look) and High are rendered, in `game/captures-medium/` and
  `game/captures-high/`, each with its `capture_report.json`. They are of the picture before V19; `capture_look.gd`'s are of
  the one since.
- The resolution sets the window. Fullscreen draws at the screen's size, and the render scale brings
  it down.

## Sound

The game has sound now (`scripts/sound.gd`, the Sound autoload, task A1). It reads the rider, the ride and the
bus every physics frame, after they have moved, and plays what they did; it writes to none of them. Every
sound is made in code when the first map loads (`scripts/sound_synth.gd`): looped filtered noise for the snow,
the water, the wind and the grinds, short envelopes for the hits, beeps and shots. There is no audio file in
the project, so no sample's licence to carry.

**What plays:** a running hiss and scrape on the snow, a planing rush on water, the wind, steel on a rail and
concrete on a ledge while `grinding`, with a clank going on and coming off. A thump for `landed`, another sound
for a crash, another for `crashed` into a wall, and short ones for `wall_rode` and `manualled`. The count's
three beeps on the frames its number changes, once each, a trip to the free camera in the count included (task I6), and the go, a tick for each gate's poles and a lower note for a
slalom's gate missed, the checkpoint, the finish and a best time, the bus's door and its engine on the loading
screen, the biathlon's shot and a target coming down, the survival's rifle and a zombie's groan. The rider's own
sounds have no position; the other riders' snow and landings and the zombies' groans do, heard at the camera.

**How loud** is one rule: the power the rider's own physics spends on it, 10 log10(P / 10 kW) on the player, so a
term twice as strong is 3 dB louder. The figures are `rider.gd`'s and each profile's, so a change to the
physics moves the mix with it. That a fixed share of that power becomes sound is a choice, not a measurement;
10 kW, about the skis' brake at 20 m/s, sets where 0 dB is, and nothing goes over it.

| Sound | Power | On skis at 20 m/s |
|---|---|---|
| Wind | drag, ½ ρ C_dA v³, ρ 1.25 kg/m³, C_dA 0.5 m² standing and 0.22 m² tucked | -6.0 dB standing, -9.6 dB tucked |
| Hiss | gliding friction, μ m g n_y v, μ 0.035 | -12.6 dB |
| Scrape | the skid's and the brake's friction, μ 0.35 × the share of the speed across the plank, plus 0.65 braking | -2.6 dB fully sideways, 0 dB braking |
| Rush | planing drag × m v (`planing_drag`), instead of the snow | -4.5 dB |
| Steel, concrete | the grind's friction, μ 0.2 and 0.3, on a rail or a ledge | -5.0 dB, -3.3 dB |
| Thump, crash | the energy into the snow, m g EFH: 10 log10(EFH / 6 m), a crash never under -12 dB | 1.0 m -7.8 dB, a crash at 3.5 m -2.3 dB |
| Into a wall | as a landing from the height that gives its speed, v²/2g | -3.0 dB at `WALL_CRASH_V`, 7.67 m/s |

So a tuck is 3.6 dB under standing at the same speed, doubling the speed adds 9 dB of wind and 3 dB of hiss (the
wind takes over as the rider speeds up, as it does on skis), and the air, a wall and the water have no snow in
them. The hiss and wind rise in pitch to 1.3× by 30 m/s. The levels of the beeps, shots and other signals have
no such rule; they are choices, in `sound.gd`'s `LEVEL`.

**Volume:** Master, Effects and Wind on **Settings: graphics and sound**, saved in `settings.json` with the rest:
Muted or 10 to 100 %, with the square of the slider as the gain, so 50 % is 12 dB down. Master at 100 %, Effects at
100 %, Wind at 80 %. A preset leaves them as they are. A slider at Muted mutes its bus, and Master's mutes them
all (`default_bus_layout.tres`, with a hard limiter on Master for when everything lands at once).

The sounds are rendered ahead as `AudioStreamWAV`, not filled into an `AudioStreamGenerator` every frame as the task
suggested: playing one costs the mixer's C++ and no GDScript, and a slow frame can't starve it into a crackle. The
bank is 1.3 MB and took 1.0 s to render at a load average of 33; reading the rider and the ride took 60 µs a
frame at that load, and 95 µs at a load of 43 in a survival with 300 zombies alive, with a 470 µs scan for the
nearest about once a second of game time. The render happens once, on the main thread, while the first map loads. It is 22,050 Hz, which
holds everything the synth makes.

**The ride doesn't move.** `test_runs.gd` removes the Ride node, so its traces can't show this. `test_sound.gd`
writes the ride's state every frame in the game's own ride mode, and `tools/validate.sh` rides it again with the Sound
node freed and compares the files. They are the same to the last digit (the 1,381 frames of the count and 20 s on
the autopilot), and a test layer that multiplied the rider's velocity by 0.99999 failed the comparison at frame 182.
The gate compares skis on one run for those 20 s, with no crash in them, and rides no heat, biathlon or survival
this way. The review rode the same run to its finish both ways, on skis and on the board, with the crashes and landings
that brought (7,381 frames each, identical). What the layer reads in the other modes it only reads.

**Reading the buses.** Godot 4.7.2's Dummy driver mixes 4,096 frames and then sleeps 4,096 / 44,100 s
(`servers/audio/audio_driver_dummy.cpp`), so a bus's peak changes once a mix, about every 98 ms here: 93 ms asleep and
the rest oversleep and the mix (97.9 ms at the median over 156 mixes on a quiet machine). The check used to wait 100 ms
after a volume change and read for 150 ms more, which left 2 ms to spare. A late mix read a muted bus at its old level,
and a gate on 2026-11-04 failed with `effects muted: Effects -10 dB` (task G9). What delayed that mix isn't known: with
16 busy loops on the 12 cores the gaps reached 99.7 ms, and the old check passed 3 runs of 3 at loads of 34 to 53. Each reading now covers two whole mixes
that started after it was asked for: the driver stamps a mix's start under the lock it mixes in, and
`AudioServer.get_time_since_last_mix` takes that lock, so a stamp later than the change belongs to a finished mix that
heard it. With the mixer slowed to 22,050 Hz (a mix every 186 ms) the old check failed 3 runs of 3 and the new one passed
3 of 3; with the Effects bus left unmuted on purpose it fails at `effects muted: Effects -93 dB`. A mixer that hasn't
run in 5 s fails the reading.

Known limits:

- **Nobody has listened to it.** The sounds' shapes (bands, decays, notes) are choices made without hearing them.
  They were checked by their spectra and durations: each beep at its pitch, the hiss's centroid at 5.9 kHz, the
  wind's at 730 Hz, and a landing with 48 % of its energy over the 200 Hz a laptop's speakers play down to
  (the first version had almost none). The bus's engine has 20 % there, so it may be faint on a laptop.
- **Reads `ride.gd` from outside.** The count, gates, finish and best come from `state`, `count`, `next_gate`, `missed`,
  `checkpoint` and `new_best`, and the rail or ledge from `rider.gd`'s `_grind_body`, so those files needed no hook. A
  rename there is a script error `test_sound.gd` meets, which fails the gate.
- **Gaps:** the survival's Avalauncher and rooster tail have no sound, and its sniper uses the rifle's. A wall ride has
  a sound only as it ends. There are no sounds for a jump's pop, tricks, a kickflip, medals or the menus. Another
  rider has only its snow and landings.
- **No acoustics:** no Doppler, no echo off the buildings, and the rider's own sounds don't pan. Time slowed for a
  survival's level-up slows nothing you hear. A penalty lap's poles stand every 12.5 m but tick every 25 m.

## Verification

Each check below compares against something other than this pipeline. The full
numbers are in `data/out/verify_report.json`. `make verify` fails when a check fails, bar the two the table explains
(NAIP, which can't settle 2 m, and the EXIF focal length): `80_verify_report.py` lists them under `accepted` and the
rest under `failures`, and `r60_verify.py` does the same for the ski areas, accepting the trail maps' two labels below.

| Check | Result | Pass? |
|---|---|---|
| In-engine height (Terrain3D `get_height`) vs 63 NGS benchmarks with surveyed or differential-GPS positions, true scale | RMSE 0.32 m, mean +0.02 m (20 survey-adjusted marks alone: RMSE 0.11 m) | ✅ RMSE ≤ 1 m, no bias |
| In-engine terrain registration from 3,000 slope points | shift 0.006 m E, 0.029 m N | ✅ ≤ 0.5 m |
| Buildings: 300 physics rays onto the imported collision meshes | 300/300 hit the expected roof (±0.5 m) | ✅ |
| Space Needle apex in engine vs NGS station SY4314 | 0.72 m horizontal; 226.24 m vs 226.9 m | ✅ ≤ 1 m |
| Venues and landmarks: 4,000 vertical rays onto each of the 67 models shaped from the lidar (each with its own seed), heights mapped back to true scale, vs the 1 m DSM; a model the DSM fails is checked again against the full-density first returns (the highest within 0.35 m of each hit) | 63 pass on the DSM: median 0.01–0.44 m, 86.3–100 % within 2 m (lowest: the Play Barn 86.3 %, Aurora Bridge 86.8 %, T-Mobile Park 87.4 %). Four fail the DSM, which widens their railings, ledges and the tree crowns over them, and pass on the returns: King Street Station's tower (24 % within 2 m on the DSM; median 0.09 m, 89.1 % on the returns, see Known limits), Colman Pool's slide (0.08 m, 91.7 %) and its north building (0.12 m, 87.1 %), and Alki Point's keepers' quarters (0.10 m, 91.1 %) | ✅ every model: median ≤ 0.5 m, ≥ 85 % within 2 m |
| Lumen Field's two roofs cut from the lidar vs the roofs OSM mappers traced from imagery | IoU 0.89 and 0.91 | ✅ IoU ≥ 0.85 |
| Lidar apexes vs 15 NGS tower/spire/tank intersection stations (apex: the DSM peak nearest the station, highest within 6 m) | median 0.54 m, 15/15 within 1.25 m (Harborview's tower apex 0.5 m; the old global-maximum search took a rooftop 8 m away). Stations moved 3 m read 3.07 m off, so the nearest-peak rule cannot pass by itself. Magnolia Presbyterian's spire stands 11.7 m over its ground, under the 12 m floor, and is reported, not scored | ✅ median ≤ 1 m, every station ≤ 2 m |
| OSM buildings vs lidar (10 neighbourhoods, phase correlation) | median 0.68 m, worst 1.04 m | ✅ ≤ 2 m |
| OSM roads vs lidar intensity | median 1.52 m, worst 2.55 m | ✅ |
| Lidar vs NAIP imagery | median 2.15 m, worst 4.57 m, mostly a constant ~2 m vector | ❌ at 2 m, but NAIP's own spec is ±4–6 m (95 %), so NAIP cannot settle a 2 m test |
| Lake levels above the Ballard Locks (5 water bodies) | all within 0.05 m of 5.63 m NAVD88, inside the USACE band of 5.12–5.73 m | ✅ |
| Kerry Park photo-match (2026 photo, CC BY 4.0), held-out tower tops, leave-one-out | 1.63 % and 1.65 % of frame width with fitted focal length; 2.5–2.6 % at the EXIF focal length | ✅ at ≤ 2 % (marginal, two check points) |
| Skyline order from Kerry Park, Hamilton Viewpoint, Jose Rizal Park and the Elliott Bay ferry under the engine transform | rank correlation 0.91–0.98 with reality; Space Needle 1st from Kerry Park | ✅ ≥ 0.9, Needle 1st |
| Capture cameras: outside every mesh, target in sight, no foreground clutter (engine geometry, ray cast) | 37/38 views: the 10 blind-test views and 27 of the 28 landmark models (their street-level shots may have walls cover up to 15 % of the frame), plus 14 views down the runs. No candidate camera for the Pioneer Square pergola passes (`capture_placement.json`, since 2026-11-03), so `make verify` fails on it until its view is fixed | ❌ one view |
| The rider's physics vs the same terms integrated independently (`test_rider_physics.gd`), on skis and on the snowboard with its own numbers: down a 20° plane from rest, tucked, on a box and on a heightmap (the shape Terrain3D uses); a steady carve each way on the flat against coasting straight; the plank on water from 13 m/s; a rider stopped across a 30° slope, then pushing straight up it | within 0.1 m/s over 6 s on both planes (skis 19.1 m/s after 6 s, the board 18.3); from 12 m/s, 6 s of carving ends at 6.15 m/s either way on skis, 6.15 toeside and 5.90 heelside on the board, and 6 s of coasting at 7.70; on water within 1 % while planing, and sunk 1.0 s after the model drops below 6 m/s (the board 5.3); across the slope either moves 0.000 m in 5 s, and steps up it at 0.40 m/s of height | ✅ within 5 %; a carve never faster than coasting; sunk within 1 s; under 0.01 m slid; climbing within 0.05 m/s of the 0.4 m/s step |
| Skins (`test_rider_physics.gd`, `test_ride_mode.gd`), on the skis and the splitboard: up a 20° plane on a box and on a heightmap against Munter's own sum; standing on it; on the level; over a 0.2 m curb on both; at a 35° plane, straight up and on a traverse; up 20° ground bumped by 0.1 m; up First Hill's real cells of 22–26°; a change-over from a walk on the plane, W held all through it, and from 1.5 m/s on the level; refused fast and in the air; T on a plain run, in an event and from `tour_from()` | 314 m/h up against 314, 0.255 m/s along it, on both shapes; 0.000 m stood in 5 s; 1.11 m/s on the level against 1.11; both curbs passed; 14.2 m down the 35° plane in 5 s, and 0.88 m up it in 10 s on the traverse; 312 m/h over the bumps, 0.24 m at least in any second; 327 m/h up First Hill. The profile changes at 2.0 s on skis and 5.0 s on the splitboard, the speed 0.000 m/s either side and rising 0.0000 m/s at most through it, 0.0° off across the slope and 0.000 m slid in the next 2 s; 15.3 m/s after 6 s riding off, rising at most 0.050 m/s a frame. The figure (`test_rider_figure.gd`): the feet up to 0.41 m apart in a stride and on the plank within 0.015 m; the head down from 1.43 to 0.85 m changing over, and at most 0.205 m in a frame (0.281 on the splitboard) of the 0.67–0.73 m it rises as the next figure takes over | ✅ within 5 % of the pace; over the bumps 280–350 m/h and 0.2 m in any second; First Hill over 280 m/h; under 0.001 m/s of rise and 0.01 m/s across the change; profile within 2 frames of `change_s`; under 1° off across and 0.01 m slid; the feet on the plank within 0.03 m; the head under half its rise in a frame |
| Tricks, landings and crashes (`test_rider_physics.gd`), on both profiles: off a 30° slope at 10 m/s along it and 5 m/s off it, a 360 with a grab, a 180, a 270, a backflip and half a backflip; drops from rest onto flat snow; a wall met head-on; a jump released riding up a 25° kicker at 16 m/s, and one fully charged on the flat | the 360 (with its Safety; on the board a Backside 360 with an Indy), the 180 (switch: skis ride away at 10.4 m/s, the board switch at 14.8) and the backflip land clean at 1.22 m EFH; the 270 comes down 90° off its flight and half a backflip 180° off the normal, both crashes, and both get up; 1.5 m reads 1.47 m EFH and lands clean; 4 m reads 3.89 m, a crash, up 0.8 s later and pushing off; 20 m/s into the wall crashes, 3 m/s stops at it; the kicker pops 1.20 m/s off it, the flat 7.00 m/s | ✅ clean, crash and up again as the rule says; 1.5 m within ±0.1 m; up within 3 s; the pop within 0.15 m/s of 1.2 and of 7 |
| Up a ledge with a leaning face (`test_rider_physics.gd`, task T8), on all three profiles: 0.45 m tall, its face at 57° and at 59°, met head on at 4, 10 and 18 m/s, nobody driving | 6 of 6 ride up it on each profile. On `main` at 0620d1f, 0 of 6: each stands at its foot with its speed kept | ✅ each is on top within 2.5 s with no crash |
| Along a rough hillside (`test_rider_physics.gd`, task T8), on all three profiles: 6 m of the terrain's kind of shape at 55.3°, 56° and 57°, 0.15 m rough, turned 10° into it at 10 and 14 m/s, on 4 grounds each, 2 of them bodies with no node as Terrain3D's are, nobody driving | 0 of 24 rides lifted up it on each profile, as on `main`. With a step-up that takes the terrain's faces from 55°, 15, 15 and 8 are, by up to 13.5 m in all | ✅ no frame lifts the rider over 0.1 m past three times its own speed's share |
| A ledge's corner (`test_rider_physics.gd`, task I13), on all three profiles: off a 2 m box on the terrain's layer onto a 20° heightmap slope, nobody driving, at every 0.5 m/s from 3 to 24 m/s | 43 of 43 fly clear on each profile: none leaves down from level, none touches the snow past the edge before it lands, and they land at 1.78–4.46 m EFH. On `main` at 490331c, 1 of 43: the rest left 2.8–55.5° down, 53.8° at 14 m/s | ✅ each leaves within 1° of level, touches nothing past the edge and lands on the slope, 2 m or more down |
| Where the snap reaches snow past a built corner it holds (`test_rider_physics.gd`, I13's ride review), on all three profiles, nobody driving: down a 40° ramp, a trimesh on the terrain's layer as a model is, onto level snow (a heightmap) at 15, 20 and 25 m/s; and off a 0.59 m riser onto level ground, off the edge of a feature's top (a trimesh on the features' layer, 2 m over the ground), and over a crest of the snow falling away at 60° with a model's edge 0.15 m beside the line and 5 cm up as the body's nearest contact, at every 3 m/s from 3 to 24 m/s | Down the ramp it stays on the snow through the foot and keeps 95 % of its speed at worst, as `main`'s rider does; off the riser, the feature's edge and the crest it never lets go. At 02cc7bb, before the review's fixes, it kept 74 % at 25 m/s with a frame off the snow, and let go off the riser at 6 m/s and up; at d494ac6, which read what was under the soles with Jolt's overlap query (it meets no trimesh), it let go off the feature's edge at 6–24 m/s on 6 of the 8 speeds; at 791e408, which read the body's nearest contacts alone, at the crest beside the model at 12–24 m/s | ✅ on the snow through the foot and 90 % of the speed kept; no let-go off the riser, the feature's edge or the crest |
| Trick keys at GO (`test_rider_physics.gd` on all three profiles with a driver that holds keys; `test_free_ride.gd` with the real keys through `Input`; `test_heli.gd`): each trick key held from before GO; a flip key held on a first start, Restart, R, a free-ride's start and put-back and a bus trip; a key pressed in the drop; a key held through a heli's door and one pressed after it opens; a flip on a web taken in the drop | Every held key lands clean with no trick, no points and no crash, is still dead in the jump after, and counts once let go and pressed again. Before T7 the flip crashes on all six starts, and through the door until this was added. A spin pressed off the door reaches a 180 and lands clean, a flip pressed there and held on crashes, and a flip counts on the web | ✅ clean on every start, on every profile |
| The snowskate's deck (`test_rider_physics.gd`, snowskate only): off the 30° slope a kickflip, heelflip, pop shove-it and 360 flip flicked at once, and a kickflip and pop shove-it flicked about 0.12 s before landing; a tapped jump on the flat with and without a kickflip; stopped across slopes 3° either side of what its edges hold; manuals held 2 s and 0.2 s, down to 2 m/s with the push on, and into a wall | caught clean with the rider's spin at 0° and the deck at 360°, −360°, 180° under the feet, and 360° both ways; the late ones land 90° off: bails that name no trick, and the rider gets up; the tapped jump has 0.65 s of air, an Ollie or a Kickflip; 0.000 m slid at 16.3° and 1.349 m at 22.3°, one slide recorded; a 2 s manual ends at 7.72 m/s against 8.64 coasting, a 0.2 s one doesn't count, and the others count once | ✅ the trick named only when caught; a bail is S3's crash; the slide recorded at its pitch |
| The models of the rider against the rider (`test_contracts.gd`, task I9), on made-up ground on skis, the board and the snowskate (the splitboard rides on the board's numbers): the EFH the autopilot predicts off a 25° kicker, a 5°–30° rollover on the terrain and a 2 m ledge's drop at 8, 14 and 20 m/s, against the rider's landing; braking from `allowed()`'s speed to its limit 39 m on, down 30° and 40° fall lines and a line pitched 30° across 40°, and with no limit but the cap, down to the slope's foot 110 m on; turns of 20 and 60 m at `allowed()`'s speed; `allowed()` every metre of a straight 200 m line heading east, to its end (I21); the stuck hop at steps of 0.6 and 1.0 m and at the tallest it is for, 2.0 m, on level snow, at 1.0 and 2.0 m with the snow falling 9° to the step, and at 1.0 m with it rising 9°, and on level snow at 1.0 m with the face turned 3°, 6°, 10°, 15° and 30° off square to the line, and a slide along a wall 10° off the line, which mustn't count as stuck (I22); the pipeline's climb grades and costs, read from `r40_runs.py` and `51_runs.py`, and the stall past 41.8° their steep factor stands for; and `Bot.plan` against `allowed()` every metre | 136 of 136 claims hold (132 ridden or planned on made-up ground, and the four climb costs agreeing between the two files), in 25.9 s at a load of 9. The braking holds everywhere, with the air's drag in the plan (I20): set going at the 11.7 m/s it allows, skis and the board are at 5.2 m/s at a 6 m/s limit down 30°, and from 8.2 at 11.98 at 12 down 40°; the snowskate is at 11.9 at 12 down 30° and 17.9 at 18 down 40°. Across 40° skis and the board, set going at 8.5 m/s, are down to the 6 m/s limit in 20 m, slow to under 2 m/s and stop 1.5 and 4.1 m short of it, in the 16 s the claim now gives a ride (8 before, in which they were still creeping up to it). Before I20 the plan's margins were the drag it left out: 2.8 m/s at 6 down 30° from 10.4, 11.5 at 12 down 40° from 7.2, and 5.8 at 6 across 40° (the board 5.5). Across 40° skis and the board keep within 0.8 m of the line, steering by the way the plank goes (I18; Known limits), where they ran 1.5 m off it and got there at 4.1 and 3.3 m/s. With no limit but the cap (I14), none is faster than 26 m/s on the way to the foot, give or take the one physics frame of the slope's pull before the brake bites: set going at 26.00 m/s 110 m above the foot, skis and the board reach 26.06 down 40° and get there at 20.5, and 26.04 down 30°, as the snowskate does, there at 22.7. Down 40°, which it can't hold at 26 m/s, the snowskate is let on at 16.3 and gets to the foot at 25.98. Before I20 the plan let skis and the board on at 20.5 m/s down 40° (there at 18.4) and the snowskate at 17.8 down 30° (there at 19.5), and down 40° at its pushing pace, so there was no claim. `Bot.plan` and `allowed()` agree to 0.000 m/s every metre on every profile, where I9 found them 3.27 m/s apart at the top of 70 m of 40° on skis and the board, and up to 10.70 on the snowskate (I14). Skis and the board keep within 0.25 m of a turn's line, and the snowskate, planned at 0.8 of its edge's 3.43 m/s² (I17), within 0.22 m of the 60 m turn's at 12.8 m/s, where at all of it, at 14.4 m/s, it ran 1.45 m outside. On the straight line heading east `allowed()` is the cap, 26.00 m/s, every metre to its end on every profile, and `Bot.plan` with it; before I21 it fell to 6.18 m/s on skis and the board and 4.18 on the snowskate 7.5 m before the end, where the plan read the line's heading against the −Z that `direction_at()` gives past the end, a 90° turn. The two copies of the climb costs agree. Every climb holds on every profile (I16): from 0.5 m/s under `skate_max` the push holds speed up 9.4–9.6°, within 1° of `SKATE_DEG`'s 10°, and still skates up 10° after 10 s, at 2.6–4.5 m/s, losing so little that it would skate 14–30 m of height before slowing to the step-up's 1 m/s; 50 m of open snow a metre climbed stands for 15.0 m/s up 17.5° and 20.0 up 33.4°; up 45.9°, past the 41.8° at which the step-up's pace falls under 0.6 m/s, all three make good 0.53–0.55 m/s up the slope with the stuck hop held off; and a free 5° climb keeps within 0.59 m of its line across 45.9° on skis and the board, and within 0.17 m across the 19.3° the snowskate's edges hold. The autopilot's flights, with the rider's tucked drag (I12), land within 0.13 m of the rider's, flown tucked, off the kicker and the ledge at every speed, and off the ledge at 13.8 and 19.7 m/s within 0.01 m, now that the corner lets the rider go (I13; before, on skis 13.9 m/s landed at 4.73 m against 2.73 predicted): off the kicker at 19.0 m/s it predicts 10.20 m where the rider lands at 10.22, and caps the speed there at 9 m/s (before I12 that flight read as soft and nothing capped it). Every profile gets up every step (I15), with one hop and no fall, the soles topping out 0.54–0.68 m over the step and landing on top at 0.52–0.67 m EFH. Set going from a standstill 6 m before a step on level snow, the rider meets the face at 4.1 m/s (3.9 on the snowskate), stalls, backs off to 4.9–5.0 m from it (5.3 m on the snowskate), rides at it and is up 9.4 s after setting off on skis, 8.7 s on the board and 9.8 s on the snowskate, 1.2–1.5 s of it under 0.6 m/s. With the face turned 3–30° off square to the line it is up in 8.5–10.5 s, 1.0–1.6 s under 0.6 m/s (I22; before, skis never stalled in time at 3°, 6°, 10° and 15°). Sliding along a 3 m wall at 2–9 m/s it counts 0.05 s stuck at most, short of the 0.25 s stall. With the snow falling 9° to the step it is up in 9.0–9.5 s, 1.0–1.1 s under 0.6 m/s, at 1.0 and 2.0 m alike; up snow rising 9° to a 1.0 m step, in 12.0 s (14.4 s on the snowskate, which climbs back to it slowly), 1.2 s under. The snowskate takes the 0.6 m step at its push's 3.9 m/s without a hop, on the capsule's round end, in 2.8 s. Before I15 the hop went straight up from where the rider stood and came down 0.32 m short of the edge: three hops in 8 s, 4.2 s under 0.6 m/s, on every profile at 1.0 m and on skis and the board at 0.6 m. Off the rollover the autopilot reads no lip, and the rider rides down it on the snow at 8.1, 14.0 and 19.8 m/s: since I18 the autopilot reads a lip only where the rider leaves the snow. Before, it predicted landings of 0.49, 1.57–1.58 and 3.15–3.27 m EFH there, the last two kept in `KNOWN`, and capped the speed at 16 m/s. The tolerances: a landing within 0.5 m EFH of the prediction (`EFH_CRASH` less `LIP_EFH`), a turn within 1 m outside the line (a choice), up a step within `test_runs.gd`'s `STUCK_S`, the cap within a physics frame of the slope's pull (g sin θ / 60), the push holding speed within 1° of `SKATE_DEG` (a choice) and still faster than the step-up's 1 m/s up it after 10 s, a climb's cost standing for open snow between `skate_max` and `v_cap`, and past the stall grade, still on the line and making good under the 0.6 m/s at which `test_runs.gd` counts a ride stuck | ✅ every claim holds or is a `KNOWN` finding with its task; a `KNOWN` claim that starts to hold fails until it is taken out |
| The pipeline's copies of the game's numbers (`tools/check_copies.py`, task I10, in the gate's tools step): how far over the snow a course's points sit (`LINE_OVER_M`) in `51_runs.py`, `r40_runs.py`, `r41_banked_slalom.py`, `secret_library.py` and `secret_suzzallo.py` against `course.gd`; `EFH_CLEAN`, `EFH_CRASH` (`51_runs.py`'s `CLIFF_M` is it) and `CLIMB_V` against `rider.gd`; the start check's `START_M` against `test_runs.gd`; the push and glide behind `SKATE_DEG` (`PUSH_MS2`, `MU_GLIDE`) against the four riding profiles; and the Salish Steps' tallest riser in `market.py` against `rider.gd`'s `FLOOR_SNAP`, which holds the rider to a riser that low and lets go past a taller one (task I13). Since V5 also the window grid and finishes: 32 numbers in `building.gdshader`, 11 in `90_preview.py` and the class codes in `building_id.py`, against `facade_layout.gd`. Since V14 also the bus stop's radius, `57_street_sites.py`'s `STOP_M` against `maps.gd`'s `STOP_RADIUS`, and since V7 the room it found clear before a wall, `DEPTH_M`, against `street_kits.gd`'s. Neither Python nor a shader reads the GDScript: each file names its copy as the game does, and the check reads both as text | 67 copies match in 73 places, in under a second. `test_tools.sh` changes one side alone in a copy of the files: `r40_runs.py`'s `LINE_OVER_M` to 1.2, `rider.gd`'s `EFH_CRASH` to 3.5, the snowboard's push to 2.5, `course.gd`'s `LINE_OVER_M` to the expression `1.0 + 0.2`, the shader's brick bay to 4.2 m and the house's class code to 5, and each fails naming the copy and the game's number. Known limit: it holds copies equal; it doesn't work out what was chosen from them. `SKATE_DEG` (10°, against the push's 9.4–9.6° that `test_contracts.gd` measures, I16), `CLIMB_COST_M` (50 m, from `CLIMB_V`) and `START_DROP_M` (1 m, under `EFH_CLEAN`) stay chosen numbers, so when the check flags a change a person still has to redo them, and the lines built from them | ✅ every copy equals the game's; one side changed alone fails the tools step |
| The twelve hand-picked runs, the six fall lines and the three event courses ridden by the autopilot under the game's own physics, headless (`test_runs.gd`: Jolt, Terrain3D's collision, the building and model trimeshes, the streamed trunks and boughs, the street spots, the built features); and each course's first 50 m, until the ride first passes 50 m, where a fall or a landing over 1.5 m EFH fails it (task G4) | 21/21: the event courses in 9.40–110.97 s (9.38–111.62 s before I20, 9.43–111.45 s before I18, 9.93–112.55 s before I21) with no wall hit and no fall on a feature (Built features), and since I18 one fall off the terrain, the slopestyle's at 145 m off Kinnear Park's lip (3.6 m EFH; task I26); the twelve runs finish in 64–656 s, mean 7.2–14.3 m/s, top 16.3–27.5 m/s, at most 2.6 m off the line (Pike Street; 6.1 m before I20), with 3 falls, Pike Street's landing at 1,918 m off MarketFront's terrace (4.3 m EFH), since task F3, and at 8.0 m/s into the Overlook Walk at 2,023 m, since I20, and Kinnear Park to Elliott Avenue's at 145 m (3.6 m), since I18 (Falls the autopilot still takes, below); the West Seattle run comes down Lincoln Park's bluff and skims Colman Pool from 13.4 to 8.9 m/s in two skims (12.4 to 8.3 in one before I20; the board from 12.2 to 7.7 in one, over its 5.3). The six fall lines finish in 163–371 s, at most 4.4 m off the line (Capitol Hill), with a trunk hit each on Capitol Hill (2.7 m/s) and Highland Park (2.4 m/s; no hit before I20) and 5 falls, 4 on Capitol Hill's faces (The fall lines, ridden) and since I20 Highland Park's at 815 m (4.8 m); before task F2 1 of them passed. On the snowboard 21/21 as well: 2 hand-picked runs with a fall, Pike Street's at 1,918 m (4.2 m) and Kinnear Park to Elliott Avenue's at 145 m (3.4 m), and the slopestyle's there too (Falls the autopilot still takes, below), where until task R7 Kinnear Park and the slopestyle fell at 269 m (3.2 m; Vertical exaggeration), and the fall lines in 167–384 s, at most 4.7 m off (Capitol Hill; Pike Street 4.9 m), with Capitol Hill's 5 falls (3 before I20, 5 before I18), Highland Park's at 809 m (tilted, 6.9 m) since I20, and a 2.4 m/s trunk hit on Capitol Hill. In the first 50 m no course falls on either profile. The test starts the rider where `ride.gd` does, 0.15 m over the snow (`Course.start_at()`), so on the hand-picked runs and the event courses the hardest landing there is 0.13–0.20 m EFH (First Hill to Smith Tower 0.20 m), and on the fall lines 0.44 m (Capitol Hill). Until 2026-11-23 it started the rider 1.15 m up, and that drop took most of the check's 1.5 m (1.10–1.25 m of landing); the check now has over 1 m of room. If it fails a start, move the start with `start_m` in `51_runs.py`; the 1.5 m stays. Each run's results also carry its margin to every one of those limits and to the 3.0 m EFH that is a fall, and its line names the closest (task I11). On the city's runs that is the 3.0 m of a fall on 7 of the 21 on skis and on the board (9 and 8 before I20), and the time, the 12 m, the 3 s or the 8 m/s on the rest. No city run is within 10 % of a limit (`tools/ride_compare.py --margins`) since task R8: until then the Interlaken ravine was, landing on R5's terrace at 516 m, on the board at 2.81 m EFH, 6 % short of a fall (2.93 m from I18 to I20; from F3 to I18 it was the skis, at 2.86 m; Vertical exaggeration). Volunteer Park's landing at 192 m (2.95 m EFH, the board 2.96 m) is gone, and Pike Street's at 2,030 m (2.79 m on both, since task I13 flew the rider off two of the Overlook Walk's edges above it) is 1.94 m on the board since I20, and on skis its fall at 2,023 m comes first. No city run comes within 10 % of the time, the 12 m, the 3 s or the 8 m/s | ✅ every run finishes, ≤ 12 m off the line, never moving under 0.6 m/s for 3 s, never sinking, no hit costing over 8 m/s, no fall in the first 50 m and no landing there over 1.5 m EFH |
| The start check against starts it must fail (`test_start_check.gd`), on skis and the snowboard: Red Square's line from 13 m behind its first point, on Raitt Hall's eave 19.4 m over the line, as it started before F1; and Kinnear Park's started on the bank above its line at 147 m, open terrain 12.3 m over the line, which `51_runs.py`'s start assert passes. Each rides the next 100 m of its line. Also that `test_runs.gd` checks the city's starts and only reports a ski area's | Red Square falls at 2.3 m at 12.28 m EFH (the board 12.26 m), Kinnear Park at 5.6 m at 3.45 m (the board 3.44 m). Each finishes, at most 3.5 m off the line with no hit, so it passes every other rule and fails on a landing over 1.5 m in its first 50 m alone, which the log names | ✅ both fail the start check, on both profiles, in 11–18 s |
| What rode before a ride (`tools/ride_order.sh`, `test_rider_physics.gd`): High Point, the Interlaken ravine and Kinnear Park, on skis and on the board, each alone in a new scene and straight after Lumen Field's big air and after Red Square; and `place()` after a landing, a grind and, on the snowskate, a manual and a flick, against a new rider | 12 of 12 orders the same as the run alone, by the hash of every tick and the whole result (0 of 12 before T4, one of them sinking at 3,367 m). The 89 variables `place()` must clear read as on a new rider, with 4 kept for a named reason; no engine contact is left, and the first tick reads no floor (What rode before a ride, below) | ✅ every order the same on every tick; every variable but the 4 like a new rider's, on all three profiles |
| The game mode (`test_ride_mode.gd`, with `test_biathlon.gd` and `test_survival.gd` for the mat and slow time): Esc mid-run, W on the keys, a finish written and read back after the map loads again, every `ride_` action against its row, against the InputMap | 120 frames after Esc the clock, the rider's position and `s` are identical; 5 s of W takes the board from 0.0 to 6.6 m/s; the best time, the rider and the career are read from the scratch folder; 29/29 actions named with their keys and pad controls. The rider's physics and the time scale each written in one place, the pause panel's six views and the holds of the pause, the count and the mat read as they are walked, and the free camera parked under the controls and settings pages (task I6) | ✅ |
| The ride HUD's layout (`test_ride_mode.gd`'s `_hud_layout()`, task U1): the four riders in a timed run, a Trick run, a free-ride and a survival, at 1920 x 1080, 1280 x 720 and 2560 x 1080, with the trick line at its longest as two lines and as one string, the longest place name in the pointer, the three longest level-up choices and the longest spot found | 16 parts each on the screen and clear of every other in all 16 cases at all three sizes; on `main` at 26e4576 all 16 failed (the health bar over the legend, the trick keys over the legend, the XP bar in the trick keys, the trick line over the pointer); the HUD's trick keys read `trick_keys_text()` in every mode; three rides of `trace_game_mode.gd` on three riders, 87,358 ticks, byte for byte `main`'s | ✅ headless; a person on a display still to look |
| The camera down a hill and the keys that work now (`probe_chase_camera.gd`, `test_ride_mode.gd`, task U9): W3's six runs on the autopilot and five with the tuck held, behind the old camera and the new; each state's keys on the four riders in the four modes at the three sizes | All 11 rides the same to the bit on every tick; the ray to the head blocked in no frame, the eye never under 3 m; every state's keys on the screen and the bars unmoved; a hop leaves the snow's keys up |
| The HUD under the pages and the map (`test_ride_mode.gd`, `test_map_labels.gd`, `picker_layout.gd`, task U7): the four riders in a free-ride with the controls page open and with the map G opens; the menu's bus prompt and the longest find under the controls page, the Settings, the lobby and the map's pick; the you-are-here on each named mark of Seattle and the ski areas, facing 16 ways; every picker row with every best and medal held and every fold open, on Seattle and Crystal | At 1920 x 1080, 1280 x 720 and 2560 x 1080 (the map at 3024 x 1898 too): nothing of the HUD under any page or the map; the menu's two lines clear of the picker and of each other; the triangle, 7 px to its tip, on no name; no wrap between a figure and the word beside it, or inside "prone and standing". On `main` at 2a8f436 each failed: the distance, the XP bar and the trick keys under the controls page; seven of the HUD's parts under the map; the find banner over the score, the spot line and the picker, and under every page; the triangle at 13 px on a name 21 times on Seattle and 3 to 5 times on each ski area; "of / 2" on Seattle's run 9, "prone and / standing" and "153 / m" at Crystal | ✅ headless; a person on a display still to look |
| Scoring (`test_ride_mode.gd`, `test_rider_physics.gd`): a scripted trick sequence on the rider's own signals on a Trick run, a boost meter held and let go on a timed run, and the thrust on the flat on all three profiles | 360 + Safety (2,000) clean and a Backflip (1,500, hard) chain to 3,500 ×2 and bank at 7,000 after 3 s; a 720 is lost to a crash; a grind, a wall ride and a manual (1,500 each) bank ×3 at the finish: 20,500. It is read back from the file, a worse run leaves it, and the menu shows it. A 720 fills half the meter; 1 s held spends a fifth at 1.5 m/s²; in the air it holds, empty it stops, a hard Backflip fills 0.375; a Trick run fills but doesn't spend. A boosted 1:25 goes beside a clean 1:30 and the button reads both, labelled, after a reload; a clean 1:28 moves only the clean best, a boosted 1:27 moves neither, and a web counts as an assist too. A save with no mark loads as clean, and one S4 marked boosted as assisted. Ghosts keep a file for each category. Thrust on the flat from 12 m/s for 2 s: 13.74 m/s on skis and 13.43 on the board and the snowskate, each its integrated figure, 2.88 and 2.81 m/s more than without; standing or braking it adds nothing | ✅ the score fixed; best scores kept as best times are; the meter as specified; a clean best and an assisted one, neither displacing the other |
| Judges (`test_events.gd`): a scripted big air final from a seed, a scripted slopestyle, a scripted freeride on `Judging.Watch`'s frames with and without a 3 s stop, three real jumps with tricks on J1's big air, and scripted landings along Kinnear Park's line going back and a real run down it | Seed 2026: 89.25, 61.25 (the repeat), 58.50, counting 147.75 and not the repeat's 150.50; the same seed gives the same marks, another seed others; six judges a jump, the high and low out. The freeride scores 65.25, and 62.25 with a 3 s stop or side-slip: every judge 3 lower. Deductions 1–3, 15–20 by their bands. The real jumps: 72.25, 47.25, 65.50, 137.75, silver. Going back on Kinnear Park's line: a 1080 at 370 m counts, and after R to 300 m it doesn't, from there or from 360 m, nor does a rail, until past 370 m, nor a wall ride or a manual there, and each of the four counts as void, where before I7 only the landing did; the run's difficulty is 10.67, not 18.67. Ridden forward with tricks, 0.00 m back and 0 hits void. A crashed Backflip stays off the career's list, and landing it next counts as new | ✅ the same from a seed; a repeated trick counts once; a 3 s stop loses 3 points; ground scores once; a crash isn't landed |
| Events (`test_events.gd`): scripted score lists through the rankings and the score hook; the picker's layout on Seattle (U2); the Admiral Way cross ridden end to end on J1's course against 15 rivals, with the autopilot as the rider on the best line at the most a rival can reach, then Seattle loaded again and the Lumen Field big air's three jumps ridden with a scripted hook; the Cowboy Cliffs freeride ridden from its gate, then the rider moved 100 m off the line | slopestyle B 80 > C 71.5 > A 71.5 (on the other run) > D 55; big air B 160 > D 142 > A 140 (its second backflip not counted) > C 95 (one trick three times: one jump counts). All 15 rivals ride the qualification with no wall hit, and none falls: Theo and Otis, who share a line 1 m left of
the course's, fell at berm 2's start (task J2) from I18 to T8 and now finish in 108.0 and 108.5 s; the rider qualifies 1st
of 16 in 107.0 s (107.47 s before J2, 107.87 s before I18, 108.95 s before I21); the quarterfinals hold every rider once, seeds k, 9 − k, 8 + k, 17 − k; it rides its quarterfinal, semifinal and big final against three rivals each with no wall hit by anyone, and takes gold, 1st in the big final (bronze, 3rd, before I18, silver before I21, and gold when this row was first written), a place that its own knocks on the line it shares with them make no measure of pace; the small final holds the semifinals' 3rd and 4th; the medal is read back from the career file and shown in the picker. The big air starts 0.00 m from the in-run's top; its three jumps, all without tricks, reach the hook, and only the best (95 of 95, 92 and 40) counts: bronze. The freeride starts 0.00 m from its gate, 280 m over the arch, and finishes through the arch, 0.0 m from its middle, in 78.6 s (0.9 m and 77.3 s before I18), put back 0 times; 100 m off the line it rides on 3 s later, 103 m off | ✅ the rankings as the rules give them; a 16-rider cross from qualification to its final with no wall hit; a medal from the big final kept across a restart; the big air's jumps counted by the rule; the freeride through its arch and never put back on the line |
| Ghosts and rivals (`test_rivals.gd`): a ride recorded and replayed four ways (Ghosts and rivals, above); each of the ten runs raced by the plain autopilot and three rivals; a rival knocked down, across a restart, then all three at their worst grudge | The replay at most 0.0001 m off the ride it recorded, and the same inputs through the physics again 0.0000 m off. With the rider passing through them, all three rivals finish all ten runs with no wall hit, each over the plain autopilot's limits, in a finish order that goes by the line, with the place, time and medal in the career file (with touches on, Known limits above). A brush at 1 m/s closing knocks nobody down; 5 m/s closing does, each rider left at 12.5 m/s; the grudge is read back after a restart at 10.65 m/s² and 32.65 m/s for 10 and 32, and that rival steers at the rider from 6 m and knocks it down. With every grudge at its most all three are faster than without, with no wall hit | ✅ the replay within 0.1 m; no wall hit on any run with the rider passing through; every rival over 6 m/s² and 26 m/s; the grudge faster, with no wall hit |
| Multiplayer (`test_net.gd`, tasks M1 and G19): a host and two clients as three Godot processes on 127.0.0.1, each with Seattle loaded, the lobby pressed as a player would; two heats of the Admiral Way cross under the autopilot in real time, each process stopped for 120 ms at speed in the first, and Cy quitting the game 30 s into the second | Each draws every other rider 0.270 m at worst from where it was 100 ms before (0.229 m at the 99th percentile) in heat 1, 0.198 m in heat 2, on the Windows desktop with the ground and buildings near the cross; with `net.gd` as it was before G19, 1.179 m and all six pairs over. Every state taken, none lost; all three hold Ana 1:50.183, Cy 1:51.667 and Ben 1:54.817 to the frame (1:50.650, 1:51.783 and 1:55.450 when I21 merged, and 1:51.750, 1:52.900 and 1:56.567 before it read no turn past a line's end); after Cy quits, Ana and Ben ride on to the line in the same frames and hold Cy out and last; a client sends 1,476 B/s (2,147 with UDP and IP), the host 8,445 B/s | ✅ within the task's 0.5 m, through stalls of 120 ms; the finish to the frame; the heat rides on without the one who quit. The whole map's run waits for the Mac's nightly gate. Nobody has looked at the lobby on a display or played a heat over a real network |
| The race's name tags (`test_rivals.gd`'s part 5, task U5): First Hill's race with a ghost out, at 1920 x 1080, 1280 x 720 and 2560 x 1080, at the count and 2, 5 and 10 s in on the chase camera, and the field moved onto one spot 150 px from the top of the screen | every tag in front of the camera shown with a screen rect (from `unproject_position()` and its text's measured size) that crosses no other and lies on the screen, or hidden by the rule (behind the camera, off the screen, or no room under the top), and the nearest rival's shown, at all 15 moments; on `main` at 667ba69 the `Label3D`s crossed at all 15, the count included; the eleven races of parts 3 and 4 hash the same as `main`'s | ✅ headless; a person on a display still to look |
| Events at the ski areas (`test_resort_events.gd`): the Brennan's Trail cross from qualification to its final, the picker's layout on Crystal (U2), the Queens cross on both riders, the Exterminator on both riders, the Bear Pits freeride on both riders and then 100 m off the line; then each cross started again, Brennan's twice and Queens five times | The ground strip 0.000 m from Terrain3D's own collision by 385 rays. Brennan's, on skis against 15 rivals: 65.4 s (65.8 s before I20, 67.0 s before I18), seeded 1st, 1st in the big final, gold kept in the career file and shown in the picker, no wall hit. Queens: 64.2 s on skis, 1st in each round and 1st of 16; and 72.1 s on the board, seeded 10th, 3rd in its quarterfinal and 10th (from I18 to I20 64.6 s on skis, knocked down in its semifinal and 5th of 16, and 72.2 s on the board, 10th; before I18 64.7 s on skis, 1st in each round and 1st of 16, and 72.3 s on the board, 9th; 65.1 and 72.6 s before I21, in the same places; this row's 70.5 s, 2nd place and silver for Brennan's, and the knock-downs and 5th and 13th places for Queens, were written on 2026-11-03, and `main` no longer rides them so), on the lines read for the ski run (9th, not knocked down, before I7 kept them: the board read its own after the ski run, on which its rivals rode from 0.1 s faster to 2.6 s slower than on the ski run's; the 13 who hold no grudge from Brennan's ride the board start as in a newly loaded scene, to the tenth, and Mina and Ines, who do, as on the ski start). The Exterminator: 92.9 s and 93.6 s (96.3 and 97.1 s before I20, 95.7 and 96.3 s before I18), under gold's 99 s. Bear Pits: through the arch in 41.9 and 42.0 s, with no fall, put back 0 times, scoring 72.75 and 72.50 of 100, silver, in this gate (43.2 s on both before I20; 47.7 and 47.8 s before I18, each falling once at 157 m, scoring 44.50 and 43.25; the test doesn't seed the panel's noise, so a few points move from gate to gate). Started again, each cross keeps one set of its lines (Queens kept 7 after five starts before I7), and their rays meet none of the start's own strip, where a plain ray meets it 3 times of 3 (Brennan's met it 3 times before I7) | ✅ every event finishes on its ski area's ground, on each rider the box names |
| Biathlon (`test_biathlon.gd`): scripted shots through the target geometry; the heart and the sway measured off their sines; the Hiawatha Playfield biathlon ridden by the autopilot with scripted shooting, then on its own, then a bout on the keys, then knocked down before R and before a put-back onto the penalty loop; the race's order (I7) | Prone hits at 22 mm off a centre and misses at 23; standing hits at 57 and misses at 58; a target already down takes no second hit. From 86 % of maximum heart rate at rest to 67.0 % in 27.9 s, against the figure's 67 %. Off a hard climb the sway's rms is 23.8 mm prone and 63.0 mm standing, and after 5 min at rest 18.6 and 40.5. Scripted, 3 of 5 prone and 4 of 5 standing: 3 laps of 149.8 m at 25.0 s each, the loop in 109.3 s with no falls, stopping within 4 m of the mat, 168 bpm on arrival and 133 at the bout's end, finishing in 7:40.4, 5.5 s of that the test leaving it off the oval. Jumped to the end of its laps or across the oval, the rider is still owed them, and left off it is put back. On its own, 5 of 5 prone and 3 of 5 standing, two penalty laps, 7:08.43 (4 of 5 and 5 of 5 in 6:44.15 before I21; 4 of 5 twice and 7:09.75 before each bout let the breath go, I1). On the snowboard, 5 of 5 and 4 of 5, 6:50.18 with no falls. Knocked down twice, 2 falls counted of 2 and the result says "2 falls" (0 before I7, and no count shown). No script but `biathlon.gd` writes the race's fields (7 writes in `ride.gd` before I7), the ride is on the mat on exactly the frames the race is (85,445 of 85,445), and once finished the race has no stance (before, an out-of-bounds read) | ✅ scored by the rule's sizes; the recovery at its cited rate; every miss a lap the course enforces; the run finishes |
| Secret buildings (`test_secrets.gd`, two runs, the second a new process; `secret_library.py --verify`): the Central Library's floors read back with rays against their cited figures, its walls ridden into, the whole run under the autopilot, and a find kept over a restart | Length 782 m of 800, pitch 2.00° of 2°, a level 3.00 m, Level 3 to the Spiral 16.20 m, the Living Room 15.24 m. In the door, up the elevator, down the Spiral and out on skis and on the board, with no wall hit and no fall. The find survives a restart: the door stays open, and the menu offers the run, which the game's own ride takes up the elevator. On a free-ride (task I6) the car stands at the lobby for the next ride, goes back down in 11.4 s of its 12.1 s up, F 1 s up is refused, the ride going on to the top, and a rider in with the car still 37.1 m up waits at the door, 0.000 m moved, for the 7.4 s it takes to come down. The inside stays inside the shell, and the terrain's holes stay inside the walls (Secret buildings, above). The 4th Avenue passage is clear of the hill: 48 rays down meet its floor and 48 up its ceiling, the least clearance 3.600 m (task E3). Each building's cut reaches the drawn terrain, not only the collision: Terrain3D sends each map it changes to the GPU for its region (the library's height and control maps, Suzzallo's and the Underground's height maps), where on `main` none went | ✅ all but a look at it, which needs a display |
| Zombie survival (`test_survival.gd`): the run as plain logic on a made map, then its rules on the city, a ride trace with and without zombies, a course mid-event, and the whole event under the autopilot | One seed gives the same kills, level and time of death twice, another different ones. At rest 8,000 spawns are within 4.8 % of even in 8 sectors, at 20 m/s 93 % are ahead, the cap of 300 holds 5:00 into the swarm, and rays of the test's own find none on water or a roof at Alki, the piers or Smith Tower. 24 walkers at a made block all go round it, and at a real block by Smith Tower 11 of 14 go round and 3 stop short, none under its roof. The rifle hits 90 % at rest and 60 % at maximum heart rate on a walker at 30 m, and each weapon's damage, pierce and area hold against a fixed crowd. 129 fields of the rider and its profile are unchanged by all 45 upgrades, and 3,600 ticks among zombies match 3,600 with none to full precision. A course pays its checkpoints and chest, leaving it costs no reset, and a shuttle drops the rider at the next start with the clock on. From 120 m up the Admiral Way cross's 23° finish, the autopilot's stop first stands 7.2 m short of the end on skis and 6.9 m on the board, inside the marker's 12 m and never past the end, and the shuttle takes the rider after 14.5 and 14.6 s; before I24 it stood 30 m past the end and took 44.2 s on skis. From 300 m up, above the bend, the stop stands the snowskate 5.3 m from the end and the shuttle takes it after 55.7 s (4.0 m and 57.5 s before I20); each of the three stops once. Taken over at 11.9 m/s 60 m before the end, the snowskate runs 22.8 m past it and has its shuttle after 34.5 s. The whole event ends in the swarm on both riders (Zombie survival, above), and reaches the career file. A tick at the cap, its least time of three passes (Zombie survival, "Timing it on a busy machine"): 0.25 ms on average and 1.04 ms at the 99th percentile in the gate, 1.11 to 1.66 ms beside 24 busy processes and other work, where one pass alone reads 11 to 17 ms; with 3 ms more work in each tick it reads over 4 ms and fails, quiet and busy | ✅ all but the playtest, which needs a person |
| The sun and the graphics presets (`test_settings.gd`): the sun against NOAA's published day spreadsheet (its table for 40° N, 105° W, 21 Jun 2010, at 04:00, 12:00, 14:00 and 20:00) and, over the Space Needle at the game's 20 Feb 2027, 14:00 PST, against that spreadsheet's equations and the US Naval Observatory's almanac; each preset applied, saved, read back from disk and applied again, then the viewport's, the environment's and the sun's values read back off Seattle and Mt. Baker; Medium against the scene as built | NOAA's table to 7 × 10⁻¹³°; Seattle 27.8121° up from 207.1099°, as NOAA's equations give, and from USNO 0.002° in geometric height (27.7816° to 27.7796°) and 0.006° in azimuth; 4/4 presets read back; Medium is the scene as built bar the sun's 0.42° | ✅ NOAA within 10⁻⁶°, USNO within 0.01°, every value read back |
| Seattle's snow surface (`test_snow.gd`, task V10): `snow_mask`'s own line of shader code evaluated on every colour `50_export_engine.py`, `r50_export.py` and the landmarks paint the ground, read from those files; the splice on the shader this Terrain3D writes, run twice, and with each anchor missing or doubled; the material before, during and after, through removal, return, the V3 study and a second Seattle; two instances of one map at once, leaving in either order, a terrain freed before its surface and a copy of a dressed material; a shader that isn't there and one that changed; 81 heights across the city with the snow on and off. Seattle is loaded on High whatever the saved settings or `SKIATTLE_PRESET` say. Headless compiles no shader, so the picture needs a display | 5 snow colours at 1 and 14 others at 0; one of each include; the map's material as it was, with its parameters, every time; one collision body through six presets; heights equal | ✅ exact. With the snow put on a copy of the material instead, as before V16, it fails |
| Tracks and powder (`test_snow_contact.gd`, task V11), read from the signal each groove sends, since headless Godot keeps no MultiMesh data: all six profiles on a rider set by hand, through a pop, the air, water, a grind, a wall ride, a crash, a walk, a respawn, a helicopter drop, a bus, a lift, a pause and a profile switch; a hard bend either way; the ring past two wraps; the game's random numbers over a ride, a respawn, a landing and a crash; the four presets switched live; the node out of the tree and back; on Seattle, the cut against the collision on a side slope, a bridge, a pier, a roof and a kicker, and the V3 study; then two rides through the `Ride` node with the tracks on and off (`tools/validate.sh`). Headless compiles no shader, so the picture needs a display | Two tracks or one at the plank's width; no groove laid off the snow or across a move; each groove 3 to 7 mm past the next one's start on the outside of a bend of 14° a groove; no random number drawn; 26,598 grooves in 12,000 slots, 4 nodes throughout; none on Low and Medium; -0.004 to 0.030 m over the collision; the ride's trace identical over 3,962 ticks | ✅ the trace to the last digit |
| Notes to an agent (`test_dev_chat.gd`, task G18): F1, typing, a mark and Enter as real key and mouse events on a ride in Seattle, with a stand-in for `t3-feedback` | the picture is taken before the window is up; the keys that steer, open the map and pause write in the note and do nothing else; the note holds the ride's place to 2 cm; `t3-feedback` gets the note's folder and the commit; a refusal keeps the note, and the next try sends the same one; the reply shows on the screen; Esc leaves a paused game paused | ✅ |
| Seattle's light (`test_city_light.gd`, task V6; the setting itself in `test_settings.gd`): every light on every preset switched live on one loaded Seattle, reading back the environment, sky, sun, rooms, glints and snowfall, then seven changes in another order; the snowfall under the game's chase and free cameras and two others standing for the scope's and the helicopter's, and at the lamps and doors of each secret building; the V3 study set up as its launcher does in its three lights over three of the map's; Baker beside Seattle, the light leaving and coming back, and a second Seattle; each preset's light, files with no light or an unknown one, and `SKIATTLE_LIGHT` alone and over a preset. Headless draws nothing, so the picture needs a display | 16 of 16 pairs of light and preset, one sun and at most one snowfall in each; day the same after the other three; the snowfall 6 m over the viewport's camera and 6 m before a level one at all 10 places, none in the Central Library, Suzzallo or the Underground, and gone with the light, the preset and the map; the city's dusk, morning and overcast equal the study's on every property of the environment, sky and sun but the sun's width; the study the same over each light; `environment.tres` as it was after every step | ✅ every value read back |
| Near-detail cells (`test_visual_cells.gd`, task V12), on a made-up provider whose builds come late: keys on both sides of zero and on cell and tile edges; a path over a tile's corner, back, round it and a 5.7 km jump, with each update checked; where it stops, the cells up against a brute-force scan; a jump away and back with builds running; ten times the far cells; three cameras swapped in the viewport; each preset; the node leaving the tree with builds running, also eight 80 ms worker tasks in flight; a header with the contract under `grid`; camera frames that aren't numbers; a long frame that isn't a jump; `request_replan()`; a cell its provider no longer has; `is_settled()` when off; a tight cap with the camera dithering over a tie, and over `load_m`; V14's `index.json` and its masks, where the checkout has built them | One owner a cell, one of its two visuals up and every budget kept after every update; no cell rebuilt in two more laps round the corner; 8 of 8 late answers thrown away; the queue stays within 64 cells; the far cells change no count; Low, Medium and leaving free every node; no cell built or taken down while dithering | ✅ |
| Winter trees (`test_winter_trees.gd`, task V13), on Seattle's own tiles: five tiles sorted by cell against their files and `MultiMesh`es, also with one kind or none; the levels' shares at every 0.1 m to 400 m; the detailed crowns against the V3 study's own meshes; at Interlaken, Kinnear, First Hill, woods off every course and open water, who draws each tree within 300 m, counted from the nodes' own buffers, masks and materials, on the jump's frame and once settled; Interlaken's line there and back at 40, 25 and 25 m/s with each update checked; each preset; `TreeCollision` with the crowns and without; a map that leaves the tree after 0 to 8 updates; `detach()` and quitting with tasks running | Six crowns the study's, vertex for vertex; 25,204 trees once each, in their cell, with the file's transform; 0 of 4,491 trees drawn other than once; 0 cells swapped within 180 m; 0 `MultiMesh`es written; at most 12 batches a cell; the same counts after the last two loops; the tiles' own materials back in the frame of the switch; every task waited for, once | ✅ |
| Street kits (`test_street_detail.gd`, task V7), on V14's sites: no index, refused ones and a tile file that is gone; the masks against a tenth of the tile files; the tile store under eight threads; those tiles' 22,995 sites dealt and dressed one by one; then four places in `seattle.tscn`, their fronts, doors and landings against the windows `facade_layout.gd` gives for the building meshes' own vertices; the first place again after the others; the lights by the setting, under a study that holds the day and by hand; 64 lamps in one cell; the four places with the winter trees up too; 40 jumps, six worlds freed and the process quitting, each with builds running | Nothing is registered and nothing fails without the data. 10,240 of 10,240 cells as the masks say. No uncertain site has a piece at its foot, none of 491 pairs of neighbours is alike, and the lowest piece past 1.6 m is 2.54 m over the ground. At most 6 draw calls in a cell, instance colours on every batch, no collider, no piece twice. Every fade ends by the 160 m a cell can come up at. 76 cells at most with the trees, of 160. 214 fronts, 50 doors and 496 landings are 0.000 m off the drawn windows. 29 of 29 cells come back the same to the bit. 8 lights at most, always the nearest, and none changes by over 5 % in a 0.25 m step. Every worker task is waited for. In 15 to 18 s | ✅ headless; the look, the fades and the frame time are for a person at a display |
| One look across Seattle (`test_one_look.gd`, task V8), every layer up together: the HUD's bars over black, over sunlit snow and over Color.WHITE, and the survival arrow's outline; both V3 routes at 30 m/s with the winter trees and the street kits in one `VisualCells`, 200 m past a cell's edge and back, and pacing over the edge; the order things fade in, read from the nodes, from the street and from 45 m up, and what shows as each cell of kits comes up; the four lights on the four presets; then Baker by bus and back | fills at least 3.6:1 off their track, over black, sunlit snow and Color.WHITE, and the arrow 16.6:1 off its line; at most 110 of 160 cells held and none turned away, 9 of 395 built twice and none of those within 210 m, every cell up before its first piece could show, every batch of the kits drawn at 0.000 as its cell came up on both routes and from 45 m up, where up to 0.5 would pass, nothing built by pacing; the fine props go first in every cell, the kits by 160 m and the first building at 3,200 m; all 16 mixes give each layer the state its preset has and the one light; in Baker nothing of Seattle's is left, and back in Seattle there are the same 10,577 nodes, 3 listeners on Settings and no orphans; no engine or script error in any of it. 47 s | ✅ all pass. With the cap cut to 90, the powder unhooked from the light or a stray listener it fails on each |
| The winter pass on the ski areas (`test_resort_winter.gd`, task V16), one trip by bus, Seattle, Baker, Stevens, Crystal and Seattle: each area's terrain colours every 8 m through `snow_mask`; who draws each tree within 300 m of a run through the trees, and 1 km down it at 40 m/s; the tiles once the camera has gone; `TreeCollision` with the crowns and without; the six profiles' grooves against the collision; Low, Ultra, Medium and High chosen live, and every light; no street kit; what is left of each map after it. Then six rides through the `Ride` node on High and again on Low (`tools/validate.sh`). Headless compiles no shader, so the picture needs a display | 2.7 million points, snow at 1 and rock, road and canopy at 0; 0 of 5,327 trees drawn other than once; the nearest cell still to come 237 m off where the crowns hand over by 180 m, and 172 m at Crystal, where they do by 108 m; the map's materials as built in the call that switches, on one collision body; nothing of the last map left on any of four legs; 10,556 nodes before and after; the six rides the same over 5,406 ticks | ✅ exact |
| Sound (`test_sound.gd`, under the Dummy audio driver, whose mixer runs): Seattle's first run on the autopilot for 20 s; the rules with the rider held at 20 m/s; scripted signals; every sound's level and seam; the three volumes through a scratch file and the bus peaks they give; then the same ride with the Sound node gone (`tools/validate.sh`) | The beeps on the count's three frames, and one beep for a 3 shown either side of a trip to the free camera (task I6). 5.2 to 18.4 m/s adds 6.0 dB of hiss and 17.7 dB of wind. A tuck is 3.57 dB under standing, 10 log10(0.22/0.5). A landing at 1.0 m is -7.78 dB and a crash at 3.5 m -2.34 dB. Muted reads -200 dB on every bus. The ride's trace is identical over 1,381 frames | ✅ the rules to 0.01 dB; the trace to the last digit |
| Built features (`test_features.gd`): every 0.5 m along each of the 12, on its axis and 0.1 m inside both edges, and every 0.5 m across a berm, a ray down against the features' layer; each feature's ends against the ground, a berm's every 0.1 m across (task J2); the rider set going off the big air's lip at 15, 16.5 and 18 m/s, its touchdown's EFH read from the contact's normal and the velocity into it; then ridden up the kicker with no jump for the same speeds; the rider's capsule pressed 1 cm into the big air's side wall and into a 25° slope that meets it, at 8 spots, with the slope in the world before the features and after them (task T8) | 14,993 rays hit their own feature, at most 0.035 m off `features.json` (on berm 4's curve); every end within 0.06 m of the ground on its axis, and every berm's within 0.13 m across its whole width; the big air lands at 1.55, 1.47 and 1.50 m EFH, as `rider.gd` reads them too, and 13 m/s comes down on the deck at 4.34 m; ridden up, it reaches the lip within 0.08 m/s of each speed, leaves at 25.0° and lands at 1.49, 1.49 and 1.51 m EFH; pushed out of both alike at 8 of 8 spots | ✅ every profile within 0.1 m; every soft speed at 1.8 m EFH or less, and within 1° of the takeoff ridden up; the same push to the bit in either order |
| Wall rides (`test_rider_physics.gd`), on all three profiles: at 12 m/s, 25° off a test wall with the hold, along it for the distance the stated rule predicts (the rule integrated in the test, within 5 %) and up it, landing clean; without the hold, at 5 m/s, at 70° off it and in a 3° brush no ride, and at 10.3 m/s into it a crash; over a 3 m wall's top, wall to wall, off a bank, and met going down a 15° street; rising at 6–7.5 m/s at a 3 m wall, no crash, a stumble on the edge at 7 m/s and clean on the top at 7.5 m/s. Off a rail's end straight onto a wall, the drop back down keeps its EFH; rising over a 3 m `wall` spot, no lock on the way up. With E held at a wall whose collider is not built, no ride; a trunk standing 6 cm proud of a wall's face ridden past and landed; a wall's end where something unbuilt turns 20° in, the ride ends; something unbuilt across the wall at 11 m/s, a crash. In the city (`test_wall_rides.gd`), on all three, 12 `wall` spots of 3 m or more and 12 facades beside the hand-picked runs, each from a clear run-in | Test wall 8.78 m against 8.79 m predicted, 0.87 m up, clean at 0.85 m EFH, on skis and the board; 6.39 m against 6.40 m, clean at 0.44 m EFH, on the snowskate. City 12/12 spots and 12/12 facades ridden on each, none gaining more than 0.25 m of height's energy from the frame before the wall | ✅ within 5 %; ≥ 90 % of the sites |
| Free-ride (`test_free_ride.gd`): 60 s of pushing on skis along South Michigan Street (0.94 m of relief in the 397 m ridden), then 60 s at rest; the map's marks, picture and picks; put under the ground, past the map's edge and in Elliott Bay; into each of Seattle's five gates; 5 minutes with the autopilot wandering in Georgetown and West Seattle on skis and at Stevens Pass on the board; the bus there and back | 6.80 m/s at the end and 6.82 over the last 10 s, against the cited 6.8 ± 10 %, reached in 3.5 s, with no falls and 0.1 m off the street's line. The heart 70 to 156 bpm, then 155 to 96. 21 run starts, 2 bus stops, 5 gates; picks land 0.0 m off, or on a street from Lake Union (132 m) and a roof (27 m). Each put-back goes to the nearest clear place and ends on the snow within 0.02 m of the ground. Each gate starts its event and Esc comes back, with the skis' push at 6.0 m/s in the event and 6.8 in the ride. Sessions of 1.0, 0.9 and 2.0 km, up to 1,757, 1,305 and 4,464 m from any run's line, with no reset but one off the map at Stevens, the same with the step-up's budget as with none | ✅ within 10 %; resets only off the map or sunk |
| The free-ride map's names (`test_map_labels.gd`, task U4): Seattle and each ski area with the root at 1920 × 1080, 1280 × 720, 2560 × 1080 (U7) and 3024 × 1898, `labels()` measured in the theme's default font at 14 px | Seattle 16 labels for its 22 named marks, Baker 3 for 4, Stevens 4 and Crystal 5, none left out at any root; no two rects intersect, none within 6 px of another mark's symbol, each inside the map and holding its text, each name once, and the same placed afresh. Two hang on 18 px leaders on Seattle at 1920 × 1080 and one at Stevens. On `main` at 5dba239, before U4, the same check finds 32 overlapping pairs and three names twice on Seattle, the Legendary Banked Slalom twice at Baker, and two overlaps at Crystal | ✅ every name placed, clear of the rest |
| Skins in a free-ride (`test_free_ride.gd`, task D4): T on South Michigan Street; the menu's On skins picked at the Spring Street bus stop's mark, and a rider off the bus from Stevens Pass boarded on skins, each walking 20 s up the steepest clear way from there; W up a 20° plane put 2,000 m up over the map's origin until the step-up's budget is spent and 10 s after, then T, a kick turn on the keys and 100 m of height on skins; steering, the pause and W let go after it; R on skins and changing over; `tour_from()` in a gate; W up the plane in an event ridden into from the ride | T on skins in 2 s and back, on the free-ride's 6.8 m/s push. From the bus stop's mark, 20 s up ground pitched 3.0 to 8.0° along the plank: 11.59 m walked against Munter's 11.58, 193 m/h up; off the bus, 11.60 m against 11.59. Stepping up at 1,229 m/h against T1's 1,231 for 9.99 m, then 0.099 m more in 10 s, the HUD "No step-up left: T for skins". The kick turn at real time; 100 m up in 19:06.0 on the clock and of simulated time (Munter's 19:07.3), in 72.2 s of real time at up to 16 times, 314 m/h; real time again steering, paused and with W let go; R "Back on the street, on skins", and changing over "the change-over stopped"; the gate starts nothing; the event steps up 15.4 m in 45 s, with no budget, and the ride after it has its 10 m back | ✅ the walks and the climb within 5 % of Munter's, the step-up within 5 % of T1's; the clock within 10⁻⁶ s of the ticks; the real time under an eighth of the simulated |
| The Sound (`test_puget_sound.gd`, task O1): a ray at each corner of the AOI; a skier dropped from 2 m 1 km and 4 km from the origin on one bearing; set down standing at 13 m/s heading out to sea in Elliott Bay 900 m from the origin, 300 m off Alki Beach and 300 m off the Fauntleroy dock, free-riding; then on the High Point run beside the dock; then the survival's, the heli's and the rivals' readings over Alki's shore and Green Lake | The water at 3.927 m at all four corners. Both drops meet it at 3.9270 m, 0.000000 m apart (under the old limit the 4 km one met the sea bed at −27.38 m). All three skims plane, slow every tick and sink after 38.24 m in 3.98 s, 239 ticks, and are put back 2.02 s later; beside the dock, back at the checkpoint at 4,700 m, 0.00 m from its place. On Alki's shore at 4.86 m, with the plane 0.93 m under it and no ground collider built, the survival, the heli and the rivals read ground; on Green Lake, its water 0.65 m under the ground, water | ✅ the same skim to the tick inside and outside the old square; the same height to 1 mm; lakes read as before |
| Heli (`test_heli.gd`): shut until the city's goal opens it; H holds the rider while the steering keys move the map's cursor; one whole flight watched frame by frame, with the riding HUD, the line and the pickup's view of the heli, and a pickup in a street downtown (R6); a drop to each of Seattle's 21 run starts, its 2 bus stops and 5 gates, each ski area's top lift on all three planks, and 50 random points on each of the four maps | Every landing on a collider that is the first thing a ray from the sky meets, the body touching nothing, over the terrain, under no lift's ropes, clean, and still so 0.5 s later: fell at most 1.29 m from the door, at most 1.23 m EFH against the cited cap of 1.5 m. The same checks fail for a rider inside a tower, half through its roof, 3 m over it, under the terrain and on Lake Union. On the watched flight the riding HUD is down from H to the drop and back as it lands; the line falls from 136 to 0 s, within 0.5 s of the distance left at 252 km/h; and the pickup's camera sees the heli in all 120 frames there and in the street downtown, 712 and 619 px across at the end against the 480 asked (before R6: the HUD up all flight, the line at 136 s throughout, the heli hidden in 51 and 59 frames) | ✅ no drop over the cap |
| On foot (`test_walker.gd`): out of the bindings on South Michigan Street; up the Blaine Street Stairs; a curtain wall, a blank wall and a ledge; a punched-window facade to its roof and riding off it on skis and the snowskate; 60 s up Smith Tower; three 5-minute random walks (a stairway, a steep hillside, a building and its roof) with a look every 0.1 s for a mesh around the walker, which is shown to see one from inside a building; off the end of the Fauntleroy dock into the Sound; the bus to Stevens Pass and walking there | 1.093 m/s against the cited 1.111 ± 5 %. Blaine in 163.1 s against the cited 163.6 ± 10 %. The curtain and blank walls refuse it, and a 1.2 m ledge is mantled. 13.5 m climbed at 5.52 m/min with 8 holds in 4.0 floors. The click-in goes from 0.00 m/s to 0.00, then at most 0.119 m/s in any frame to the roof's edge. In a mesh on none of the looks, and under the collider's ground on no frame. Off the dock 44.0 s in, 19.0 m under the water at the lowest, put back for "sunk" 2.1 s after going under (2.0 s run alone), on foot | ✅ within the cited rates, no mesh, no ground; put back from the Sound |
| Building materials (`test_facades.gd`, task V5): classes and IDs through a mesh's UVs and against `building_id.py`'s own encoding; the facade shader compiled; `facade_layout.gd` on walls worked by hand, masonry and curtain, either side of the world's origin; each of the 236 building tiles of `seattle.tscn` against its glb; the openings worked from a wall's exported normal against those from the imported one, which the shader has; the landmarks' material | 8 IDs up to 2,147,483,647 come back exact in all five classes. All 11,942,623 vertices have a class and an ID, each tile has as many of every UV and colour as its glb, and the 58,153 sampled are where the glb has them with the normal `stored_normal()` gives. No wall's class disagrees with its openings. 45,582 walls' openings are 0.0 mm apart by either normal. The 15 landmark facades have the neutral material and no UV. In 24 s | ✅ headless; no picture of the shader is checked, so the look and the frame time are for a person at a display |
| Trunks and boughs (`test_tree_collision.gd`), on Seattle and each ski area: at a small conifer with 8 m of clear ground before it, a ray at 1 m and one just over the collider, a capsule, and the rider at 5 and 12 m/s on skis and on the board; the ray at a conifer just over the 6 m limit and, in the city, a deciduous tree under it; the camera 2 km away and back; the rider's capsule pressed 1 cm into a trunk and into a 25° slope through its foot, on 8 sides, with the slope built before the cells and after them (task T6) | Each ray stops at the collider's surface, within 0.02 m, and the one over it passes. The capsule stops within 0.03 m of its contact. At 5 m/s the rider stops within 0.02 m of it with no crash, and at 12 m/s crashes at 11.5 m/s into `TreeCollision`, on both profiles. The taller conifer and the deciduous tree, crowns 3.5–4.2 m, stop the ray at the trunk. 2 km away the ray misses, and back it hits. The pressed capsule meets both on all 8 sides and moves the same to the bit either way; with static cells it moved apart on 6 of 8 sides at Stevens (3.78 mm) and 8 of 8 at Crystal (5.46 mm) (What rode before a ride). The frame time is in Forest runs and boughs | ✅ rays within 0.06 m, the capsule and the rider within 0.1 m, the crash by the wall rule, the pressed capsule the same to the bit on every side |
| Street spots in the engine, with physics rays against the spots' layer (`probe_spots.gd`): from each side of the line, a level ray at the bar or ledge top, at every point of the Blaine Street Stairs rail's exported line and every 2 m along every placed spot (a vertical ray on a bank) | Blaine: 151/151 points hit the rail, in the `rail` group, its centre at most 0.02 m off the line. All 1,835 placed colliders are hit everywhere, at most 0.157 m off their lines | ✅ Blaine within 0.2 m; every spot within 0.3 m |
| Street spot samples on full-density returns (`57_verify_street_spots.py`), read by eye against a test fixed before the draw | Plaza ledges 18 of 23 real; gaps 7 of 8, wallrides 2 of 3, banks to walls 1 of 1, roof drops 23 of 23 | ❌ plaza ledges: S8's bar is 20 of 23. The other kinds have no bar: this is their precision |
| Grinds: dropped at 8 m/s on a level test rail, on each plank (`test_rider_physics.gd`), then along all 310 rideable rails at their higher end (`test_grinds.gd`) | The slide is 15.02 m against 15.08 m from the closed form (-0.4 %). All 202 candidate rails lock and 183 are slid end to end; on the longest rail 25° off locks and 45° off misses | ✅ the slide within 5 %; every candidate locks, at least 80 % slid whole |
| The spot book (`test_spot_book.gd`): the 3 m reach and the height band on made spots; a rail ground twice, the Blaine Street Stairs' flagged rail, a wall ridden from the air and a spot cut back from a run; the autopilot down the Admiral Way cross, two timed runs, a line over a stair set and lines beside a ledge, a wall and a rail, with every tick on the snow scanned against all the book's spots, and a physics cast on the spots' layer round every tick; the map loaded again; the map renumbered | 1,319 rideable of 3,317 placed, each under a key of its own. Renumbered, as a rebuild does, the map keeps its finds. The rail and the wall are each found by their own route and the career file has them at once; a second grind adds nothing; Blaine's rail doesn't lock and isn't found. On each ride the book's finds equal the scan's (the cross, Admiral and Queen Anne find none; the stair set, ledge and wall one each, the rail's line two) and the physics confirms the 4 with colliders. After the reload the count and the picker's lines read back, and each run's list matches a scan of its line | ✅ finds equal the scan and the cast; a spot found twice counts once; read back after a reload |
| Webs (`test_rider_physics.gd`), on all three profiles; a shot, the swing and the keys (`test_web.gd`, `test_ride_mode.gd`): a 20 m rope under gravity alone, a shot's limits, the higher anchor, a wall met with no key, a tow up a 20° slope, a shot into nothing, a release at the bottom and high up, and a swing downtown onto a roof | 19.81 m/s at the bottom against the drop's 19.81, at most 0.00002 m/s along the rope, and let go it keeps the speed. With drag 18.32 against 18.34 integrated. A wall 40 m out and 20 m up tows a stopped rider 2.53 m up in 2.5 s (2.47 integrated), and a shot into nothing rides the same to the bit. A tow across the flat meets its own wall at 7.09 m/s, under the 7.67 m/s of a crash. Let go at the bottom it lands clean at 12.8 m/s; let go high it crashes on an EFH of 8.75 m. From First Hill at 24 m/s a scripted swing lands clean on a roof 13.5 m over the ground and rides 81 m and off its edge, on skis, and 83 and 84 m on the board and the deck. A shot from the ground sticks to every landmark tried, T-Mobile Park's roof 63 of 600 and Husky Stadium's 8 of 1,020. A web's higher anchor stands up the wall from the nearest hit, and a wall met on a web at a wall ride's angle is ridden with no key, where the same run with no web isn't. The key shoots, the line and the HUD show it, and a run's end or the autopilot lets go of the web. With the key never pressed all 12 full-precision traces are byte for byte `main`'s (822 rides, 42,709 simulated seconds, `tools/ride_trace.sh`) | ✅ all but the feel, which needs a person |
| The web's views (task W2): the chase camera for 3 s after letting go of each of `test_web.gd`'s six sites' swings on skis, let go on its roof rule and after `capture_ride.gd`'s 4.5 s; the eyes of `capture_ride.gd`'s views from beside, headless | All 2,160 frames have the head in view at 16:9 along a clear ray, 3 m or more from it (the nearest 3.53 m), with nothing as near the eye as its near plane's corners; on `main` at 490331c 7 of the 12 swings failed, the held second site in 138 of 180 frames. All 16 views from beside are clear in the frame they save, with the figure, the first 2 m of its web and nothing nearer over 10 % of it: 14 at the first eye, the first swing's at 1.2 s 20° round from a trunk, the stairs' from the other side of a tree. The eyes are the same at 12 and 60 frames a second, where the rider was up to 4.07 m past the frame's middle before | ✅ headless; a person on a display still to look |
| The secret buildings' views (task G16): `capture_ride.gd -- suzzallo underground`, headless, each view's frame checked by 32 × 18 rays against the collision, the trees' crowns and the course's markers | All 38 views are clear: the named point seen, and nothing but the named building or the ground nearer than half the way on over 10 % of the middle or of the frame. Suzzallo's entrance looks to the elevator's foot, not 35° up into the lobby's ceiling; the Underground from the air looks down First Avenue from over its north end (a roof on 2 % of its frame, where the old eye's roof covered 75 % of the middle). Two took a later try: the sidewalk's, swung 20° (the frontage on 21 % of the frame from the first), and the ride's at 240 m, at 241.6 m (a banner's post down 18 % of the middle at 240 m) | ✅ headless; a person on a display still to look |
| The book against the rider: the same ride traced tick by tick, position and velocity at full precision, through `ride.gd` on `main` and with the book (`trace_game_mode.gd`, since `tools/ride_trace.sh` rides `test_runs.gd`, which removes the Ride node): Admiral to Alki Beach, Queen Anne to the Needle and a line over a stair set, on all three profiles | 87,119 ticks, byte for byte equal (SHA-1 `7731f07`). With the book, each profile finds stair set 1279 on the stair line and saves it, so the find itself is in the comparison; `main` has no book and writes no career file | ✅ identical |
| The career file (`test_career.gd`): a file cut at half, at one byte and at nothing, a second cut file, and JSON that isn't a career; a cut file that can't move and a whole one that won't open; a partial and a whole temp, beside a career and with none; two saves in a row and a reader holding the old file; a temp that can't be written and a rename that can't land; two finds in a physics step; a career dropped with a save due; on the map, the menu's message and leaving the map; then a quit, paused in a run, on the frame of a save, read back in a new process (`career_quit`, `career_after_quit`). A real grind's find in `test_spot_book.gd` | Each cut reads empty and stays byte for byte as `.bad`; no save writes over a held file; each save leaves no temp and a whole file; the reader still reads the old file; two finds write once, after the step, and the grind's find comes with `Engine.is_in_physics_frame()` true and nothing yet in the file; the quit's save is in the file. Breaking each of these in turn fails its check. The read-back has no gate check: it ran once by hand under `ulimit -f 40`, where a 214 kB save returned false and left the career as it was, and without the read-back cut it | ✅ on macOS; not run on Windows |
| Goals (`test_progression.gd`, task Q2, then `progression_restart`, a new process on the files it left): the rules on made careers (the spot goal's count in whole numbers, medals counted once an event, a freeride at 79.90 and at an assisted 80, a peak race on the board and the same run at another map, every run at a ski area with one only at the other, the peaks in order, a medal in Free mode); Seattle on a new career; the spot book's reach rule on the map, at the menu and after 30 physics frames, and on made rails in Elliott Bay, inside the Executive Hotel Pacific and on High Point's start; the Admiral Way cross's 4 stages ridden to their results with the rivals taken off; the spot goal one find short, then its last find over the menu; High Point to the Fauntleroy ferry finished 2 s under the bar with P on for some of it, 1 s over and 1 s under; Free mode and back, twice; Admiral to Alki Beach on the keys, meeting nothing | A new career starts in Career: the three buses greyed with their goals, the snowboard, snowskate and splitboard greyed with the medal each needs, the heli shut, run 1 still on the first screen (368–407 px down the scroll), and at Crystal's stop B offers nothing. The rule finds 1,310 of 1,319 both times (11–16 ms); the goal asks 394; the bay's rail and the hotel's are out of reach and the run's in. The cross's gold opens the board alone and says so on its results line. 393 spots and the library meet nothing; the 394th find says so on the HUD and the picker opens Stevens' bus and the heli at once. 614.27 s with P meets nothing, though it is kept as the best time, and its results line says why; 617.27 s meets nothing; 615.27 s meets the goal and says so; Crystal's and Baker's buses stay closed. Free opens all and says nothing of a goal met in it; the snowskate picked there is skis in Career and the snowskate again in Free, kept in `rider.json` throughout. Admiral's 300 s goes in the career file and asks for a save. The new process reads back Career, the board, the gold, both goals, Admiral's time and the same buses | ✅ each closed thing greyed with its goal; each goal opens only what it opens; read back after a restart |
| The rider's figure (`test_rider_figure.gd`), on all three profiles, on a made flat and 30° slope with the rider's own physics: a tuck, a carve each way, a skid, a jump's crouch and extension with a spin key held, each grab fresh and held, a crash, getting up, switch, a manual and a flick; a grind and a wall ride handed to the figure; prone with the rider paused | Segment lengths within 1 mm of Drillis and Contini's; the head 1.575 and 1.534 m over the soles standing; each pose differs from standing in the joint it names; on skis, 35 cm apart standing and 40 cm in the air, level within 1 cm through a carve, the inside knee at least 29° past the outside one and the inside ski over 8 cm ahead; a held spin winds the spine over 29° against it and whips it over 40° into it off the lip; a grab held 1.5 s folds the knees at least 3° more, together, and moves the grip over 5 cm; a grab's hand within 3 cm of the part it names, the feet within 3 cm of the plank; a pose 95 % of the way in 0.15 s in steps under 30 % of the move; no collision in the figure, and no field of the rider changed by 2,000 poses. Every ride trace matches main's rider to the bit on all 272 runs and all three profiles, 816 rides and 42,046 simulated seconds, and a change of one part in ten million to the air's density shows in the trace (`tools/ride_trace.sh`) | ✅ all but the look, which needs a person |
| Blind recognition, round 1 (10 testers, 21 Oct 2026) | 0/10 named | ❌ see below |
| Blind recognition, round 2 (21 Oct 2026) | 9/10 named: 7 by vantage point, 2 by landmark only; the Volunteer Park water tower was taken for a hospital | ✅ ≥ 8/10 |

### Blind test, round 1, and what changed

Ten people who know Seattle named none of the ten screenshots. Two guessed
the right area (Lake Union, Gas Works) without certainty. The Kerry Park view was
unrecognizable; only the top-down capture of Seattle Center looked right.

| Cause | Fix |
|---|---|
| 5 of 11 cameras were inside or against a building, or under the water or terrain. Placement was never checked, and the first shot read Terrain3D before its regions had loaded. | `85_capture_points.py` places every camera on checked open ground (see the Verification table), and `capture.gd` waits for terrain data and cross-checks the height under each eye |
| Views were street corners no one could name from a real photo either | Ten public vantage points a local names from a photo. Lenses match how people shoot each spot: zoomed for skylines, wide for landmarks close by |
| Nothing recognizable: uniform grey prisms, no trees, no mountains | Facades and snow roofs, 895k lidar trees, Rainier, Baker and the Olympics |
| The Space Needle was hollow (faces wound inward) and hidden inside a 161 m lidar tier cut from a neighbouring footprint | Every structure over 20 m within 30 m of its axis is dropped; the lathe faces outward; open legs |
| 3× hills sank the Needle below the skyline seen from Kerry Park | Towers and mountains stretched 2× (above) |
| The sun shone from the northwest | Real sun position, 20 Feb 2027 14:00 PST: 27.8° up, from 207° |
| Water was a bright sky mirror; the waterfront piers were missing, so buildings stood in the water | Dark water with wave normals; lidar pier decks and the Great Wheel |
| Bridge decks dropped to the ground across lidar gaps, leaving thin "posts" | Decks interpolate across gaps |

Round 2 named 9 of 10. Gas Works, Jose Rizal ("downtown from the south over
I-5"), Seattle Center, the Great Wheel, Kerry Park, Rainier Vista and West Seattle
were named outright. The ferry view was read as West Seattle (downtown across
Elliott Bay), and Seward Park as "Rainier from somewhere". The miss: the
facade shader gave the Volunteer Park water tower an office window grid, so it
read as a hospital tower. The tower now has its own model (`water_tower()` in
`50_export_engine.py`). Round-2 testers have seen that shot, so a fair re-test
of it needs new testers.

`90_preview.py` renders every capture view on the CPU from the engine's own
geometry: Terrain3D's engine heights, the exported meshes and the tree instances. It
matched the round-1 Godot capture of `blind_07` edge for edge. Shading is
approximate, so the Godot captures remain the result that counts. Since V5 it draws every building as a plain wall or a
curtain wall in its facade colour, without the brick, stone and glass finishes: its views are the same, pixel for pixel, as
before V5 (Kerry Park, James Street and `blind_03`).

Things the checks caught and fixed along the way:

- **Terrain3D snaps its import position to the 2 km region grid.** At first the
  terrain sat 1.4 km away from everything else (NGS RMSE 41 m). The origin is now
  region-aligned and the export asserts it.
- **Stray "high noise" returns on the Space Needle.** They had made phantom discs
  in its lathe; per-metre point support and occlusion-aware filling fixed it.
- **Tide and boats in the lake levels.** Boats, docks and houseboats skewed the
  levels until returns within 50 m of structures were dropped.
- **NGS benchmarks with map-scaled positions.** These are digitised from topographic
  maps, accurate only to tens of metres, and produced ±20 m height "errors" on
  hillsides. The engine check uses only marks with adjusted or differential-GPS
  positions. This filter was chosen after seeing the residuals; every position
  class is reported in the JSON.

Known limits:

- The lidar sees only the top of stacked bridge decks. A deck under another (18 OSM ways: I-5's express
  lanes, the Ship Canal Bridge's lower deck) is bridged from its own open stretches, or runs between the
  decks it joins at least 6.5 m (16 ft headroom plus the upper deck) under the deck above, with ramps of
  at most 10 %. Its height there is an estimate.
- Buildings built after the 2021 lidar flight are flat 3 m placeholders, except
  the landmark models built from published dimensions: Founders Hall, the Ocean
  Pavilion, the Overlook Walk, Colman Dock's 2023 entry and Pier 58.
  `verify_models.json` lists these with the cruise ship, the cherry crowns and the
  Broken Obelisk (eight models), each with why the lidar can't check it.
- OSM `height` tags sit a median 4 m below the lidar heights. Lidar includes
  rooftop plant and measures from the lowest adjacent ground.
- Tree kinds come from a classifier where the inventories have no tree: 0.80 balanced accuracy, because the
  DSM's points are about 2 m apart and NAIP is leaf-on, so about 3 in 10 street conifers read as deciduous.
  Collision covers trunks, and the boughs of conifers under 6 m (Forest runs and boughs, above).
- Facade colours are tagged for 1,081 buildings and picked by building class for
  the rest; window grids are regular, not each building's real pattern, and brick, stone or paint is drawn by lot
  (Building materials, above).
- The Space Needle's elevator core is an estimate (60 % of the 5.7 m waist
  radius); the lidar cannot separate it from the legs. Its cars ride up the outside of it (Secret buildings, "The Space
  Needle's deck").
- Lakes outside the lidar area (Sammamish and others) render as flat land.
- The stands under the stadium roofs, which the lidar cannot see, are sections from
  published figures and photographs: Lumen Field's 56 ft cantilever and T-Mobile's
  rows are sourced, Husky Stadium's upper rake, its 10 m overhang and the video
  boards' heights are estimates.
- T-Mobile Park's roof is parked open over the tracks, as it was when the lidar
  was flown. Each stadium's bowl and roof stretch by the tower rule from their own
  tops, so a roof (2×) stands higher over its stands than it does in reality; back
  walls close the gap at Lumen Field and Husky Stadium, with no extra roof
  supports. T-Mobile's upper deck stands about 64 m tall in the engine (45 m real).
- Street rails follow OSM's stair line, the middle of the stair, not its sides: OSM seldom says which side
  a handrail is on. Where a run takes a stair, its rail is cut back from the run, not moved to one side.
  A grind follows that line (Grinds), so a rider on a stair's rail is over the middle of the stair.
- 60 of the placed walls stand over 8 m. The lidar surface over a free-standing wall also takes in hedges,
  trees and buildings beside it (0.24 m high at the median against OSM's heights), so the tallest are
  probably not walls that tall. A stair set is the terrain's 2 m grid, a slope without steps.
- The 40° and 45° limits on rideable spots are judgments from the building codes and skatepark banks,
  not measured from riders.
- The rider's physics is a few terms (above). It falls only on a landing or against a wall: a compression
  on the snow (a steep street running into a level crossing) costs nothing, and nor does an edge caught in a
  turn. A crash has no tumble: the figure lies on its side while its collision capsule stays upright. There
  is no riding switch on skis, so a switch landing brings them round (a board rides on switch), and grabs
  are named by the keys held, not by a hand on the plank. The skier and the boarder are figures built from
  primitives (Rider profiles).
- The 3× relief triples the grade of every knuckle and drop, and the landings off them are that much
  harder: 7 of the 280 runs have a fall on skis and 8 on the snowboard, 10 and 7 before I18 (Falls the autopilot still
  takes, below).
- The autopilot holds 6 m/s² in turns, the snowskate 0.8 of what its edges hold (2.7 m/s² on the flat, I17), and at
  most 26 m/s. At the plan's speed the share leaves the snowskate's edges room for snow falling about 2° across a
  turn, which the plan doesn't read; steeper across it the deck slides out of the turn (4° to its outside: one slide,
  0.34 m outside a 60 m turn). The autopilot brakes only from 1.5 m/s over the plan's speed, so down a slope the
  snowskate comes into turns tighter than about 60 m over its share and runs up to 2.3 m wide of them (I23). It plans
  on the snow under the line, read once
  per run every 0.5 m: the higher of Terrain3D's height and a ray from just over the line (decks, roofs,
  water), since the line's own points can be 6 m apart; and the terrain every metre to 4 m either side of the
  line (`BESIDE_M`), where the rider runs on steep snow (1.2–4.2 m beside it down Cowboy Cliffs, I12), as far
  as it could get there from the line: past a face (more than k·tan 55° above or below the line's snow k m out:
  a bridge's rail, a ravine under it, a wall) it reads nothing. It reads a lip where the rider leaves the snow,
  as `rider.gd` does (task I18). The floor snap holds the rider on any floor within 0.6 m under it, so it
  leaves only past a face (steeper than the snap's 55°, read off the triangle of the terrain's collision:
  Terrain3D's own normals are smoothed, and read 44–48° on High Point's bluff path at 3,237 m where the triangle
  that throws the rider is 59°), where the snow falls from its way further in a physics frame than the snap
  reaches, and off a built takeoff past `SNAP_OFF` (8°). Until I18 it read a lip wherever the snow under the line
  steepened by more than 8° within half a metre, though the snap holds the rider down there at any speed: a
  rollover on the terrain from 5° to 30° read as a lip that lands at 0.49, 1.57–1.58 and 3.15–3.27 m EFH at 8.1, 14.0
  and 19.8 m/s (`test_contracts.gd`), and on Kinnear Park a lip at 139 m that the rider rides on past. From each lip it flies
  the profile over that strip's own snow at every speed from 3 to 27 m/s, and brakes to the fastest that lands
  under 2.5 m EFH, half a metre short of a crash, unless braking would land less than 0.5 m softer (a drop onto
  flat lands as hard at any speed). Braking to land clean (1.5 m) was tried: it
  braked at most lips, and Stevens' Tye Cliffs no longer carried the speed to get up a 52° rise. Each flight
  goes a physics frame at a time as the rider's does, with the rider's tucked drag (`cda_tuck`, the least it
  can hold in the air), so that it lands no softer than planned whether the autopilot has it tucked or standing
  there (task I12). A flight that comes down past 60 m or 10 s is unknown, never good: before I12 it read as
  soft, so off a 2 m kicker at 25° every speed from 19 m/s up went unbraked, and 19 m/s lands at 9.29 m EFH.
  Without drag the flights landed 0.3–0.8 m harder than the rider's (`test_contracts.gd`). Flying them standing,
  with the autopilot standing up in the air to match, was tried: it cost the board 5 falls and most of its skim's
  margin at Colman Pool.
  In the air the autopilot keeps its skis on the way it flies and does no tricks. On the snow it steers by the way
  the plank goes (task I18): where its edges hold, its heading laid in the snow's plane, which on a tilted floor
  points nearer across the slope than the heading. Steered by its heading it held a line up the slope from the one
  it aimed at, 2.5–3 m up Greg's Gulch's wall at 26 m/s on the board, past the 2 m a ski area's line is cleared of
  trees. With I18 the farthest any ski area's runs stray from their lines went from 6.2–10.2 m to 2.2–3.6 m. Where the edges can't hold the pull across (the snowskate past 19.3°) the plank slides where the slope
  takes it, and the autopilot steers by its heading. A sphere cast 0.7 s ahead steers it round a tree trunk, a
  small conifer's boughs or a lift tower: past it on the side the aim lies, the line's side, which the pipeline
  clears (2 m at the ski areas, 0.6 m past a trunk's radius in the city), unless that side lies across the trunk's
  bearing and a full turn can't swing the path past it before the trunk, the ball's width to spare: then on the
  near side. The path follows the plank at the edges' grip, so a full turn at 15 m/s on the board reaches 9° by a
  trunk 4.9 m ahead, where it would reach 17° without the lag. It keeps the side while its cast meets the same trunk.
  Steering away from every trunk, it ran both riders off the Interlaken ravine's edge at 534 m past a trunk 4 m
  outside the line where the line turns onto the boulevard (I18). After a fall it aims at the line ahead where the line runs no higher
  than it is, rather than climbing back to it. It lets its speed run in the last 100 m before water, braking
  there only for lips, and for those only to land short of a crash (3 m EFH), not half a metre short (task T5): there a
  brake can cost the skim, and a rider who sinks fails the ride test and is put back at a checkpoint, where one who lands
  hard rides on. There it brakes from 1 m/s over a lip's speed, not 1.5, since a cap counts the landing 1 m/s over it, and
  it keeps a cap wherever riding through would crash. Reading lips only where the rider leaves the snow under the
  line was tried first (I12, three ways): every one moved two runs to fail and added falls, since the rider ran metres
  beside the line on steep snow, and the lips the snap holds it down on had been keeping its speed down there. Read
  beside the line too, with the rider steering by its track, every run passes and the falls went from 14 to 10 on
  skis and from 14 to 10 on the board (Falls the autopilot still takes, below). High Point's bluff path, whose knee at
  3,237 m, from 9° to 50° in about 3 m under the rider 1.1 m beside the line, throws it at 9 m/s, now caps the speed at
  7–19 m/s over 3,227–3,245 m on skis, where under the line alone it read 7–10 m/s over 3,234–3,237 m. The readings
  beside a line cost time where it runs along steep ground: 184 of its metres capped at 3–25 m/s over 2,400–3,250 m
  on High Point to the Fauntleroy ferry, against 72, and that run takes 653 s on skis, 31 s more, and 680 s on the board, 28 more.
  Reading the snow and flying its lips takes 0.56–0.70 s for High Point's 4,895 m, against 0.08–0.09 s before (at a
  load of about 20), once, when the autopilot takes over, and a rival race reads each of its lines. Its times are not targets: it shows a run can be ridden, not how fast.
- Held on the line, the rider meets lips that land harder than the autopilot reads (task I26). Four runs began to
  fall with I18; since I20, which meets them at other speeds, Queens rides clean on both profiles and Lower Canuck's lands
  0.01 m short of a fall on the board, and Highland Park's fall line falls on both off a lip at 806 m that reads 21 m/s,
  met at 12–13 (4.8 m EFH on skis at 815 m, tilted at 809 m on the board). Kinnear Park on both profiles and Queens on skis fall with its steering alone, on the old lips, the 8°
  rule's 3 m/s lip at 139 m before Kinnear Park's among them; Queens and Lower Canuck's on the board fall only with the
  new lips and the steering together. I18's lips alone ride all four clean (PR #6's second review). Queens' lip at 1,404 m (Crystal) reads 19 m/s, and 21 lands at 5.9 m EFH; the line
  crosses three readings past 55° there, which the old rider passed 0.6–0.8 m beside on 52° snow without leaving it.
  Skis came to it at 18.7 m/s 0.3 m right of the line, flew 0.85 s, 1.5 m further than the line's flight, past where
  the 34° below eases to 20°, and landed at 10.6 m EFH (the board at 5.0 m): its flight is launched at the pitch of the
  2 m before the lip, 33.2°, where the rider's floor was 29°, and 2° flatter the same flight lands at 5.4 m. Kinnear
  Park's lip at 141 m, a face past 50° snow read at 7 m/s, throws both riders on both of its lines (3.3–3.4 m EFH at
  145 m, on a 33° facet 0.1 m off the line, where the old rider, 0.7 m off, landed on 43°); it leaves at 9.0 m/s, where
  the line's flight predicts 1.0 m. Lower Canuck's (Baker) throws the board at 195 m (3.0 m EFH), at 14.0 m/s at 182 m against a cap of 10–11.
  Flying each lip from the reading before it too took Queens' cap to 17 m/s, and covering the brake's slack in a lip's
  speed (2 m/s over it) to 16: the board then rode Queens clean, but skis still fell there at 17.5 m/s (5.1 m) and
  Highland Park's fall line began to fall at 815 m, so neither is in. `test_contracts.gd`'s lips are on a heightmap
  with no Terrain3D, so its claims don't reach the readings beside the line; and a takeoff ridden down, such as the
  Lumen Field big air's knuckle at 72.5–73.5 m (capped at 13–14 m/s before I18), is read as no lip, though the rides
  fly over it.
- The readings 4 m beside the line cap the rider for ground it no longer reaches (task I27): steering by its track it
  strays more than 2 m off the line on 18–19 of the 280 rides (107–109 before I18) and more than 4 m on 1–2 (15), but
  798 of the 1,190 caps have their launch 3–4 m beside the line. On skis Left Angle Trees takes 32.9 s against 20.8
  (4 m/s at 126 m, from 2–4 m left, the rider at most 0.5 m off), Faith's Slide 22.3 s against 13.4, Bobby Chute 26.0
  against 21.7, Elevator Shaft 11.8 against 9.2 and the Interlaken ravine 64.7 against 58.6, none near its time limit.
  The lips do it, not the steering: I18's lips alone ride Left Angle Trees in 33.0 s and Faith's Slide in 22.4 s, and
  the old lips with I18's steering in 23.6 and 13.3 s. The race rivals read the same lips and are slower too, on First
  Hill by 6.2–11.0 s (Races, above).
- Steered by its track, the autopilot follows the normal of the triangle under it, so its steer flips at Terrain3D's
  facet edges: down The Canyon on skis 77 reversals of more than 0.4 in a tick against 8 before I18. Its dodge keeps
  its side only while its cast meets the trunk, and in the city it changed sides on one trunk 14 times within 2–15
  ticks, with no hit; its key, the collider and the shape, could name two trunks in neighbouring 64 m cells alike
  (task I28).

- The autopilot plans with the whole run ahead (task I14). Its 26 m/s cap is a limit at every step, as a turn's or a
  lip's is: down a pitch steeper than its brake holds by the plan's reckoning, atan(`mu_brake` + `mu_glide`) (34.4° on
  skis and the board, 21.1° on the snowskate), it comes on slow enough to be at no more than 26 m/s at the foot, where
  before it came on at 26 m/s and held the cap only where it was. And a limit past its 160 m look-ahead counts as far
  back as braking needs: the look-ahead starts from the plan carried back from the run's end, made once a run, where it
  used to start from the cap. The second moves the rides; the cap alone moves five ski runs by 0.3 s or less (I14's ride
  review). Until task I20 (below) the reckoning left out drag, so down a long pitch near or past atan(μ) the plan found the
  brake taking almost nothing off (0.29 m/s² down 33° on skis), and a limit far below reached the top: on skis Crystal's Breakover, with an 11 m/s lip at 288 m under 150 m of 35–43°, takes 35.7 s rather than
  22.5, at 8–13 m/s where it ran at 26, and the peak face 57.7 s rather than 43.5; at Stevens Double Diamond takes 49.0 s
  rather than 44.8 and Andromeda Face 73.1 rather than 69.4 (38.1, 57.8, 49.2 and 73.2 s until I21). Until task I21 it
  also carried that far a turn it read past the end of 135 of Crystal's 139 lines and 71 of Stevens' 75, where the
  line's direction 10 m on was no direction (`course.gd`'s `direction_at()` returns −Z) and read as a turn of up to 177°:
  before I14 that reached up to 163 m back from the finish, and with I14 all of Breakover, Brand X and Neanderthal.
  Every run still rode, and I14 left the rivals as they were (every race's hash in `test_rivals.gd` unchanged): their
  table had always planned so, end turn and all.
- The autopilot's plan brakes as the rider does, with the air's drag (task I20). Braking upright (`cda_up`, 0.5 m²) the
  air takes 2.6 m/s² off at 26 m/s (½ρ·`cda_up`/m = 0.0039 /m, rider.gd's `_drag()`), so skis and the board settle at
  17.2 m/s down 40° and pass 26 only past about 47°, and the snowskate at 20.4 m/s down 30° and 29.6 down 40°. A step of
  `carry_back()` is now exact for a constant a = g (μ n − sin θ) and a drag k v²: v_near² = (v_far² + a/k)·e^(2kd) − a/k.
  On the run-in to water, which the rider brakes tucked, k is `cda_tuck`'s. The drag it left out had been covering for
  three other errors, each now put right, and `test_contracts.gd` fails without any one of them. The line is measured
  level, so a 5 m step is 5 / cos θ m of slope: over the level 5 m, skis came to an 11 m/s limit down 40° at 11.7. The
  brake holds by the weight the snow carries, n, the up part of the snow's normal, read with the snow and averaged over
  the step (`_load`), and across a slope that is less than the line's own cos θ: on a line pitched 30° across 40°, with
  cos 30° for cos 40°, skis came to a 6 m/s limit at 8.3. And a lip at the end of a step read from between two metres
  counted up to 1 m late: down 30° skis came to 6 m/s at 6.3. The plan leaves out what sliding across the slope costs a
  braking rider at low speed, so across 40° it brakes early: skis set going at its 8.5 m/s are down to the 6 m/s limit in
  half the way. And the brake comes on only `BRAKE_SLACK`, 1.5 m/s, over the
  plan, an excess in v² that a plan as hard as the brake lets the rider carry down to a slower lip, where it is more m/s:
  skis meet Pike Street's 9 m/s lip at 749 m at 11.4 m/s (11.1 before) and Lower Canuck's 10 m/s one (Baker) at 190 m at
  11.8 (11.5), and land there at 2.92 m EFH (2.44). The drag left out had held some of it back (task I30).
- The autopilot reads no turn past a line's end (task I21). Its plan reads the turn over the 10 m ahead (`TURN_M`) as
  the angle between the line's direction there and 10 m on, and within 10 m of the end it now reads it to the end
  (`_turn()`, 0.01 m short of it). Before, it read past the end, where `direction_at()`'s 4 m chord has no length and it
  gives −Z, so over the plan's last steps it took the angle between the line's heading and north for a turn: 127.8° on
  Breakover, 87.7° on Brand X, 100.4° on Neanderthal, where the line runs straight. It read a turn that was there as
  none on a line ending north of its heading: 0.3° where Crystal's Lower Employee Housing turns 89.7° in its last 7.4 m.
  `direction_at()` keeps its −Z: its other callers read it within the line, or 3 m on from a point on it (a start, a
  respawn, a map marker), which reaches past where the chord has length only from the line's last metre. On a straight
  line heading east `allowed()` is now the cap to its end (`test_contracts.gd`).
- The autopilot hops up a step it is stuck at by riding at it (task I15). It looks for one once it has stalled a
  quarter of a second, under 0.6 m/s or held at a face (below), on snow within 10° of level: a face the way it heads, read 0.25 m over its soles
  and within 0.2 m of its body, with a floor on top that the body fits on and nothing over the step in its way, more
  than the 0.5 m it steps up unaided (`STEP_UP`) and at most 2.0 m over its soles; and behind it, out to 6 m from the
  face and 2 m either side, snow to back off over: read every 0.5 m, within 10° of level, and from one point to the next
  rising or falling no more than that (and 5 cm). There it turns round on the spot (180° takes 1.2 s at the planks'
  `turn_slow` of 2.6 rad/s), pushes out at 2 m/s until its middle is 4 m from the face, turns back, still at 2 m/s, and
  rides at the step pushing. It holds the jump just long enough for a flight that tops out 0.5 m over the step,
  √(2g(h + 0.5)) off the snow (`Rider.popped()`, the pop halfway between the snow's normal and straight up), from where
  that charge, pushing on, would bring it to the place that flight tops out over the edge with the body 0.1 m short of
  the face, and lets go there once it has the charge, or nearer, as long as the flight still takes the soles 0.1 m over
  the edge from where it is. The top is the middle of the stretch the flight clears the edge from, so where the snow
  falls or rises to the step, which changes the step's height over the soles on the way in, the stretch's ends move and
  its middle stays. The first rule, letting go at the latest place the flight clears from, let go 0.8 m late on snow
  falling 9° to a 2.0 m step, and the rider caught the edge and fell. It goes on pushing while it holds: up snow rising
  9° to the step, coasting lost 1.9 m/s every second, and with the pop leaning off the face with the snow (0.55 m/s at
  a full charge) it stopped short and never let go. The 2 m/s, pushing up to it and braking from 2.5 m/s back down to
  it: coasting down snow rising to the step the snowskate went on to 4.5 m/s and 12 m back before its edges
  (`edge_hold` 0.35) had turned it round, where at 2 m/s they turn it on a radius of v²/(`edge_hold`·g) = 1.2 m, and on
  level snow it came out of a turn round without the push under 0.6 m/s. The snow behind, from the ride review's
  one-off rides (2026-12-07): with a 15–30° pitch or a short bank behind the step the rider came at the face too fast
  from it, let go too close and fell, 29 times in 216 rides; off a drop within 4.5 m behind it rode off and fell; and
  between two risers 2–4.5 m apart it climbed the first, then backed off the tread at the second and dropped, over and
  over. Ridden again on this code, none of the review's 738 rides falls (41 fell before), and 365 get up the step; the
  277 that got up before and don't now all have a pitch of 12–30° behind the step, rising or falling, where it hops
  where it stands, as before I15. Between the two risers it climbs the first and hops where it stands at the second;
  with a 6 m tread it climbs both. A wall behind costs it a run or two, and no fall. The 2.0 m is the tallest step it
  is for: the full pop (`JUMP_MAX`, 7 m/s) straight up off level snow tops out at 2.50 m, less the 0.5 m, and at 7 m/s drag takes 0.05 m off that. It holds on
  snow falling to the step, measured at the face (`test_contracts.gd`, above, at 9°), as the snow is higher where the
  rider pops; up snow rising to the step it is less, as the step stands taller over the soles there and the pop leans
  away: in one-off rides on the contract test's ground a 1.9 m step at 9° gets the rider up on every plank and a 2.0 m
  step at 5° doesn't, with no fall. Up a taller face, on steeper snow or snow behind it that fails, at a face with no
  such top (a tree, a tower, a building's wall, or a fence with the snow behind it at the rider's height), stalled again
  for a second on the way, after 15 s on the way at it (half again the 9.5 s the snowskate takes up 9°), or after two
  runs at the same step (a face within 2 m of the last one it found) without getting up it, it hops where it stands
  after a second, as before I15. That hop goes straight up from a standstill and comes down where it
  left, the body's 0.3 m radius and the margin short of the edge (`test_contracts.gd`, above). The quarter of a second:
  against a face the rider bounces off at up to 0.8 m/s, which restarted the one-second count on the snowskate for 2
  s (before task I22, below), and with a second's stall and the turn on the spot the contract test counted 2.97 s under 0.6 m/s, against
  `STUCK_S`'s 3. Without the 10°, on the snowskate the Legendary Banked Slalom's berm at Baker read as a step: it backed
  off up the 45° bank, stuck there, and ran out of time at 428 s, where it finishes in 167 s. A rival on its way at a
  step leaves off hunting (`rivals.gd`), so its target doesn't steer it off the run.
- The autopilot is stuck at a face by where it is, not only by its speed (task I22). While it pushes into a face steeper
  than 60° (`Rider.WALL_NORMAL_Y`) and is no more than 0.15 m from where it met it, the count runs at any speed; 0.15 m
  is what 0.6 m/s covers in the quarter of a second above, so a rider that slides along a face faster than that isn't
  stuck. The slide throws a rider pushing into a face a few degrees off square to its way to and fro at up to 1 m/s
  within 4 cm of it, so by speed alone the count kept starting again: pushing into a 1.0 m step for 20 s with its face
  0–60° off square (30 angles, one-off rides on the contract test's ground), 26 of 90 rides on skis, the board and the
  snowskate never got up, all at 1–13°, and which angles did changed from plank to plank. Now all 90 get up, with at
  most 1.5 s under 0.6 m/s and no fall. So do 186 more at 0.6, 1.0 and 1.9 m, with the face turned either way, met at up
  to 6 m/s, and on snow rising or falling to it, where 30 didn't. At 70° the rider slides along the face and gets up in
  13–21 s, as before. The hop where it stands starts the count again as it lets go: the rider lands held at the same
  face, and the count would run on past its hop. At a face too tall to hop (3.0 m) it hops where it stands two or three
  times in 10 s at every angle; before, at 3° and 10° it never hopped. The ride review caught the first version counting a slide
  along a wall at 9 m/s as stuck, which made it jump there: `test_contracts.gd` slides it along one. Of the 560 rides on
  skis and the board one moved: Capitol Hill's fall line on the board, held at a face of the terrain after its fall at
  1,319 m, hops sooner and finishes in 278.88 s (280.55), with its 5 falls. On the snowskate, which the gate doesn't
  ride, 7 of 280 moved: the same 164 pass, with 67 falls (64).
- The planing numbers (6 m/s, 12° of trim, 0.2 m² wetted) are estimates from water-ski practice scaled to
  alpine skis, not measurements. The water is a surface without waves or splash physics; a sunk skier sinks
  to the floor of the pool or the seabed and is put back at the checkpoint.
- Where the export levels the ground across a run (5,893 vertices), the engine terrain departs from the
  lidar by design: up to 4 m either side of the line, it stands at the height of the line's nearest point.
- James Street's grade reaches 4 m either side of the line, and 2 m more to blend. Past that the ground under
  I-5's decks keeps the gap fill's steps, so a rider well off the line can still meet one, and so can a rider on
  any other street under a deck: only this stretch was measured against its returns.
- The Interlaken ravine's last pitch is steeper than the brake holds, 41° at 3× against 34°, so a rider's speed there is
  set above it. The autopilot's skis and board reach it at 10.4–10.6 m/s and ride on to the terrace with no landing from
  every start tried, and at up to 11.8 m/s, the fastest tried (task R8, Vertical exaggeration). A rider who comes much
  faster, or is steered off the graded 4 m either side of the line, can still fly the terrace's edge onto the boulevard,
  as the snowskate does at 15 m/s. The steps' grade stands up to 0.9 m over the returns at their foot, and like James
  Street's it reaches 4 m either side of the line and 2 m more to blend: past that the bank beside the steps is 45–60°
  at 3×.
- A run's margins (task I11) are its worst against each limit, not every near miss: a run with a fall on landing (over
  3.0 m EFH) shows that landing and hides a 2.9 m one elsewhere in it, and a run that stopped early (stuck or off
  course) keeps the time it stopped at. The close list leaves out a margin already past its limit: the run has failed
  or fallen there, and its pass and falls say so. A run starts with 0.05–0.1 s stuck while it settles, and 375 of the
  560 on skis and the board are stuck no longer than that (370 before task I18, 367 before task F3); the longest spell
  is 1.03 s, on Pike Street to the piers on both, 1.97 s short of the 3 s. Before task I22 it was 1.52 s, on the Capitol
  Hill fall line on the board, which is now stuck 0.85 s at most (1.45 s on skis before I18).
- The board's skim of Colman Pool holds with 2.44 m/s to spare since task I20 (2.76 from I18, 2.73 from F3, 3.27 before it,
  3.28 at task T5): it meets the water at 12.23 m/s and skims 28.7 m without a hop, and leaves at 7.74 over its 5.3 m/s
  stall; the skis meet it at 13.36 m/s, hop once at the pool's edge, skim 27.7 m from 13.07 and leave at 8.89 over their
  6 m/s, 2.89 to spare (`test_runs.gd` prints each skim; from I18 to I20 they met it at 12.44 m/s and left at 8.33).
  From F3 to I18 the board met it at 12.68 m/s, hopped once and skimmed 27.6 m from 12.37, leaving at 8.03, and the
  skis met it at 14.23 m/s and left at 10.47, 4.47 to spare: I18 reads the bluff path's knee beside the line (below)
  and caps 184 m of the descent to it, so the skis come down slower. At T5 the
  skis met it at 12.24 m/s and left at 7.71. From T5 to I12 the board met it at 12.46 m/s and left at 8.43, and the skis at 14.01 and 9.96, each the same
  alone and after each of the other 14 city courses. What decides it is the bluff path's knee at 3,237 m (below), which throws the rider
  at 9.3–9.5 m/s: a few centimetres at its edge decide whether it comes down on the 45° snow under the knee and keeps its speed, or flies
  on to the 33° and loses 3–4 m/s there. The variants of I12 ridden on 2026-11-20 left the pool at 5.89–9.14 m/s on the board, and
  the knee was I18's: read beside the line, it caps the speed there at 7–9 m/s. Until T5 it left at 5.91 m/s, 0.61
  to spare: 80 m before the water the autopilot braked from 17.8 to 16.6 m/s for the bluff's foot at 3,266 m, a 2 m step its flights
  land off at 2.84 m EFH from 17 m/s, over its 2.5 m, which capped it at 15 m/s; the rider never left the snow there. At T5, landing
  short of a crash on the run-in capped it at 18 m/s (2.95 m EFH at 19) and braked from 19, faster than either plank came to it (18.3
  m/s on the board, 18.6 on skis). With I12's drag the flight lands 0.1–0.2 m softer, and the cap is 19 m/s (2.93 m at 20).
  The board's margin is over twice the 1 m/s T5 asks for, the most a contact at the pool's rim, at 3,343 m, was
  seen to cost in a tick before T4. That contact isn't gone: this ride misses the rim, and a change to the line could meet it again. On
  the 73 m of flat from the step to the water the board lost 6.4 m/s and the skis 5.4 at F3, the difference being mostly its tucked drag (CdA
  0.35 m² against 0.22), and a trunk 1.07 m beside the line at 3,305 m, its edge 0.70 m off, turns both wide by up to 3.0 m.
- Colman Pool opens only in summer. The map keeps it full, as the lidar found it, with its corkscrew slide
  but no lane ropes or diving board, and the floor is in steps of 5 m from its shallow end to its deep end.
  The pool's OSM outline, which the water follows, lies 1.3 m west of the lidar's water edge; the slide's
  pool-side legs stand on a pad that carries the deck out to the lidar's edge.
- Drumheller Fountain's capstone stands 0.69 m over the water, more than the 0.5 m a skier steps up, so a
  skier who rides into the pond cannot skim out of it; the Red Square run passes beside it. No depth is
  published: the floor is at the mean depth the published million gallons give (1.44 m). The jets are off,
  as they are from the last home football game to April.
- The International Fountain's bowl is the lidar terrain, 2.3–4.3 m deep, so at 3× it is a pit 7–13 m deep
  inside its seat wall. The dome's nozzle rings are an estimate of their layout.
- The Seattle Asian Art Museum stands on a ground plane through its front terrace and back lawn, 7 m
  lower; at 3× its flat roofs tilt about 16° down to the east. Black Sun's granite platform, 1–1.6 m tall
  on its downhill side, shows about 3.5 m tall there.
- The city's tree inventories leave out Pioneer Square's trees, and the classifier made four of its eight
  crowns conifers, one of them through the pergola. OSM maps them as maples, so the pergola names them
  deciduous (`tree_deciduous`); elsewhere the classifier's guess stands.
- A building row's lidar roof takes in the crowns of trees that overhang it: Colman Pool's north building
  read 13.2 m against its 9.6 m ridge. The landmark models fit their own roofs; ordinary buildings keep that
  error.
- The Fauntleroy ferry has one funnel, where the lidar has its exhaust; photographs of the class show two
  casings near midships. The lidar caught the transfer span raised 1.3 m over the car deck; the model has it
  down on the deck. The West Seattle run's last 1.5 km, along the shore path and the beach, is flat, and
  the skier skates most of it.
- The Muckleshoot welcome figures at Lumen Field's north end aren't modelled.
  They stand inside the gates, and no map gives their position. Neither is Dave
  Niehaus, who is inside T-Mobile Park.
- The statues are low-poly figures posed from photographs. Edgar Martínez's
  stance, Ichiro's legs, the Legacy Plaza pose and the plinth footprints are
  estimates; 58 bats stand in for Legacy Plaza's 116.
- The 2021 lidar caught Climate Pledge Arena's West Plaza as a 6 m construction
  pit. The export levels it to the plaza round it (37.0 m), where the Wilkens and
  Sue Bird statues stand (`venues.terrain_fills`).
- The Market's bluff (16–38 m above sea level) lies above the shore band, so it
  stands about 64 m tall in the engine (21.5 m real). The Overlook Walk keeps its
  true clearance over the ground below it and ramps down the bluff. Where it meets
  MarketFront, whose roofs keep their height over Pike Place (the uphill rule),
  its walls are 42 m tall, falling to 12 m at the Ocean Pavilion.
- A footbridge whose two ends sit on hillsides keeps the 3× rule, so a bridge
  over a freeway cut still clears it by three times its real height.
- Window bays on campus follow a regular rhythm per building, not each real bay.
  The downtown towers have no doors.
- The ferries' names are estimates: the lidar can't tell the three Jumbo Mark IIs, or the
  Issaquah-class boats, apart. A cruise ship sails from Pier 66 only April to October; it is moored
  there year-round here.
- The cherry blossom is a step pinker than Yoshino's near-white, so it reads
  against the snow.
- King Street Station's tower passes only on the full-density returns. Its ledges are about 1 m wide, and the
  DSM takes the highest return within 1.4 m of each cell, which widens every stage (24 % of rays within 2 m).
  On the returns it passes for search radii of 0.30–0.40 m (88–89 %) and fails outside them (84.9 % at 0.25 m,
  82.7 % at 0.5 m), so it is a marginal pass. The Aurora Bridge (86.8 % on the DSM) loses rays the same way
  along its fence.
- In the exaggerated Ship Canal valley the Aurora Bridge's main piers stand 93–123 m tall (10.5–18.3 m real); the
  trusses keep their true depth. Which anchor arm is the 350 ft one is a photo fit; HistoryLink says the other.
- The tower rule stretches the Pacific Science Center arches 1.36× (42 m in the engine) and the Spheres 1.26×; the
  Spheres also lean about 7° on their tilted ground plane.
- Both lock chambers hold water at the lake's level; the drop to the Sound shows at the lower gates and the dam.
- Gas Works' thin piping and fence, the Spheres' steep glass sides, the arches, the troll, Little Liberty,
  Black Sun, Changing Form and the Pioneer Square pergola aren't checkable against the 1 m lidar;
  `verify_models.json` gives each one's reason. The pergola stands under its trees' crowns; against the
  675 full-density returns off its roof its median error is 0.04 m.

### What rode before a ride

`rider.gd`'s `place()` starts every run, restart and put-back on one rider, which lives as long as the map. Until T4 a run could end
differently by what rode before it, and in the game that was a player's second run. Traced tick by tick (`tools/ride_trace.sh`,
`tools/ride_compare.py --trace`), the rides parted at the first tick. `is_on_floor()` and `get_floor_normal()` keep the last
`move_and_slide()`'s answer, so a rider placed in the air read the floor where it last stopped and took that tick on that snow, and
Godot's snap, which goes with having been on a floor, pulled it down. After Red Square the rider was 0.67 m from its lone ride
within a second. On `main` at `9b5cddc`:

| Run and rider | Alone | After Lumen Field's big air | After Red Square |
|---|---|---|---|
| High Point on skis | 619.18 s | 619.78 s | 619.53 s |
| High Point on the board | 648.70 s | 648.67 s | sank at 3,367 m |
| Interlaken ravine on skis | 67.97 s, 2 falls | 68.83 s, 2 falls | 70.47 s, 2 falls |
| Interlaken ravine on the board | 70.70 s, 2 falls | 73.15 s, 3 falls | 71.25 s, 2 falls |
| Kinnear Park on skis | 158.07 s | 164.00 s, 1 fall | 159.32 s |
| Kinnear Park on the board | 163.88 s | 163.53 s | 169.42 s, 1 fall |

`place()` now makes one slide with a collision mask of 0, since only a slide clears what the engine keeps, and it resets the 21
variables it left. The engine's floor is what moved the rides. With only that slide added, the board's six orders here already matched
on position, velocity and every other field that steers, with the same times and falls; `ground_normal`, `_touch_v` and `_touch_vn` still
differed, and the variables' reset settled those. Every order in the table now reads as its Alone column, the same on every tick. A first
ride rides as it did: the first run of each map on each profile keeps its tick hash, and so do Interlaken and Kinnear Park alone. High
Point alone keeps its time and falls and parts at the very end (Known limits, below). So a change to one run no longer moves the runs
after it, and a trace diff points at the run that changed.

- **Every run, in reverse.** Each of the four maps ridden in the reverse of its order: at T4, 819 of 822 rides on all three profiles kept
  their tick hash, and every ride on skis and on the board did. The three that didn't are T6's, below, with today's count.
- **High Point after every other course.** Alone and after each of the other 14 city courses, on skis and on the board: 28 rides, each the
  same as alone on every tick. The board left Colman Pool at 5.94 m/s over its 5.3 m/s stall in all 15, and from T5 to I12 at 8.43 (Known limits, above).
- **The rivals.** At T4 each of the ten races read the same alone and in `test_rivals.gd`'s sequence, every rider's time and falls (not raced alone again since I12 moved them). Kai on
  Kinnear Park is 142.0 s with no fall both ways, where before T4 it read 142.0 s alone and 151.4 s with 2 falls in sequence. The rivals
  come from a pool of riders that goes through `place()` too.

A player's second start, played through `ride.gd`'s own paths and compared on every tick with a first ride
(`probe_player_start.gd`; on the board, 360 ticks, or 6 s):

| The start | On `main` at `9b5cddc` | Now |
|---|---|---|
| Restart, under the pause | parts at the first tick, 0.94 m apart at most | the same on all 360 |
| R, back to a checkpoint | parts at the first tick, 0.94 m apart at most | the same on all 360 |
| A free-ride put-back | parts at the first tick, 1.20 m apart at most | the same on all 360 |
| A bus trip, after a ride | the same on all 360: a new scene and a new rider | the same on all 360 |

The gate keeps it so in two steps. `tools/ride_order.sh` rides the table's orders and fails on any tick hash that parts. It loads three
scenes a rider: each run rides first in one, which is the run alone, and after the big air and Red Square in the other two (five scenes before G20, for the same 12 comparisons). Those three runs are the ones that showed it, and the two before them leave different floors and speeds behind:
the big air's level run-out and a 10° slope. On `main` 0 of its 12 orders match. `test_rider_physics.gd` rides a landing, a grind and,
on the snowskate, a manual and a flick, leaves the rider on a slope, sets every other variable to something else, and calls `place()`
beside a new rider. All must match but `driver`, `profile`, `figure` and `_figure_pose`, the engine must hold no contact, and the two
must then ride alike. A variable added later fails it until `place()` clears it or the test names it.

**A trunk and the ground in one tick** (task T6). T4 left three rides parting by what rode before them, all on the snowskate at
Stevens, and each parts on a tick its capsule touches a trunk and Terrain3D's collision in one slide: Orion at tick 131, Parachute 2 at
676, Winnie Chute 1 at 330. The reason is in Godot's Jolt module, read at 4.7.2 for this (`_body_motion_recover` in
`modules/jolt_physics/spaces/jolt_physics_direct_space_state_3d.cpp`). Before a motion, `move_and_slide()`, `apply_floor_snap()` and
every `test_move()` push the body out of what it overlaps, 0.4 of each contact's depth in each of four passes (the project settings
`physics/jolt_physics_3d/motion_queries/recovery_amount` and `recovery_iterations`, at their defaults), and within a pass each contact's
depth is read after the pushes from the ones before it. On a slope the ground's push isn't square to a trunk's, so the order a query
meets the two in moves where the rider ends up. Jolt meets bodies one broadphase layer at a time, static before kinematic
(`BroadPhaseQuadTree::CollideAABox`), and within a layer in the order of a tree that follows each body's history: when it was added,
and each time its bounds changed. The trees' cells were static, in the ground's layer, and both halves of their history came from the
ride before: which cells `fill_now()` had left standing, and where Terrain3D had moved its shapes round the camera. Freeing every cell
before each ride (`trees.clear()`, about 1 ms at a start) matched Orion and Parachute 2 but not Winnie Chute 1 after Wild Katz, which
still parts on its trunk-and-ground tick: the ground's place in the tree has a history of its own.

`tree_collision.gd` now builds each cell as a kinematic body that nothing moves, in a layer Jolt reads after the static one, so on
every tick the ground comes first and the trunk second. A cell is added asleep, or Jolt steps it for half a second after it's built:
in an A/B in one process at Stevens, with cells streaming in at 25 m/s, the median frame went from 0.018 ms to 0.155 ms with them
awake and stayed at 0.018 ms with them asleep. `fill_now()` costs the same either way, 0.85–1.42 ms at the 25th percentile on the four
maps over 40 rounds each with the tiles already read, and so does the node's `update` (p99 0.33–0.41 ms kinematic and 0.32–0.62 ms
static, at a load of 25–35). `test_tree_collision.gd` presses the rider's capsule 1 cm into the probe's trunk and into a 25° slope
through its foot, on 8 sides, and needs the same travel to the bit whether the slope or the cells were built first. Static cells fail
it, by history: at Stevens on 6 of the 8 sides by up to 3.78 mm, and at Crystal, in the ride review's run, on all 8 by up to 5.46 mm.

| Snowskate at Stevens | Before T6, in the three orders | Now, alone, in the map's order and in its reverse |
|---|---|---|
| Orion | 47.95 s alone and after Nancy's Backside; 48.02 s after Orion Chules, parting at tick 131 | 47.95 s, the same on every tick |
| Parachute 2 | off course at 87 m in 12.50 s each way; after Parachute 1 it parts at tick 676 | off course at 87 m in 12.50 s, the same on every tick |
| Winnie Chute 1 | 18.27 s alone and after Winnie Chute 3, 18.25 s after Wild Katz, parting after both | 18.27 s, the same on every tick |

The ground now always comes first, which some rides had and some hadn't, so rides that met a trunk and the ground together moved. Every
run in its map's order, traced before and after (`tools/ride_trace.sh diff`, 822 rides), moved 29: 3 on skis, 2 on the board and 24 on
the snowskate, none in the city, and no pass or fail changed. 27 part within the second that holds a tick where the rider met a trunk and
Terrain3D together. A probe beside the trace prints each tick whose slide met two bodies, which found 24 of them, and the other 3 show
when the probe also lists every body within the safe margin of where the next tick's `test_move()`s and floor snap start (1–3 such
ticks in each of those whole rides, and none with any other pair). The other two moved rides are Baker's banked slalom on skis and on the snowskate, which part on the ground and
a built feature (task T8, below).

| Ride | Before | Now |
|---|---|---|
| Silver Basin (Crystal), skis | 85.73 s, no fall | 90.28 s, 1 fall: a trunk at 83.5 s, then 8.4 m/s into the ground at 832 m (Falls the autopilot still takes) |
| pickhandle ridge (Crystal), skis and board; Rabbit Ears (Crystal), board | | the same time and falls |
| The Legendary Banked Slalom (Baker), skis | 64.62 s alone, first in Baker's reverse and last in its order, the same on every tick | 64.62 s alone and first in the reverse, 64.83 s last in Baker's order (until T8, below) |
| 24 rides on the snowskate | 51 falls on the four maps | 46: Baker's banked slalom 144.05 s with 8 falls to 184.10 s with 5, Crystal's Exterminator 151.03 s with 3 to 140.97 s with 2, Stevens's Wild Katz 87.48 s with 3 to 79.45 s with 2; the rest within 9.1 s, the same passes |

- **Every map, in reverse.** Each of the four maps ridden in the reverse of its order, on this code: 821 of 822 rides keep their tick
  hash, every one on the board and on the snowskate. The one that parts is the banked slalom on skis, which T6 made part (T8, below).
  On `main`, with the cells static (the same records, `main`'s `tree_collision.gd` swapped in), 819 of 822, as at T4: every ride on skis
  and on the board, and all but Orion, Parachute 2 and Winnie Chute 1 on the snowskate.

**A feature and the ground in one tick** (task T8). T6 left one pair in the ground's layer that a ride showed: Terrain3D and a built feature
(`features.gd`), two static bodies. On `main` at `0620d1f` the Legendary Banked Slalom rides by what rode before it on skis and on the
board, and the other 838 of 840 rides keep their tick hash in reverse. Each feature is now an `AnimatableBody3D` that nothing moves, with
`sync_to_physics` off. It is kinematic, as the trees' cells are, so the ground comes first on every tick, and it is still a `StaticBody3D`
to every check that asks for one. `test_features.gd` presses the rider's capsule 1 cm into the big air's side wall and into a 25° slope
that meets it, at 8 spots down the in-run, and needs the same travel to the bit whether the slope or the features joined the world first.
Static features fail it at all 8, by up to 4.29 mm. The city's 12 features and Baker's banks are all asleep 30 ticks after their map
loads, and the banks 1 tick after they go up or down, as the physics server reads them, so Jolt has no more awake bodies to step in a ride.

| The Legendary Banked Slalom | `main`, alone and in Baker's reverse | `main`, in Baker's order | Now, alone, in Baker's order and in its reverse |
|---|---|---|---|
| Skis | 64.52 s | 64.52 s, parting at tick 3132 | 64.52 s, the same on every tick as `main` in Baker's order |
| Board | 65.40 s | 65.58 s, parting in the second to tick 900 | 65.47 s, the same on every tick |
| Snowskate | 144.35 s, 5 falls | the same on every tick | 138.23 s, 5 falls, the same on every tick |

Every run in its map's order, traced before and after (`test_runs.gd`'s 840 rides), moved 7. No pass or fail changed, and no
ride's count of falls.

| Ride | Parts where | Before | Now |
|---|---|---|---|
| The Legendary Banked Slalom, board and snowskate | Terrain3D and the banks | above | above |
| Lumen Field's big air, all three profiles | Terrain3D and the big air | 9.38, 9.62 and 9.65 s | the same times and landings, at most 0.7 mm apart |
| High Point, skis | tick 38741: the Fauntleroy dock and the ferry in one slide | 653.22 s | 653.22 s, at most 2.5 mm apart |
| High Point, board | tick 25573: Colman Pool's edge and the skimmed water's plane in one slide | 679.62 s | 679.60 s, at most 0.32 m apart |

The big air's tie hung on more than the rides before it: `main`'s city scene built without its street spots, static bodies elsewhere in the
map, rides it on skis and on the board as this branch does, to the bit. High Point touches no feature, and both its pairs are static, so
it moved because the tree they are met in did (inferred). Building `main`'s scene again, spots and all, moves neither ride by a bit.
The pairs come from a probe beside the trace that lists every body within the safe margin of the capsule at each tick's end.
Where the slalom parts on the snowskate, 1133, and on skis, 3132, it shows none: there both bodies are within 2 cm of where the tick's
motion takes the capsule, and not of where it ends.

The ground first in every contact also turned up a fault in the rider, which the ride review found. On the Admiral Way cross rival Kai meets
the third berm's uphill face and the ground together. On `main` that contact read 62° and Kai stepped up it; with the ground first
it reads 59°, and Kai stood there with its speed rising for the event's whole 770 s. The slide takes a face past 55° (`floor_max_angle`) for
a wall and stops the body, and the step-up left every face under 60° to the slide, so between the two neither moved the rider.
On a model or a feature the step-up now starts where the slide's floor ends, 0.01 rad past the 55° (`FLOOR_ANGLE_THRESHOLD` in Godot 4.7.2's
`character_body_3d.cpp`). The terrain's faces under 60° stay the slide's, as before: they are hillsides, and a first try that stepped
up them too lifted the rider 1 m up the hill beside Crystal's I-405, in three steps. `test_rider_physics.gd` rides a 0.45 m ledge with
its face at 57° and at 59°, at 4, 10 and 18 m/s on all three profiles: every one rides up it, where on `main` every one stands at its
foot. It also rides the foot of a rough 6 m hillside at 55–57°, and no step may lift the rider up it. None of the 840 rides moves with
the step-up.

| The Admiral Way cross's qualification, skis | `main` | Now |
|---|---|---|
| The autopilot as the rider | 107.45 s | 107.47 s |
| Kai | 108.0 s | 108.0 s |
| Theo and Otis | 121.2 and 121.6 s, each with a fall on berm 2's end at 638 m | 108.4 and 108.9 s, no fall |
| The other 12 rivals | no wall hit | no wall hit, each within 1.8 s of before |

- **Every map, in reverse.** Each of the four maps ridden in its order and in the reverse: 840 of 840 rides keep their tick hash, on all
  three profiles.

Known limits:

- **The ground and a model in one tick.** Terrain3D and a landmark, a building or a street spot are all static, so they still meet in the
  order of that layer's tree, and the ground's place in it is what rode before. High Point on skis has 28 ticks with the ground and the
  dock or the pool's edge within the safe margin, and Kinnear Park on the snowskate 28,004 with the ground and one block of low
  buildings. None of the 840 rides parts on one in reverse, though High Point moved when the tree changed (above). If a ride does, its
  models' colliders can be made kinematic the way the features were.
- **A face of 56–60° still pins the rider where the step-up leaves it,** as on `main`: a wall to the slide and not to the rider. That is one
  over 0.5 m on a model or a feature, and one of any height on the terrain. At a plain 2 m face of 57–59.9° on a model, and a 0.45 m one of
  57° or 59° on the terrain's shape, the rider stands with its speed kept, at 4, 10 and 18 m/s. The maps' terrain is a 2 m grid, so a
  low face there is only a facet's corner. A taller model face whose facets vary can be stepped up where the one above is 55° or less. Task T9.
- **A feature and a trunk in one tick, or two features.** A feature now shares the kinematic layer with the trees' cells, so either pair
  would come in the order of that layer's tree. Nine of the 13 features have no trunk or bough within 0.7 m in plan, a capsule's width and its margins. Kinnear
  Park's first and third kickers have 3 trunks each, Admiral's first berm 2, and Baker's banks 3 and a small conifer's boughs. No
  tick of the slalom, the big air, the cross, the slopestyle or the two runs those last two are cut from had either pair in reach, on any of
  the three profiles.
- **Two cells in one tick.** A trunk in each of two cells, met in one slide, still come in the order of the kinematic layer's tree,
  which the riders' own bodies move through. No slide in the 822 rides met two.
- **The ferry's deck.** T6 left High Point as it was, on skis and on the board (T8 moved it, above). On the board it had 10 ticks with two bodies within
  the safe margin at T6, all static and none a trunk: Terrain3D with Colman Pool's edge (ticks 23570–23779) and with the Fauntleroy dock
  (36256–36384). On T8's code it has 30: 8 at the pool's edge, 21 at the dock, and 1 with the pool's edge and the skimmed water. The part from its ride before T4 that T4 found at 641 s came on two contacts with one mesh, which Jolt orders by that
  body's own shape, not by a layer's tree, so this doesn't explain it.
- **Twelve orders, not every order.** The gate rides three runs after two others, and the 28 rides and the reversed maps above were
  ridden once. A ride that would part only in an order nobody rode isn't ruled out.
- **Every start has the drop a first start had.** A rider starts 0.15 m over the snow, so a run begins with 0.18 s of air and a landing
  at 0.16 m EFH. Before T4 only a first run did. Trick keys count for nothing in that air (T7; Tricks, landings and crashes), so one held at
  GO no longer crashes the rider at the gate.
- **A wall hands back speed.** Ridden into a plain wall at 4.5 m/s from 200 starts 1 mm apart, the same on `main` and now, 126 come away
  at over 0.5 m/s, up to 1.04 m/s, and every one stops within 2 mm of the wall. 1 m/s is 1.7 cm in a 60 Hz tick, which fits the 2 cm safe
  margin's recovery read back through `get_real_velocity()` (inferred). It was already there, and T4 leaves it. It's why
  `test_secrets.gd` now reads the furthest a rider got at a wall, with its 0.2 m limit as it was, and not where it ended up.
- **The walker isn't covered.** `walker.gd` is its own body, with its own way of meeting what's under it, and this doesn't test it.
- **One machine.** All of this is one Mac. On #72's Windows machine, on `main` at e321134, `tools/ride_order.sh` reads every order
  the same too, and the board sinks on High Point in every one of them, alone included, at 3,368 m in Colman Pool (Windows).

### Falls the autopilot still takes

A run passes with falls, as long as the skier gets up and finishes within the ride test's rules. These
are the 3 falls on skis at the ski areas in the last run of every ride test (25 before the autopilot read the snow, dodged
trunks and rejoined the line after a fall, 17 before F1 moved two starts onto the snow and graded James Street, 13 before T4 kept
what rode before out of a ride, 10 before R5 graded the Interlaken ravine's footway and steps, 8 before T6 put every trunk after the
ground in a contact, 9 before I12 flew the autopilot's lips with the rider's drag, 10 before `test_runs.gd` started its rider where
the game does, 8 before I14 held the autopilot's cap at every step of its plan, 9 before I18 read its lips only where the
rider leaves the snow; 3 before and after I20). A run falls in the same places wherever it comes in the order (What rode before a ride, above). The city's fall lines, ridden since task F2, add 5 more, 4 on the faces Capitol Hill's can't get round and since I20 Highland Park's at 815 m (4.8 m EFH), and are left out of the table (The fall lines, ridden),
and the city's runs 4: since I20 Pike Street's into the Overlook Walk at 2,023 m (8.0 m/s), since task F3 ended `groom`'s shelves, Pike Street's landing at 1,918 m off MarketFront's terrace
(4.3 m EFH; task F4), and since I18 Kinnear Park's lip at 141 m, on its line to Elliott Avenue and its slopestyle (3.6 m
at 145 m; the autopilot's limits, Known limits), where before them Kinnear Park fell at 269 m (3.2 m, and the Kinnear Park slopestyle on the same line) and Volunteer Park at 192 m (tilted, 3.0 m) (Vertical
exaggeration, above). The 3 are on K4's ground and reroute (Rideable),
with Baker on all 44 of its lidar tiles: Baker 2, Pan Face's and Gunners Bowl's; Stevens none; Crystal 1, Neanderthal's at
87 m (4.7 m EFH), since I20; from I18 to I20 it was Queens' at 1,418 m (10.6 m EFH). Before I18 Baker had 4, two on The Canyon, Stevens 1, Tye Cliffs/Chutes', and Crystal 4,
Bear Pits', Northway Bowl's (off a 45–48° band onto a 15° bench, 10.3 m EFH), pickhandle ridge's trunk and Neanderthal's
at 87 m (5.0 m EFH), since I14 (at 94 m, tilted at 4.7 m, until I21).

I14 (2026-12-05) moved 37 of the 560 rides on skis and the board, all at Crystal (15 on skis, 14 on the board) and
Stevens (4 each), and none in the city or at Baker: the autopilot now plans with the whole run ahead (Known limits).
Neanderthal's fall came from the turn the plan read past its line's end until I21, 100° where the line runs straight,
which the plan saw from its top: with the cap at every step alone it rode as on main. Up to its first lip at
9.3 s it rode within 0.3 m/s of before on skis, but the brake let go a frame later, so it left the snow 0.1 s later
at 12.5 m/s and flew 0.9 s rather than 0.25 s, and it landed from the next air, 1.1 s on, tilted. On the board it landed
there at 2.36 m EFH, against 1.81 before, and didn't fall. A run this close to a lip's edge falls or not with a frame's
difference, as I12's did: without the end turn it falls on skis at 87 m (5.0 m EFH) on main and on I14 alike.

I21 (2026-12-14) moved 510 of the 560 rides on skis and the board, and the times of 467: 459 faster, by up to 3.6 s
(Neanderthal on the board, 18.85 to 15.30 s), and 8 slower, by up to 0.3 s. Every run still rides, and the falls are as
many, in the same runs: the plan no longer reads a turn past a line's end (Known limits). Most of it is a run's last stretch,
where the plan slowed for a turn that wasn't there: 343 of the 467 by under 0.5 s (Baker's 7 Hills 49.78 to 49.48 s on
skis). Where the turn reached back further the time falls more, on Crystal 23 runs on skis and 22 on the board by at
least 1 s (Berry Patch Right on skis by 1 s exactly, 60 ticks; the board 3.1–3.6 s on Brand X, Double Ought's Left and
Neanderthal) and at Stevens one, Aquarius Face (14.02 to 12.38 s on skis). The 8 slower are four lines, on both riders,
that do turn in their last 10 m, which the plan read against north as less than it is, about 7 m from the end: 0.3° for
89.7° on Crystal's Lower Employee Housing (7.38 m from it), 5.7° for 46.2° on pickhandle ridge (7.08 m), 46.3° for 57.7°
on Spook Hill (6.53 m) and 39.2° for 138.7° on Baker's The Chute (7.35 m). On skis Neanderthal now falls at 87 m, landing
at 5.0 m EFH 1.15 s after a lip, where it landed tilted at 94 m; on the board it doesn't fall, landing at 1.46 m EFH. The
city's figures here are on a checkout whose city scene predates F3 (15 of its 21 times on skis moved, by up to 1.1 s,
the Admiral Way cross most; on R7's ground the slopestyle, which falls on the older one, 74.20 to 73.93 s), and the six
runs the task named, ridden alone on skis, are as its probe had them without the end turn (the paragraph on I20 follows
the table):

| Run, skis | Before I14 | I14 | I21 |
|---|---|---|---|
| Breakover | 22.53 s | 38.05 s | 35.70 s |
| Brand X | 20.55 s | 23.13 s | 19.98 s |
| Neanderthal | 17.35 s, a fall | 20.83 s, a fall | 18.53 s, a fall |
| The Plunge | 14.93 s | 15.17 s | 12.55 s |
| Faith's Slide | 15.17 s | 16.18 s | 13.35 s |
| Right Angle Trees (Lower RA) | 15.17 s | 16.67 s | 13.98 s |

I20 (2026-12-21) moved 524 of the 560 rides on skis and the board, and the times of 502: 439 faster, by up to 19.4 s, and
63 slower, by up to 5.9 s; every run still rides. The plan now brakes with the air's drag (Known limits), and what it had
carried a long way back up steep ground it no longer does: on skis Crystal's peak face takes 39.10 s (58.43 before),
Queens 111.58 (118.43), Exterminator 92.93 (96.28) and Breakover 17.35 (17.87; I18's lips had taken it from 35.70), and
at Stevens Double Diamond 39.28 (47.78) and Andromeda Face 61.98 (69.53). The ski areas' 259 runs take 125 s less in all
on skis, of 9,897, and 126 s less on the board; the city's 21 take 3 s less on skis and 2 s more on the board. Slower are
runs across steep ground, where the snow carries less of the rider than the plan had counted on: on skis Cowboy Cliffs
(83.90 s, 2.30 more), Niagaras (39.55, 1.93 more), Crystal's I-5 (264.07, 1.92 more), Northway Bowl (27.60, 1.45 more) and Kelley's
Gap Road (195.10, 1.38 more), which with the line's own cos θ for the load ride 0.4–1.1 s faster than before I20; and runs that
now fall more: Capitol Hill's fall line on the board (280.55 s, 5.85 more), Highland Park's on both and Neanderthal on skis.

The falls go from 10 to 12 on skis and from 10 to 11 on the board. Queens no longer falls on either, nor Lower Canuck's on
the board. Neanderthal does on skis, at 87 m, where it has fallen or not by a frame since I12; Highland Park's fall line on
both, off a lip at 806 m that the plan reads as safe to 21 m/s: until the bumps 6 m before it the rider is within
0.2 m/s of its speed before, neither time braking, and comes off them 0.7–1.1 m/s faster (task I26); Pike Street on skis, into the Overlook Walk at 2,023 m at 8.0 m/s, where it ran 6.1 m off the
line before; and Capitol Hill's on the board twice more, below its first three. On the snowskate, which the gate doesn't
ride, 249 of 280 moved: 164 of them pass (162 before), Interlaken ravine and Upper Boondoggle being the two, with 64 falls
(62) and 65 hits of over 2 m/s (316, 272 of them in the city).

Until 2026-11-23 `test_runs.gd` started its rider 1.15 m over the snow, 1 m higher than the game does (`Course.start_at()`,
0.15 m), so every ride began with a drop the game never has, and the first 50 m's figures carried it (1.1 m of landing on
most runs). Starting it where the game does moved every ride and failed none. The first 50 m's hardest landing in the city
fell from 1.25 to 0.44 m, and at the ski areas from about 1.13 to about 0.15 m on most runs. The falls moved as I12's did:
on skis Kinnear Park now falls at 269 m and Pike Street doesn't, at Baker The Canyon and Gunners Bowl fall once less, at
Stevens Tye Cliffs/Chutes falls in Cowboy Cliffs' place and at Crystal pickhandle ridge in Silver Basin's; on the board
Kinnear Park and the Interlaken ravine (R5's terrace, 3.2 m against 1.7 m before; the skis' landing there went the other way, 2.9 to 1.7 m) now fall, Baker's runs once more each
on The Canyon and Gunners Bowl, and Cowboy Cliffs and Snake Pit no longer do. 30 falls in all before, 31 after: where the
rides are close, not a better or worse rider. I12 (2026-11-20) moved 234 of the 560 rides on
skis and the board: on skis pickhandle ridge no longer falls, and The Canyon at 57 m, Cowboy Cliffs at 478 m, Pike Street at
1,912 m and Volunteer Park do; on the board The Canyon falls once less, and Cowboy Cliffs once more. Each variant of I12 ridden
moved a different set of runs to fall, so these say where the rides are close, not which runs it made worse. Crystal's went from 6 to 3 by
changing the course, not by riding better: R4's 12 m clearing deleted the 5.5 m conifer behind Bear Pits' fall at 97 m and
the 4.9 m one behind Northway Bowl's at 214 m, and Snorting Elk Bowl's lip fall at 76 m went with them as a knock-on. With K4's first
reroute, which ignored height, Baker fell 8 times on its 44 tiles and 8 on the first build's 35, and
Crystal 3; with the blend alone Baker fell 6 times on 35 tiles, before that 7, and on the gridded DEM 8,
The Chute among them.

A lip that lands harder than the line's profile predicts: along the line's own profile some speed lands under
2 m, but the rider's flight a metre or two to the side, on a steep face, comes down harder. "Tilted" means
the body was more than 30° off the slope's normal: in the air the body lines up with the snow straight
below it, which over a cliff edge or a cross-slope is not the snow it lands on.

| Run | At | Landing or hit | Cause | Fixed by |
|---|---|---|---|---|
| Pan Face (Baker) | 436 m | 4.2 m EFH (tilted, 4.8 m before I18) | a lip that lands harder than the line's profile predicts | Autopilot |
| Gunners Bowl (Baker) | 56 m | 5.2 m EFH (4.9 m at 59 m before I18) | a lip that lands harder than the line's profile predicts | Autopilot |
| Neanderthal (Crystal) | 87 m | 4.7 m EFH | the 11 m/s lip at 72 m met at 12.5 m/s, within the brake's 1.5 m/s of slack, as before I20; which frame leaves the snow decides it: a frame later, on the steeper facet past the lip, it lands at 1.8 m (I14's and I21's notes, above) | Autopilot |

On the snowboard (`--rider snowboard`) the ski areas' runs take 2 falls in 2 runs since task I20 (4 in 4 from I18, 8 in 5 before it, 8 in 7
before the start moved), and the city's 9 more: Capitol Hill's fall line 5 (3 from I18 to I20, 5 before), Highland Park's 1 (tilted, 6.9 m at 809 m, since I20), Pike Street's at 1,918 m off
MarketFront's terrace (4.2 m; task F4), and Kinnear Park's lip at 141 m on its two lines (3.4 m at 145 m, since I18). Until
task R7 graded 7th Avenue West's sidewalk, Kinnear Park and the Kinnear Park slopestyle fell at 269 m (3.2 m), and until
task R8 ran R5's grade on to its terrace the Interlaken ravine fell there from 2 of R7's 11 start heights (4 of 11 on
skis; Vertical exaggeration). Before task F3 Volunteer Park's tilted landing
fell at 192 m (3.0 m), on a step of 0.49 m that `groom` left under the line, Kinnear Park at 799 m (3.3 m), Pike Street
on the Salish Steps at 2,063 m (tilted, 0.05 m; task I13, below) and the Interlaken ravine on R5's terrace at 516 m
(3.2 m), and the slopestyle didn't. At Baker: Pan Face (4.1 m)
and Gunners Bowl (5.3 m at 55 m). None at Stevens or Crystal. From I18 to I20 Lower Canuck's (3.0 m at 195 m, 0.01 m over the line) and Queens (5.0 m at 1,417 m) fell too. Before I18, at Baker: Pan Face
(4.6 m), The Canyon (tilted, 1.2 m at 59 m and 1.8 m at 272 m, then 8.0 m/s into the ground at 342 m) and Gunners Bowl
(5.0 m at 56 m and 5.2 m at 68 m); at Crystal: Bear Pits (4.3 m) and Northway Bowl (tilted, 10.5 m). It missed
pickhandle ridge's trunk and Tye Cliffs: a different speed at the same places, not a better rider.

The rider's hand-overs (tasks I4 and I5, 2026-11-06) moved these rides. A downed rider's 2 s most down (I4) and 0.5 s on its
clothes before the edges dig in (I5) count only the time on the snow. Northway Bowl's downed rider slides off its band through
the air, so it tumbles where it lands and gets up later: 33.12 s on skis (31.40 s before I4, 31.32 s after it) and 31.82 s on
the board (30.72 s, 31.20 s), each with its one fall. The board no longer falls on The Canyon at 206 m (3.1 m EFH): from the fall
at 57 m, whose first half second was partly in the air, it now tumbles longer, goes on down another way, and rides the run in
76.35 s (79.28 s) with a 5.8 m/s hit, under the 8 m/s the ride test counts as a crash. And the autopilot's stuck timer no longer
counts while the rider is down (I4): on the Interlaken ravine both riders got up slow from the fall at 529–531 m and hopped a
second later, and now ride on, in 67.23 s on skis and 70.72 s on the board (67.97 s and 70.70 s before I4; I5's longer tumble
after the same fall gives back the 0.67 s the board saved). R5 has since graded that fall away, and the others there:
59.02 s and 59.80 s, with none, from the test's old start; from the game's start (2026-11-23) the board fell once on
the terrace at 516 m, until task F3, and from other start heights until task R8.

Letting a built corner go (task I13, 2026-12-04; Tricks, landings and crashes) moved one ride of the city's 21 on each
profile, Pike Street's, and none of the ski areas' 259, whose traces are `main`'s byte for byte on all three profiles. Up
the Overlook Walk the rider now flies off a level deck's edge at 8.9 m/s and off the top of a ramp it rides up at 9.0 m/s,
where the corners' snap had held it, and lands at 2,030 m at 2.80 m EFH on skis and 2.79 m on the board (2.56 and 2.63 m
at 2,031 m before; both within 10 % of a fall now). It comes to the Salish Steps, whose 0.5965 m risers keep the snap's
hold, at the same 5.1 m/s, a few centimetres off in phase. On skis it hops down tread to tread at about 0.65 m EFH a
tread, as before, with no fall. On the board the first nosings' snap now keeps its speed, 5.4 m/s, where before the first
tread took it to 3.4 and then 1.5 m/s, and it bounces down at 4–7 m/s and lands tilted on a nosing at 2,063 m at 0.05 m
EFH, a fall it didn't take before: which frame
meets each nosing decides it, on `main`'s rider as on I13's (task I19). Pike Street takes 229.5 s on skis (228.6 s before),
at most 5.7 m off the line (1.9 m), and 241.8 s on the board (245.0 s), 5.7 m off (2.4 m). On the snowskate, which the gate
doesn't ride, it meets the walk at 8.5 m/s where it met it at 8.4, with the same fall.

Riding a flight of steps as the slope through its nosings (task I19, 2026-12-17; Tricks, landings and crashes) moved one
ride of the city's 21 on each profile, Pike Street's, down the Salish Steps. On `main` at 8fd4b80 the rider bounced down
them: on skis five landings at 2,062–2,075 m, the hardest 2.73 m EFH, on the board 17 at 0.61–0.69 m and on the snowskate
21 at 0.60–0.76 m. Now none lands on the flight at all: each rides down it on the snow at up to 7.5 m/s, with the
autopilot braking to 5.5 m/s (4 m/s across the ground) for the drop at its foot, and lands on the plaza at 2,076 m at
2.62 m EFH on skis, 2.69 m on the board and 2.66 m on the snowskate (1.38, 1.89 and 1.96 m before, off slower bounces):
0.31–0.38 m under a fall, until task F5 (next). Pike Street takes 223.97 s on skis (223.85 s
before), 244.73 s on the board (250.35 s) and 319.28 s on the snowskate (325.22 s), which fails as before, 12.4 m off the
line, each with the falls it had: the one at 1,915–1,918 m off MarketFront's terrace, and the snowskate's into the walk.

Carrying the Salish Steps' lowest treads down to the plaza (task F5, 2026-12-19; Tricks, landings and crashes) moved the same
one ride of the 21 on each profile. A rebuild from `50_export_engine.py` changed one of the city's 341 models, the Overlook
Walk's, left `heights.exr` byte for byte `main`'s, and moved this run's last nine points by 0.5 µm. The rider no longer leaves the snow at the foot, where it flew 0.33 s
and landed at 2,076 m, so the autopilot doesn't brake for it: Pike Street takes 216.38 s on skis (223.97 s before), 237.18 s
on the board (244.73 s) and 310.90 s on the snowskate (319.28 s), each with the falls it had and one landing fewer. The
snowskate, which the gate doesn't ride, still fails, 12.4 m off the line, and now loses 3.7 m/s where it meets the walk at
2,032 m (3.1 m/s before). That is upstream of the steps: each ride parts from `main`'s on the deck by one float step
(1e-6 m/s) once the walk's mesh differs anywhere, and the model alone, with `main`'s scene and manifest, repeats it bit for
bit (the ride review), so any edit to a model can move the rides over it that much.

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

## Sources and licences

Every sound is made in code (`scripts/sound_synth.gd`); no recording or sample is used. USGS 3DEP / King County 2021 lidar (public domain) · USGS 3DEP 1 arc-second DEM
(public domain) · NOAA NCEI CUDEM (public domain) · NOAA CO-OPS datums · NGS
datasheets · USGS NAIP imagery, natural colour and near-infrared (public domain) ·
City of Seattle SDOT Trees and Combined Tree Point inventories (City open data) ·
© OpenStreetMap contributors (ODbL) · Kerry Park photo by Guywelch2000, CC BY 4.0,
via Wikimedia Commons · water tower reference photos by Joe Mabel, CC BY-SA 3.0 and
4.0, via Wikimedia Commons (used for measurements only, not redistributed) ·
venue, statue and landmark reference photos, used for reference only and not
redistributed. Each landmark model's sources, with URLs, are in
`game/manifest.json` under `landmarks`; the statues' are in
[docs/STATUE_SOURCES.md](docs/STATUE_SOURCES.md).

- **Venues and statues**, via Wikimedia Commons: Don James and Jim Owens statues
  by Antrikshy (CC0), Ken Griffey Jr. statue by Daniel from Glasgow (CC BY 2.0),
  the Mitt by Kizamu (CC BY-SA 3.0), Lumen Field by PCN02WPS (CC BY-SA 4.0), the
  parked Safeco Field roof by SounderBruce (CC BY-SA 2.0), KeyArena by
  3bulletproof16 (CC BY-SA 3.0).
  - Sections: Ellerbe Becket via BD+C (Lumen Field's cantilever and board), newballpark.org, the Seattle Times,
    Andrew Clem (T-Mobile Park), UW Magazine (Husky Stadium's board); photos by kallerna (CC BY-SA 3.0),
    Visitor7 (CC BY-SA 3.0), Atomic Taco (CC BY-SA 2.0) and Joe Mabel (CC BY-SA 3.0).
  - Poses only, from publishers' photos: Rotblatt Amrany Studio (Griffey, Sue
    Bird, Wilkens), MyNorthwest / 710 ESPN (Edgar Martínez), AP via KOMO (Ichiro),
    KOMO (Legacy Plaza), UW University Photography (Husky Spirit), Preston
    Singletary (La Diab Pish), FOX 13 (Vital Spirit).
- **Downtown:** Joe Mabel (CC BY-SA 3.0/4.0), Vmenkov (CC BY-SA 3.0), Diego Delso
  (CC BY-SA 4.0), SounderBruce (CC BY-SA 4.0), Ww7021 (public domain), Oikema 0
  (CC BY-SA 4.0), Dietmar Rabich (CC BY-SA 4.0), Guilhem Vellut (CC BY 2.0), DVD R W
  (CC BY-SA 3.0), Ɱ (CC BY-SA 4.0).
  - The pergola: Joe Mabel (CC BY-SA 3.0), Seattle Municipal Archives (CC BY 2.0). Facts: Wikipedia, the
    Seattle Times (15 and 18 Aug 2002), HistoryLink.
- **Pike Place Market:** Kissmykumbaya (CC0), Joe Mabel (CC BY-SA 3.0/4.0),
  Seattle Municipal Archives (CC BY 2.0), Mack Male (CC BY-SA 2.0), James Hertan
  (CC BY 3.0), Chris Light (CC BY-SA 4.0), Iiii I I I (CC BY-SA 4.0), Rootology
  (CC BY-SA 3.0), SounderBruce (CC BY-SA 4.0), Another Believer (CC BY-SA 4.0).
  - Facts: LMN (the Ocean Pavilion's 50 ft), the Office of the Waterfront and
    SDOT (the Overlook Walk).
- **Waterfront:** Joe Mabel (CC BY-SA 3.0/4.0), Ron Clausen (CC BY-SA 4.0), Chris
  Light (CC BY-SA 4.0), Kingofthedead (CC BY-SA 4.0), Cody Logan (CC BY-SA 4.0).
  - Facts: Seattle Landmarks Preservation Board report LPB 532, HistoryLink.
- **Ships:** NTSB (CC0), Ron Clausen (CC BY-SA 4.0), Compdude123 (CC BY-SA 3.0),
  Sea Cow (CC BY-SA 4.0), Dietmar Rabich (CC BY-SA 4.0).
  - Facts: Port of Seattle 2026 preliminary cruise schedule, Wikipedia (Jumbo
    Mark II class, Norwegian Bliss).
- **UW:** Jean-Etienne Minh-Duy Poirrier (CC BY-SA 2.0), Atomic Taco (CC BY-SA
  2.0), Cody Logan (CC BY-SA 2.0/3.0), ericnvntr (CC BY 2.0), Joe Mabel
  (CC BY-SA 3.0/4.0), Guywelch2000 (CC BY 4.0), A.Schneider83 (CC BY-SA 4.0),
  Martin Kraft (CC BY-SA 3.0), Ikiwaner (CC BY-SA 3.0), Ken Lund (CC BY-SA 2.0),
  Chetsford (CC BY-SA 4.0), HMPinnsvinet (CC BY-SA 3.0), Dennis Bratland
  (CC BY-SA 3.0).
  - Facts: MoMA (Broken Obelisk), the UW (29 Yoshino cherries), LMN and AIA
    (Founders Hall), UW Facilities and UW News (Drumheller Fountain's volume, liner and jets).
- **Seattle Center:** USGS 2002 orthophoto (public domain), David Herrera (CC BY 2.0), Zach Chisholm (CC BY 2.0),
  Joe Mabel (CC BY-SA 3.0), Reywas92 (CC BY-SA 3.0), Jet Lowe / HAER (public domain), Dietmar Rabich
  (CC BY-SA 4.0), Ron Clausen (CC BY-SA 4.0), 2005-Fan (public domain), Seattle Municipal Archives (CC BY 2.0).
  - Facts: Wikipedia (MoPOP, Pacific Science Center), PCAD, TCLF, Docomomo WEWA.
  - The International Fountain and Changing Form: Joe Mabel (CC BY-SA 4.0), Atomic Taco (CC BY-SA 2.0), Seattle
    Municipal Archives (CC BY 2.0), Another Believer (CC BY-SA 4.0), SecretName101 (CC BY-SA 4.0), Gayest Frogs
    (CC BY-SA 4.0). Facts: Seattle Center, the Office of Arts & Culture (GCK74.048), SAH Archipedia, Wikipedia.
- **Volunteer Park:** Ɱ (CC BY-SA 4.0), Joe Mabel (CC BY-SA 3.0), Miguel Hermoso Cuesta (CC BY-SA 4.0), Another
  Believer (CC BY-SA 3.0).
  - Facts: the NRHP nomination "Seattle Art Museum" (BOLA, 2016) and its 1932 drawings, PCAD, LMN; the Office of
    Arts & Culture (GCK74.081) and the AIC Objects Specialty Group Postprints 5 (1997) for Black Sun.
- **Stations and Spheres:** Joe Mabel (CC BY-SA 3.0), Loco Steve (CC BY 3.0), Steve Morgan (CC BY-SA 4.0),
  SounderBruce (CC BY-SA 4.0), Sea Cow (CC BY-SA 4.0), Onthewings (CC0), Asahel Curtis (public domain).
  - Facts: HistoryLink, NRHP 74001960, Dezeen, MKA, NGS SY4467.
- **Aurora Bridge and the Troll:** Dllu (CC BY-SA 4.0), HAER WA-107 by Jet Lowe (public domain), Steven Pavlov
  (CC BY-SA 4.0), Runner1928 (CC BY-SA 4.0), Visitor7 (CC BY-SA 3.0), Seattle City Engineering (CC BY 2.0),
  Sambusak74 (CC BY-SA 4.0), Eli Duke (CC BY-SA 2.0), Kingofthedead (CC BY-SA 4.0).
  - Facts: NRHP nomination 82004230, HistoryLink, WSDOT.
- **Colman Pool and Fauntleroy:** Joe Mabel (CC BY-SA 3.0), Gordon Leggett (CC BY-SA 4.0), NTSB (public
  domain), John M Feit (CC BY-SA 4.0), Chas Redmond (CC BY 2.0).
  - Facts: WSDOT and Wikipedia (the Issaquah class), Westside Seattle (Colman Pool's depth), Seattle Parks,
    the West Seattle Blog and the Seattle Times (the slide).
- **West Seattle:** Chris Light (CC BY-SA 4.0), Joe Mabel (CC BY-SA 3.0/4.0), Z. Vanessa Helder (public domain),
  Architectsea (CC BY-SA 3.0), Another Believer (CC BY-SA 4.0).
  - Facts: the 1913 Lighthouse Service inspection report (US Lighthouse Society), HistoryLink, Lighthousefriends,
    the Seattle Times and Westside Seattle (Little Liberty), the Seattle Public Library, the Daily Journal of
    Commerce and the Seattle Design Commission (the High Point library).
- **Gas Works Park and the Locks:** Joe Mabel (CC BY-SA 3.0/4.0), Almdudler26 (CC BY-SA 3.0), Ciar (public
  domain), Burley Packwood (CC BY-SA 4.0), Kingofthedead (CC BY-SA 4.0).
  - Facts: Wikipedia, PCAD, the Seattle Landmarks Preservation Board's Gas Works Park report.

- **Ski areas:** USGS 3DEP WA_CentralWildfire 2022 and WA Western North 2016 QL1 lidar (the latter as COPC from
  Microsoft Planetary Computer's `3dep-lidar-copc` collection), and the USGS 1 m DEMs of Western North 2016,
  King County 2021 and Eastern Cascades 2019, the 1/9″ DEM of Pierce County 2011 and the 1/3″ seamless DEM (public domain) · Pierce County's
  2010–2011 lidar (Watershed Sciences for Pierce County GIS; USGS's legacy point cloud ARRA_WA_PIERCECO_2010, with
  Pierce County's disclaimer) · NRCS SNOTEL daily snow depths, for the check that Crystal's flight was snow-free ·
  USDA NAIP imagery of 2013, 2015 and 2023 via Planetary Computer's `naip` collection, for labelling Baker's
  rock faces (public domain) ·
  Meta and World Resources Institute, High Resolution Canopy Height Maps (Tolan et al. 2024, CC BY 4.0) ·
  © OpenStreetMap contributors (ODbL) · the resorts' own stats pages and trail maps (Mt. Baker Ski Area
  2025-26, Stevens Pass 2024/2025, Crystal Mountain's VistaMap map), used for the figures in
  `resort_spec.json` only and not redistributed · Seattle Ski Shuttle's schedule.
- **Skies, surfaces and needles (V19):** Poly Haven, all CC0. Skies: Kloofendal 48d Partly Cloudy, Syferfontein 0d Clear, Belfast
  Sunset, Table Mountain 1, Overcast Soil and Rustig Koppie, each in its "pure sky" version. Surfaces: Red Brick 03, Brick 4, Concrete Wall 008, Sandstone
  Blocks 08, Painted Plaster Wall, Weathered Plank Siding, Rock Face 03, Pine Bark and Bark Willow. The needle sprigs of Fir Sapling
  Medium. The snow, the sea's waves, the gullies, the bare twigs and the blue noise are made in `pipeline/59_surfaces.py` and `60_sprays.py`.

Terrain3D (MIT) · Godot (MIT).

Skiattle's own work is MIT ([LICENSE](LICENSE)). That licence doesn't cover:

- **OpenStreetMap data.** `game/streets.json`, `game/stairs.json` and the other map data made from it are
  © OpenStreetMap contributors, under the [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
- **Terrain3D,** which keeps its own [MIT licence](game/addons/terrain_3d/LICENSE.txt).
- **The real artworks, names and logos the map depicts,** which belong to their owners.
