# Q2: Progression: goals that open the next map

State: open
Status: ready-for-agent
Lane: Game mode
Needs: S4
Branch: night/Q2-progression-goals-that-open

## Task

`docs/GAME_LOOP.md` builds the loop on unlocks: "Progression unlocks places, rider profiles and events,
not stats" (section 3), each map is a peak opened SSX 3's way, "any one of its goals opens the next map's
bus" (the "Ten hours" table), and "Medals open venues and profiles: the snowboard (D1), then the
snowskate (D3) and splitboard (D2)" (Rewards). Nothing in the game reads a medal to open anything: the
run picker lists every run, every profile and every bus (`run_picker.gd` `fill_runs`, `build`,
`maps.departures()`), and `_fill_events` greys an event only for being on another map or missing its
course. L1 built the medals and the career file the goals need; no task takes the goals.

Build the career's goals, with the doc's table as data:

- **Seattle's goal**, any one of: a medal in the cross, the slopestyle, the big air and the biathlon;
  a share of the spot book's reachable spots (Q1; see the comment of 2026-11-03 below, on why not half of them all) and one secret building (E1) once those exist, counted from the career file
  and shown as "not yet in the game" until then; or the peak race, High Point to the Fauntleroy ferry
  under the autopilot's time (612 s in GAME_LOOP; take the time from the current gate's ride and cite
  it).
- **Stevens' and Crystal's goals**: medals in both their events, a freeride score over a threshold, or
  every run's best time; **Baker** is the finale.
- **Profiles**: the snowboard opens with the first medal, the snowskate with the second, as the
  Rewards list orders them; D2's splitboard when it lands.
- **A career switch.** Locking changes the first ten minutes, so the picker's title row has a Career
  mode where the buses and profiles open by goal, and a Free mode where everything is open, as SSX
  Tricky's Single Event stands next to its World Circuit [MAN-T]. The switch is saved with the rider
  pick and starts in Career. In Career the picker shows each closed thing with its goal, and a goal met
  shows on the results line of the run that met it.

## Touches

`scripts/run_picker.gd` and `scripts/ride.gd` (the picker's Career/Free switch, the goal lines, the gating of buses and profiles),
`scripts/events.gd` (goals in the career file, from a `goals` block in `events.json`),
`game/events.json`, `scripts/maps.gd` (a route closed by a goal), the README's Events section and
`docs/GAME_LOOP.md`'s table if a figure moves. `ride.gd` means a ride review (`AGENTS.md`).

## Done when

- [ ] A headless test on a scratch career file starts in Career mode with the buses and the board closed; a scripted gold in the cross opens the board; a scripted peak race under the bar opens Stevens' bus; the state reads back after a restart; Free mode opens everything and switching back closes it again.
- [ ] `test_bus.gd` and `test_events.gd` pass as they are, in Free mode or with their career files meeting the goals.
- [ ] The spot book's goal is a stated share of the spots a stated rule calls reachable. The count comes from the map's data and isn't typed in, the README gives the rule and the numbers, and a headless test fails if the goal asks for more spots than the rule finds.
- [ ] `tools/validate.sh` passes with the ride traces unchanged.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`). Needs S4 so the judged events can award the medals the first goal asks for; the peak-race goal would work today.

### 2026-11-03

Three seams this task can use, from the integration of today's PRs (`integration-2026-11-03`): `ride.gd`'s `heli_open` starts true and is
this task's to set from the city's goal (R3); a find in `career.found` is keyed by `Spots.key_of` and says how it came, in `how` ("grind",
"wall" or "pass"), and finds under the autopilot count for now (Q1); and a medal is either clean or assisted, with
`Career.best_medal(id)` the better of the two (`scripts/bests.gd`).

### 2026-11-03: the spot book's goal

Half the book is out of reach from the courses, so "half the spot book" can't stand. From #62's review and the integration's figures (README, the spot book's known limits): of 1,319 rideable spots, 87 lie within the 60 m that puts a rider back on a line, 165 within 150 m and 397 within 500 m of any of the 21 courses. Half is 660, more than all 397.

R2's free ride has landed, so the rest can be ridden: `test_free_ride.gd`'s sessions go up to 4,465 m from any run's line. **Define the goal after free-ride, as a share of reachable spots.** Defining "reachable" is this task's job: the review offers a distance from the lines or a share per district, and it suggests SSX 3's 30 % in place of half, a figure I haven't checked against a source. `how` lets the goal count ridden spots apart from passed ones, which is the owner's call. Change `docs/GAME_LOOP.md`'s "half" with it, as **Touches** allows.
