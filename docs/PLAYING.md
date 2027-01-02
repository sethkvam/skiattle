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
