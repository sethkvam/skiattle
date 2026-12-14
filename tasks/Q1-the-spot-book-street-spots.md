# Q1: The spot book: street spots as things to find

State: closed
Lane: Game mode
Needs: -
Branch: night/Q1-the-spot-book-street-spots

## Task

`docs/GAME_LOOP.md` makes the city's street spots the game's collectibles, "S1's spot book; SSX 3's
crystals" (section 3, the "Ten hours" table: "find half of the city's street spots" is one of the three
goals that open Stevens), as SSX 3 opens a peak at 30 % of its crystals [MAN-3]. S1 placed the spots as
colliders with their id and line as metadata (`scripts/spots.gd`); S2 and S5 report a grind's and a wall
ride's spot (`rider.gd`'s `grinded` carries `spot_id`, `wall_rode` its collider); and nothing records any
of it. There is no "found" anywhere: `grep -rn 'spot book' tasks docs game` finds only GAME_LOOP.

Build the book:

- A spot is **found** when the rider grinds it, rides its wall, or passes over its line on the snow
  within 3 m (the autopilot keeps within 2.4 m of a line: README, Street spots), on any run, event or
  free ride. The first find shows a line on the HUD with the spot's kind and its OSM name where it has
  one, and the running count.
- The book lives in the career file (`Events.Career`, `user://career.json`): the set of ids found and
  when. The run picker shows "spots found 12 of 1,858" and, on each run's line, how many of the spots
  within 25 m of it are found, so a player knows where to look.
- Only placed, rideable spots count (`rideable` true in the metadata; the README counts 1,193 of
  1,323 within the pitch limits), and a spot cut back from a run's line counts when its remnant is
  ridden.

The find is Q2's goal; this task only records it.

## Touches

`scripts/spot_book.gd` (the book: the find, the HUD line, the picker's counts), `scripts/ride.gd` (starts it,
adds its text to a run's line), `scripts/events.gd` (the career file's `found` set), `tools/test_spot_book.gd`,
`tools/trace_game_mode.gd`, `tools/validate.sh`, the README's new section after Street spots. `scripts/spots.gd`
didn't need the lookup. `ride.gd` means a ride review (`AGENTS.md`).

## Done when

- [x] A headless test grinds a rideable rail (the Blaine Street Stairs' rail is flagged, so it asserts that rail neither locks nor counts: see Comments) and rides the autopilot down the Admiral Way cross, two timed runs, a line over a stair set and lines beside a ledge, a wall and a rail: the rail is found by the grind, every spot within 3 m of each ride is found by passing, the counts match a scan of the ride's trace and a physics cast round it (a cylinder: a ray misses a 5 cm bar), and a spot found twice counts once.
- [x] The found set is in the career file after the run and read back after a restart, and the picker's count shows it.
- [x] `tools/validate.sh` passes with the ride traces unchanged on all three profiles: the book reads the rider and writes nothing to it.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`).
- 2026-11-03: checked the audit's evidence against the built scene before building on it. `grep` is right that nothing recorded a find, and S2's `grinded` does carry `spot_id`. Five things are wrong, and box 1 changed for the first two (it read: "rides the autopilot down the Blaine Street Stairs' rail and the Admiral Way cross: the rail is found by the grind, every spot within 3 m of the cross's line is found by passing, the counts match a ray-cast count of the spots on those lines, and a spot found twice counts once"):
  1. **The Blaine Street Stairs' rail can't be found.** It is `rideable` false, 62.8° on the engine ground (33.4° true; the README's "up to 63°"), and `rider.gd`'s `_grind_spot` refuses a flagged spot. So nothing locks to it, and the task's own rule leaves it out of the book. The test asserts exactly that and grinds the longest rideable rail that locks instead. OSM names this rail "East Blaine Street", so the test finds it as `probe_spots.gd` does, by the pipeline's known-spot check. Stair set 1249, "West Blaine Street", is rideable at 38.4°, and is a different stairway.
  2. **The Admiral Way cross passes no spots.** No spot of any kind is within 7 m of its line and one, flagged, within 25 m, so the cross alone can only check 0 = 0. The test still rides it and adds lines of its own that find something: one over a stair set, and one each beside a ledge, a wall and a rail.
  3. **`wall_rode`'s collider doesn't name the spot.** It is `collider_name()`, which reads `Seattle/Spots` for every spot. The book casts a ray at the wall on the spots' layer instead. `spots.gd` didn't need changing.
  4. **1,193 of 1,323 aren't the rideable spots.** The README's sentence counts the *flagged* spots that would pass at true scale. `rideable` true is 1,279 on the data here, of 2,623 placed. The 1,858 in "12 of 1,858" is the colliders in the old README, of which stair sets are none, and it counts flagged spots the task excludes. The picker shows `rideable` true, read from the map. The README's own spot table is behind `street_spots.json` too (436 ledges and 470 walls against 356 and 487 here).
  5. **The cut-back rule has little to bite on.** The one rideable spot cut back is rail 830, which lost 1 m, so where it was cut is still within 3 m of what's left. The rails that lost more (313, 15.3 m; 513, 4.6 m) are flagged. The book reads `placed` as the task asks, and the test checks that and rides rail 830's remnant.
- 2026-11-03, for Q2: half the book can't be reached yet. Of the 1,279, 31 are within 25 m of any of the 19 courses, 80 within the 60 m that resets a rider, 151 within 150 m, 367 within 500 m; half is 640. S1 clears spots from a hand-picked run's line out to 3 m, the book's own reach, so the autopilot finds none on the cross, Admiral to Alki Beach or Queen Anne to the Needle. Q2's "half the spot book" goal needs R2's free ride, or a lower share. The book counts whatever the rider rides, so R2 needs no change to it.
- 2026-11-03: boxes 1 and 2 ran in `test_spot_book.gd`, the gate's `spot_book` step, on the code at 7f54e77: PASS in 137 s. Box 3 stays open. Its trace half has run: `trace_game_mode.gd` through `ride.gd`, on all three profiles, is 87,119 ticks byte for byte equal to `main` at 3d65d92, with stair set 1279 found and saved on the way. `tools/ride_trace.sh` can't show the book, because `test_runs.gd` frees the Ride node before it sets up, and `rider.gd`, `autopilot.gd` and `test_runs.gd` are unchanged. Its gate half hasn't passed: at load 85, `test_survival.gd` failed its tick budget (6.41 and 5.19 ms at the 99th percentile against 2 ms) and hit its 600 s limit, so the task stays open. Every other step passed, the ones after survival by hand. It closes once a strict `tools/validate.sh` passes on a quiet machine. The ride review ran at 2396d09 and its findings are answered in the PR. Nobody has seen the HUD line or the picker's count on a display.

### 2026-11-03: closed

Closed on `integration-2026-11-03`. `tools/validate.sh` on `integration-2026-11-03` at `475df7a`, merged with `main` at `e538640` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine. The gate box's check ran on this branch: `trace_game_mode.gd` with and without the book, `cmp` the same over 87,119 ticks on all three profiles. `62d5ce4` keys finds by `Spots.key_of` and saves how each came. The book holds 1,319 of 3,317 on the rebuilt spots. The HUD line and the picker's row want a display.
