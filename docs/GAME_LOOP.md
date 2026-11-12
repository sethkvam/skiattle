# The game loop

*Owner idea: "ideate on game loop - ssx style (races + slopestyle + big air + freeride)".*

The map has ten city runs, 252 ski-area runs, a clock and a bus. This doc ties them into a game. It
covers how the SSX games structure play, and the real formats behind the four event kinds. It puts
one event of each kind on the map and lays out a 20-minute session and ten hours of play. It ends
with the backlog tasks in the order the loop needs them.

Every course figure is measured on the ground the game rides: engine y in the city (3× relief), and
true scale at the ski areas. `pipeline/game_loop_courses.py` (~45 s) writes them to
`data/out/game_loop_courses.json`. Sources are keyed in brackets and listed at the end.

## 1. What the loop borrows

### SSX Tricky (2001)

- **Modes.** World Circuit, Single Event, Practice and Freeride. Only World Circuit unlocks tracks
  [MAN-T, WP-T].
- **Race.** Six riders start a race [WP-T]. Each course is run three times: quarter, semi and final.
  Third or better goes through, and fourth or lower can restart the heat. A top-three finish in the
  final wins a medal and unlocks the next course [MAN-T].
- **Showoff.** You ride alone for trick points against fixed medal thresholds. On the first course,
  Garibaldi, gold is 55,000 points, silver 40,000 and bronze 25,000 [MAN-T].
- **Adrenaline.** Tricks fill the meter and you spend it as a speed boost. It drains while you ride
  without jumping [MAN-T]. A full meter opens the Uber tricks. Each one landed fills a letter of
  TRICKY, and the full word gives infinite boost [MAN-T].
- **Rivals.** Knocking other riders down makes them hostile in later events [WP-T].
- **Unlocks and length.** Gold medals unlock characters [MAN-T]. Medals unlock tracks and boards and
  award attribute points [GS-T]. Completing the Trick Book's chapters unlocks outfits [MAN-T]. The
  main story is 10½ hours [HLTB-T].

### SSX 3 (2003)

- **One open mountain.** It has three progressively steeper peaks [GS-3]. You can ride from the top
  of the mountain to the bottom without stopping or reloading [WP-3]. The peak races take 12 minutes
  to half an hour [MAN-3]: 10 minutes or more on Peak 1, half an hour on Peak 3 [GS-3].
- **Opening a peak.** Any one Peak Goal opens the next peak [MAN-3, WP-3]:
  - medal in every race or freestyle event, then beat your rival in the backcountry;
  - complete more than 30 % of the Big Challenges and collect more than 30 % of the crystals;
  - or earn enough cash.
- **Event rounds.** Races have a qualifying round, a semifinal and a final. Slopestyle, superpipe and
  big air have a qualifying round and a final [MAN-3].
- **Medals.** Gold, silver and bronze go by place; platinum comes from beating a set time or score
  [WP-3].
- **Cash.** You earn it from events, Big Challenges, crystals and tricks while freeriding. It buys
  attributes, gear, Uber tricks and music [MAN-3]. The main story is 16½ hours [HLTB-3].

### The real formats behind the four events

