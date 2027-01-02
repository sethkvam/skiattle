<img src="assets/icon.svg" width="64" height="64" alt="">

# Skiattle

Seattle built from survey data as the map for an SSX Tricky–style
ski/snowboard/splitboard game, running in Godot 4.7 with the Terrain3D C++
extension. A skier rides twelve hand-picked runs against the clock (see [Playing](#playing)), and a bus
takes it to three ski areas built the same way, each its own map: Mt. Baker, Stevens Pass and Crystal
Mountain (see [Ski areas](#ski-areas-mt-baker-stevens-pass-crystal-mountain)).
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
| Colman Pool, the Fauntleroy ferry terminal and its ferry | Their own lidar returns; OSM; WSDOT and Wikipedia (the Issaquah class), Westside Seattle (the pool's depth); photographs | The 50 m saltwater pool on Point Williams was full when the lidar was flown: its water lies 0.21 m under the deck. It is water a skier can skim (see [Playing](#playing)), over a basin from 3.5 ft to 12.5 ft deep. The terminal's trestle stands at its roadway where the lidar sees it bare, because cars waiting in the holding lanes lift the median by up to 1.4 m. Its transfer span is lowered onto the ferry's car deck between the span's two towers, and the five dolphins stand at their own returns. The boat in the slip is fitted to its returns like the one at Colman Dock: 101 × 23 m, an Issaquah-class ferry (100 × 24 m), lettered *Cathlamet*. The pool's corkscrew slide (one turn round a 1.8 m radius from a platform 3.2 m over the deck), the brick building at its north end and the terminal building on the dock are shaped from their full-density returns (`fauntleroy.py`) |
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

See [docs/MAP.md](docs/MAP.md) for the 3× shore-blended vertical exaggeration curve, facade material rules, fall-line solver, tree species canopy segmentation, street spots, and built course geometry.

## Playing

Open `game/` in Godot 4.7 and press Play, or run `/Applications/Godot_mono.app/Contents/MacOS/Godot --path game`. Choose among twelve hand-picked Seattle runs, three built-feature event courses, six real-terrain fall lines, free-ride/cross-country mode, multiplayer races, and bus connections to the Cascade ski areas across four rider profiles (skis, snowboard, splitboard, and snowskate).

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

See [docs/PLAYING.md](docs/PLAYING.md) for the complete controls, tricks, grinds, wall rides, skins, events, ghosts, rivals, multiplayer protocol, and interior runs.

## Ski areas: Mt. Baker, Stevens Pass, Crystal Mountain

Three Cascade ski areas are built from public QL1/aerial lidar point clouds, USGS DEMs, NAIP imagery, canopy height maps, and OpenStreetMap trails and lifts, each as its own Terrain3D map reachable from Seattle. See [docs/SKI_AREAS.md](docs/SKI_AREAS.md) for point-cloud provenance, rock-face classification, trail/lift reconstruction, events, and `make resorts` pipeline steps.

## Graphics and sound

Rendering combines photographed Poly Haven HDRI skies, scanned PBR surfaces, procedural snow/powder tracks, wet-street and curtain-wall shaders, LOD1.5 building massing, and near-camera street detail kits across configurable presets, paired with synthesized procedural surface, wind, carving, and landing audio. See [docs/GRAPHICS_AND_SOUND.md](docs/GRAPHICS_AND_SOUND.md) for preset details, shader passes, benchmarks, and capture commands.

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

See [docs/RUNNING.md](docs/RUNNING.md) for full macOS and Windows setup, conda-forge geospatial dependencies (PDAL, GDAL, WhiteboxTools), scene stamps, and data rebuild recipes.

## Verification

`tools/validate.sh` and `make check` (`tools/change_gate.py`) gate changes with headless Godot physics, contract, autopilot-run, determinism/order, scene-stamp, and audio checks under per-step timeouts. See [docs/VERIFICATION.md](docs/VERIFICATION.md) for the full verification matrix, trace diffing, and baseline guarantees.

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
