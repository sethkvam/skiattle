# Graphics and sound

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