| | Ski and snowboard cross | Slopestyle | Big air | Freeride |
|---|---|---|---|---|
| Who rides | Heats of 4, or 4 or 6 in snowboard cross. Top 2 of 4, or top 3 of 6, go through to a big and a small final (ICR 5102.1.2.1, 5502.1, 5702.1) | Qualification heats of 12–30 riders; finals of 6–12 (ICR 3501.1.1, 3501.2) | As slopestyle (ICR 3501.1.1) | One rider at a time, from a single start gate [FWT-V] |
| Runs | One timed qualification run seeds the knockout (ICR 5501.1.1) | Best of 2 in qualification and semifinal, best of 2 or 3 in the final (WC 2.7.1; ICR 3502.1) | Best 2 of 3 jumps, and the two must be different tricks (WC 2.7.2; ICR 3502.3.1) | One run. Runs take 40 s to 3 min [Frontiers] |
| Scored by | Place | 6+ judges score 0–100. High and low are dropped when there are 6 or more (ICR 3311.7.2, 3403, 3403.2) | As slopestyle | Overall impression, 0–100. Judges start at 50 [FWT-J 1.3, 2.1] |
| Criteria | | Execution, difficulty, amplitude, variety, progression (ICR 3402), all equal; the run's composition matters (HB 8) | As slopestyle. Amplitude means landing in the "sweet spot" (HB 8.3.2) | Line, control, technique, fluidity, air & style. Deductions run from a hand drag (−1 to −3) to a crash (−15 to −20); stops and side-slipping cost 1 point a second [FWT-J 1.3, 4.3] |
| Course | 800–1300 m long, 100–250 m drop, 7–11° average, 20 m track width. Berms, rollers and jumps should be included (ICR 5102.1.1, 5102.1.2.1; Level A, recommended) | At least 150 m drop, 10° or steeper on average, 30 m wide. At least 3 jump sections and 6 judged hits (ICR 3102.3.1, 3102.3.3; Level A) | Drop-in ≥ 30 m at ≥ 20°; 5–10 m flat; kicker ≥ 2 m high at ≥ 25°; landing ≥ 28°, ≥ 20 m long and ≥ 20 m wide; finish ≥ 25 m, > 30 m recommended (ICR 3102.4.1) | Verbier's Bec des Rosses drops about 600 m, typically 43° and over 50° in places [FWT-V] |

Big Air Shougang (Beijing 2022) has an 85 m in-run at 30° and a 38° landing [Olympedia]. It is about
160–164 m long and 60–64 m high [Beijing, VisitBeijing]. The 2016 ramp at Fenway Park stood 139 ft
3 in (42.4 m) and ran 338 ft (103 m) from the outfield to home plate [PLSN].

## 2. The four events on the map

`game_loop_courses.py` searches every city and ski-area run for stretches that fit the formats.
Eight of the ten city runs and 17 of the 252 ski-area runs have a stretch that fits FIS's Level A
cross course. Six city runs have a stretch steep enough for Level A slopestyle. None of those six
passes a rideable street spot within 8 m (a rail or stair set under 40° in the engine, or a ledge up
to 1.5 m). The runs were routed round stairs that the 3× relief made cliffs (README), so a slopestyle
course needs built features.

| Event | Where | Length | Drop | Mean | Steepest 100 m | Fits its format? |
|---|---|---|---|---|---|---|
| Cross | Admiral to Alki Beach, its first 1,296 m: Admiral Way from the Admiral Junction, then Lander Street to the head of Lander Place | 1296 m | 203.9 m | 8.9° | 23.6° | ✅ Level A: 800–1300 m, 100–250 m, 7–11°, no climb. The berms, rollers and jumps are missing (J1) |
| Slopestyle | Kinnear Park to Elliott Avenue, its first 696 m: from West Highland Drive down 7th Avenue West and across Kinnear Park's upper lawn to West Olympic Place | 696 m | 151.3 m | 12.3° | 24.2° | ✅ for drop and pitch: ≥ 150 m and ≥ 10°. Of its features, S1 supplies one rail and one stair set (below); the kickers are missing (J1) |
| Big air | Lumen Field, a built structure on the field | 131 m | start 39 m over the field | in-run 30° | landing 17.5–38° | ✅ against every ICR 3102.4.1 minimum. It is designed below, and building it is J1 |
| Freeride | Stevens Pass, Cowboy Cliffs: the face within 100 m of the run's line | 18.6 ha | 388 m vertical | median 38.3° | 90th percentile 54.2° | ✅ steep enough: 16 % of the face is over 50° and all of it is 1 m lidar ground. It is smaller than Verbier's ~600 m. The rider sliding off traverses (T1) and having no fall (S3) are what's missing |

### Cross: Admiral Way

Of the city's fits, this one sits inside FIS's ranges with no climb at all: Admiral Way and Lander
Street drop 204 m in the engine over 1.3 km. Four riders race wheel to wheel on a city street.

