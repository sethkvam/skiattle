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