- **Other city fits.** Queen Anne to the Needle also fits (1294 m, 205 m, 9.0°), but it climbs 14 m.
  Kinnear Park fits too (1299 m, 240 m, 10.5°), but it shares its top with the slopestyle course.
- **Ski-area courses.** Stevens' Brennan's Trail (1179 m, 225 m, 10.8°, the whole run) and Crystal's Queens
  (its first 1296 m: 228 m, 10.0°) fit.
- **Ride time.** The autopilot rides the full Admiral run in 216 s at a mean of 9.6 m/s, so a heat on
  the steeper top 1.3 km takes under 2¼ minutes.
- **Still to check.** The street's width against FIS's 20 m track (J1 measures it).

### Slopestyle: Kinnear Park

Five other city stretches fit. First Hill (619 m, 156 m, 14.1°) and Queen Anne (628 m, 151 m,
13.5°) are steeper, but both run down streets between buildings. Kinnear Park's
upper lawn gives open ground for kickers, and its stretch climbs 2.3 m, against Queen Anne's 9.2 m.
The lawn's width against FIS's 30 m is still to measure (J1).

- **Features near it.** Within 25 m, S1 places one rail (spot 28: 155 m long, 23.4° in the engine)
  and one stair set (spot 1324: 40 m, 22.4°). The other two rails nearby are 46–55°, too steep.
- **What J1 adds.** Level A needs three jump sections and six judged hits, so J1 builds three kickers
  and one more jib.
- **Ride time.** At the run's 11.0 m/s autopilot mean, a run takes about a minute.

**The UW street line**, the densest run of spots on any slope, is the SSX Tricky Showoff course
instead.

- **The line.** It runs from the Quad through Red Square and down the campus stairs west of Rainier
  Vista: 1071 m long with a 115.6 m drop.
- **What's on it.** Eight rails, three stair sets and three ledges lie within 8 m of it.
- **Why it isn't the slopestyle course.** Its 6.2° mean misses FIS's 10°, and the route still meets
  7 walls and climbs 21 m. So it is a trick-points course (S4) and not a judged one, once its route is
  cleaned up.

### Big air: Lumen Field

A city big air is a built ramp, as at Fenway Park and Shougang. Lumen Field's open field
(`lumen_field.glb`, measured by ray cast) is 116 m north–south by 67 m at engine y 8.4, and the
stands at its north end rise to y 52. The jump runs north to south on the field's axis.

- **In-run.** It starts over the north stands, 39 m above the field, and drops 22 m vertical at 30°
  (44 m along the slope).
- **Kicker.** An 8 m flat leads to a 3 m kicker at 25°.
- **Deck.** The lip stands 20 m over the field. The knuckle is 20 m out from the lip and 3 m below
  it.
- **Landing.** It is shaped for a constant equivalent fall height (EFH) of 1.5 m. It starts at 17.5°
  at the knuckle, passes 28° 30.5 m from the lip and reaches 38° (Shougang's pitch) 44 m out, after
  27.7 m. From there it runs straight at 38° to the field, 48.7 m from the lip.
- **Finish.** A 30 m flat finish ends at the field's south end.
- **Fit.** The 131 m footprint fits the bowl. The start height is close to Fenway's 42.4 m.

EFH is the speed with which a rider meets the landing, measured normal to its surface, expressed as
the height of an equivalent vertical fall: h = v⊥²/2g. McNeil, Hubbard and Swedberg (2012) take
1.5 m, the US Terrain Park Council's maximum, as the most a young athlete absorbs with control, and
3 m as probably still too large [McNeil]. Fall heights of 3 m activate a trauma team in Germany
[Moore]. A constant-EFH landing gives every takeoff speed the same EFH [McNeil]. Ours holds 1.5 m from
13.9 to 17.7 m/s off the lip, which covers the 35–40 mph (15.6–17.9 m/s) big air in-runs reach
[Ceramics]. A tucked in-run under `rider.gd`'s friction and drag reaches those speeds from
14.5–22 m of vertical.

| Off the lip | Lands from lip | EFH | With air drag | With a 1.2 m/s pop | With the game's 7 m/s jump | Plain 38° tabletop, same knuckle |
|---|---|---|---|---|---|---|
| 13 m/s | 17.9 m (deck) | 4.54 m | 4.36 m | 5.20 m | 5.83 m | 4.54 m |
| 14 m/s | 20.3 m | 1.50 m | 4.58 m (deck) | 1.99 m | 5.75 m | 0.09 m |
| 15 m/s | 24.8 m | 1.50 m | 1.57 m | 1.99 m | 5.60 m | 1.26 m |
| 16 m/s | 30.5 m | 1.50 m | 1.62 m | 1.99 m | 5.41 m | 2.51 m |
| 17 m/s | 37.7 m | 1.50 m | 1.67 m | 1.97 m | 5.91 m | 3.85 m |
| 18 m/s | 46.8 m | 1.91 m | 1.75 m | 2.82 m | 7.62 m | 5.26 m |
| 20 m/s | 65.0 m | 4.99 m | 3.19 m | 5.99 m | 11.27 m | 8.34 m |

The table shows what the design asks of the rest of the game.

- **A plain tabletop is soft only in a narrow band.** With a 38° landing, the EFH climbs past 1.5 m
  within 1 m/s of the sweet spot and reaches 8 m by 20 m/s. That is McNeil's finding, and it is why
  the landing is shaped.
- **Air drag shifts the soft band up about 1 m/s.** At 14 m/s the rider falls short onto the deck. J1
  shapes the landing with the game's drag, and the in-run gates give 15–18 m/s.
- **The game's charged jump is the bigger problem.** It adds up to 7 m/s off the snow (`JUMP_MAX`),
  which puts every landing at 5.4–7.6 m EFH: a two-storey fall. McNeil measured at most 1.2 m/s of
  pop. S3 caps the pop off a lip near that, and judges landings by their EFH.

### Freeride: Cowboy Cliffs, Stevens Pass

Freeride needs a face, not a line, so the candidate faces were measured on the 1 m ground within
100 m of each steep run's line.

| Face | Vertical | Median slope | Over 45° | Over 50° | Ground |
|---|---|---|---|---|---|
| Stevens: Cowboy Cliffs | 388 m | 38.3° | 25 % | 16 % | 1 m lidar |
| Stevens: Double Diamond | 381 m | 33.8° | 13 % | 6 % | 1 m lidar |
| Baker: Gabl's | 353 m | 32.6° | 20 % | 12 % | 1 m lidar |
| Crystal: Crystal peak face | 446 m | 35.8° | 11 % | 6 % | 10 m DEM |
| Crystal: Bear Pits | 361 m | 34.8° | 11 % | 4 % | 3 m lidar DEM |

**Why Cowboy Cliffs.** It is the steepest face and the most broken by cliffs, and its ground is the
best the map has: Stevens' point cloud. It falls short of Verbier's ~600 m, closer to a qualifier
venue.

**Crystal Peak's face.** It is taller, but it lies on the 10 m seamless DEM, which smooths away its
cliffs. It becomes the second freeride venue once Crystal's ground comes from lidar, as K1 does for
Baker.

**What the event needs.**

- **Format.** A start gate on the ridge, a finish arch at the face's foot and no line to follow (L1).
- **The rider.**
  - Today the rider can't hold a traverse: the Cowboy Cliffs run is one of T1's twelve failures, and
    its OSM line climbs 80 m.
  - There is no fall to deduct, so S3 adds one.
- **Scoring.** S4 scores the run the FWT's way.

## 3. The loop

### What makes it SSX here

- **The city is SSX 3's open mountain.** You ride between event gates, bus stops and spots without a
  load. Each ski area is the next peak, reached by bus.
- **Progression unlocks places, rider profiles and events, not stats.** The rider's physics is real
  (friction, drag, carve), so SSX's bought attributes would break it. The skill the player builds is
  the stat.
- **Races keep SSX's boost.** Tricks fill it, and it spends as tuck thrust (S4). The heats follow
  FIS: 4 riders, top 2 through. FIS's 6-rider snowboard-cross heats match SSX Tricky's six riders, so
  six is a second race size.

### A 20-minute session

The session is one event day, with travel at both ends.

1. **Ride to the venue (2–3 min).** Start where you stopped: a bus stop, a venue gate or a heli drop
   (R3). Free-ride (R2) to an event gate; the overlay marks the gates.
2. **Cross on Admiral Way (about 10 min).** One timed qualification run seeds a 16-rider bracket.
   Then the quarterfinal, semifinal and final, each a heat of 4 with the top 2 through. That is four
   runs of 2¼ minutes, plus the time between heats.
3. **Then one judged event (5–7 min).**
   - Big air at Lumen Field: best of 2 in qualification, then best 2 of 3 different tricks in the
     final. About five jumps of 10 s each, plus walking back up.
   - Or slopestyle at Kinnear Park: two qualification runs and two final runs of a minute each.
4. **Results and unlocks (1 min).** Medals go into the career file. A medal can open the next venue
   or rider profile.

A shorter session is a single Showoff run, a time trial on one of the ten runs (as today), or one
freeride run of 40 s to 3 min.

### Ten hours

Ten hours is SSX Tricky's main story (10½ hours) [HLTB-T]. Each map is a peak, opened SSX 3's way:
any one of its goals opens the next map's bus.

| Hours | Map | Events | Goal that opens the next (any one) |
|---|---|---|---|
| 0–4 | Seattle | Cross (Admiral Way), slopestyle (Kinnear Park), big air (Lumen Field), Showoff (UW street line), the ten runs as time trials, biathlon (B1) | A medal in the cross, the slopestyle, the big air and the biathlon. Or find more than 30 % of the street spots the free ride can reach, 394 of 1,310 (S1's spot book; SSX 3's crystals), and one secret building (E1). Or beat the peak race: High Point to the Fauntleroy ferry, 4.9 km, under the autopilot's 616 s. That is about SSX 3's 10-minute Peak 1 race |
| 4–7 | Stevens Pass (bus) | Cross (Brennan's Trail), freeride (Cowboy Cliffs), Showoff variants of its 75 runs | Medals in both, or a freeride score at its gold (80) or more, or every run's best time |
| 7–9 | Crystal Mountain (bus) | Cross (Queens), freeride (Crystal Peak's face once its ground is lidar, Bear Pits until then), the long Exterminator race (1098 m, 553 m drop) | As at Stevens |
| 9–10 | Mt. Baker (the made-up bus) | The Legendary Banked Slalom (K3), on the snowboard (D1) | The finale: the best of your timed runs, as the event scores it |

**Rewards.**

- Medals open venues and profiles: the snowboard (D1) with a medal in a first event, then the snowskate (D3) with a
  second and the splitboard (D2) with a third.
- The city's goal unlocks the heli (R3) for fast travel.
- Rivals (X1) remember who knocked them down, as in SSX Tricky.
- Climbing (C1) and secret buildings (E1) are the exploration goals, as SSX 3's Big Challenges and
  crystals are.
- Multiplayer (M1) races a cross heat with friends.

### Scoring the judged events in code

The FIS and FWT criteria map onto things the game can measure, so judges can be simulated instead of
invented.

**Slopestyle and big air.** Six judges each give an integer 0–100 overall impression with a little
seeded noise. The high and low are dropped and the rest averaged (ICR 3403, 3403.2). Each judge
weighs five criteria equally (HB 8):

- **Difficulty:** rotation about each axis, flips, and grabs held.
- **Execution:** S3's landing alignment, and the landing's EFH (up to 1.5 m clean).
- **Amplitude:** height over the lip, and landing in the sweet spot: past the landing's 28° point and
  before its foot.
- **Variety:** different trick kinds and directions. In big air the two counting tricks must differ.
- **Progression:** tricks new to the player's career.

**Freeride.** Each judge starts at 50 (FWT-J 2.1):

- **Line:** steepness and exposure under the path, read from the 1 m slope grid (`face()` in
  `game_loop_courses.py`).
- **Fluidity:** speed for that steepness.
- **Technique:** the carve's share against the skid. `rider.gd` already tells them apart.
- **Air & style:** airs, their height and their EFH.
- **Deductions:** the FWT's table.

## 4. Tasks, in the loop's order

`tasks/queue.md` follows this order. What changed in each task:

| Order | Task | Lane | Change |
|---|---|---|---|
| 1 | T1 Traverse at low speed | Rider | None: in progress. Freeride on Cowboy Cliffs needs it |
| 2 | S1 Street spots in the game | City map | None: in progress. Slopestyle and Showoff need it |
| 3 | **L1 Events, heats and medals** | Game mode | New, and the loop's core: event formats, the cross bracket, medals, the career file, and the four events placed from this doc. Heats run against the autopilot until X1 |
| 4 | S3 Air tricks, landings and crashes | Rider | Moved before D1, since every judged event needs it. Adds EFH at landing (≤ 1.5 m clean, > 3 m a crash) and caps the pop off a lip |
| 5 | B1 Biathlon | Game mode | Runs as an L1 event |
| 6 | X1 Ghosts and rivals | Game mode | Needs L1 instead of S4. Rivals fill cross heats of 4 |
| 7 | R2 Free-ride and cross-country | Game mode | Becomes the hub between event gates; the overlay marks them |
| 8 | **J1 Built features** | City map | New: the Lumen Field big air, Kinnear Park's kickers and Admiral Way's berms and rollers, sized by EFH |
| 9 | D1 Rider profiles | Rider | After S3. The board gets S3's tricks |
| 10 | S4 Score, combos and boost | Game mode | Adds the simulated FIS and FWT judging above. Big air counts the best 2 of 3 different tricks. Showoff medals use thresholds |
| 11 | S2, D3, S5, D2 | Rider | Order unchanged |
| 12 | M1 Multiplayer | Game mode | Races a cross heat: 2–6 riders (FIS snowboard-cross heats of 4 or 6) |
| 13 | C1, R3 | Game mode | R3's heli is unlocked by the city's goal |
| 14 | K1 → K2 → K3, S6, V1, R4, E1 | own lanes | Unchanged. K3 is Baker's finale |

## Known gaps

- **No run-time targets.** FIS gives none for cross [ICR 5102.1.1]. The session times above come from
  the autopilot's speeds, which hold 6 m/s² in turns and cap at 26 m/s, so they are a ride's length,
  not a race pace.
- **Two numbers from searches.** Crystal Peak's face and the FIS freeride toolkit's venue minimums
  (100–300 m vertical) were seen only in search summaries, so neither is used above. Pro-tier FWT
  venues have no published slope or vertical rule.
- **The big air takeoff speed.** Its source is a trade-magazine summary of a Wired story [Ceramics],
  not a measurement.
- **The EFH landing ignores drag.** It is shaped without air drag; the drag column shows how much
  that moves. Rider rotation and pop are not in the shape either. J1 should shape it with the game's
  drag.
- **The landing's top is gentler than FIS asks.** It starts at 17.5°. The ICR asks 28° of the
  landing, which ours meets from 30.5 m to its foot (22 m of landing). A FIS-strict landing that is
  28° from the knuckle gives knuckle landers more EFH, which is the trade-off McNeil describes.
- **Track width.** The slopestyle and cross widths (30 m, 20 m) aren't measured on the streets yet.
  J1 does that.
- **Conflicting SSX sources.** They disagree on SSX Tricky's field size (six riders in all, or six
  opponents) and on SSX 3's freestyle rounds. This doc follows the manuals.

## Sources

- **[ICR]** FIS International Competition Rules, Book VI: Snowboard, Freestyle, Freeski, Ski Cross,
  edition June 2026. Rule numbers are as cited; the 2025 edition's are the same where checked.
  https://assets.fis-ski.com/f/252177/x/74599b71fa/sbfsfk-new-icr-spring-2026_clean.pdf
- **[WC]** FIS World Cup rules, Snowboard, Freestyle and Freeski, 13 Nov 2025.
  https://assets.fis-ski.com/f/252177/x/2f0581631a/wc-rules-sbfsfk-2026_fall-2025.pdf
- **[HB]** FIS Snowboard & Freeski Park & Pipe Judges Handbook (dated Sep 2024; its cover edition is
  unclear). https://assets.fis-ski.com/f/252177/7c81eac52f/fis_sb_fk-judgeshandbook_update_spring-2022.pdf
- **[FWT-J]** Freeride World Tour, 2027 Judging Rulebook, version I.
  https://www.freerideworldtour.com/wp-content/uploads/2026/07/2027-JUDGING-RULEBOOK.pdf
- **[FWT-V]** Freeride World Tour, 2026 Yeti Xtreme Verbier: "a 600-meter vertical drop", 43° slopes.
  https://www.freerideworldtour.com/events/2026-yeti-xtreme-verbier/
  - "Over 50 degrees in some places" and the single start gate:
    https://www.freerideworldtour.com/news/yeti-xtreme-verbier-competition-confirmed
- **[Frontiers]** Competitive freeriding (Frontiers in Physiology, 2025): one descent, 40 s to 3 min.
  https://www.frontiersin.org/journals/physiology/articles/10.3389/fphys.2025.1627889/full
- **[McNeil]** McNeil, J. A., Hubbard, M. and Swedberg, A. D. (2012). Designing tomorrow's snow park
  jump. *Sports Engineering* 15(1):1–20. https://doi.org/10.1007/s12283-012-0083-x
  - Author manuscript: https://colabbrand.com/wp-content/uploads/2018/10/Designing_tomorrows_snow_park_jump.pdf
- **[Moore]** Moore, J. K. et al. (2021). Ski jump design and EFH limits, engrXiv preprint.
  https://engrxiv.org/preprint/download/1585/version/2410/3268/2398
- **[Olympedia]** Big Air Shougang course data (in-run 85 m at 30°, landing 38°).
  https://www.olympedia.org/results/19020805
- **[Beijing]** Beijing municipal government: "about 160 meters … 60 meters".
  https://english.beijing.gov.cn/foreignersinbeijing/beijingthroughforeignerslens/202101/t20210127_2233869.html
- **[VisitBeijing]** "the 164-meter-long, 64-meter-high ramp". https://english.visitbeijing.com.cn/article/47OObfWR3r3
- **[PLSN]** The Fenway Big Air structure (2016): 139 ft 3 in keel height, 338 ft long.
  https://plsn.com/?p=268261
- **[Ceramics]** The American Ceramic Society, after Wired: big air in-runs give "speeds of 35–40 mph".
  https://ceramics.org/ceramic-tech-today/video-clearly-cool-incredible-engineering-behind-big-air-jumps-and-glass-snowboards
- **[MAN-T]** *SSX Tricky* Xbox manual. https://archive.org/details/xboxmanual_Ssx_Tricky
- **[MAN-3]** *SSX 3* Xbox manual. https://archive.org/details/xboxmanual_Ssx_3
- **[WP-T]** Wikipedia, SSX Tricky. https://en.wikipedia.org/wiki/SSX_Tricky
- **[WP-3]** Wikipedia, SSX 3. https://en.wikipedia.org/wiki/SSX_3
- **[GS-T]** GameSpot, SSX Tricky review (PS2).
  https://web.archive.org/web/2020/https://gamespot.com/reviews/ssx-tricky-review/1900-2823422/
- **[GS-3]** GameSpot, SSX 3 review.
  https://web.archive.org/web/2020/https://www.gamespot.com/gamecube/sports/ssx3/review.html
- **[HLTB-T]** HowLongToBeat, SSX Tricky: main story 10½ h. https://howlongtobeat.com/game/9021
- **[HLTB-3]** HowLongToBeat, SSX 3: main story 16½ h. https://howlongtobeat.com/game/9018
