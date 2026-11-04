# Q2: Progression: goals that open the next map

State: open
Status: blocked
Lane: Game mode
Needs: S4
Branch: -

## Task

`docs/GAME_LOOP.md` builds the loop on unlocks: "Progression unlocks places, rider profiles and events,
not stats" (section 3), each map is a peak opened SSX 3's way, "any one of its goals opens the next map's
bus" (the "Ten hours" table), and "Medals open venues and profiles: the snowboard (D1), then the
snowskate (D3) and splitboard (D2)" (Rewards). Nothing in the game reads a medal to open anything: the
run picker lists every run, every profile and every bus (`ride.gd` `_fill_runs`, `_build_picker`,
`maps.departures()`), and `_fill_events` greys an event only for being on another map or missing its
course. L1 built the medals and the career file the goals need; no task takes the goals.

Build the career's goals, with the doc's table as data:

- **Seattle's goal**, any one of: a medal in the cross, the slopestyle, the big air and the biathlon;
  half the spot book (Q1) and one secret building (E1) once those exist, counted from the career file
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

`scripts/ride.gd` (the picker's Career/Free switch, the goal lines, the gating of buses and profiles),
`scripts/events.gd` (goals in the career file, from a `goals` block in `events.json`),
`game/events.json`, `scripts/maps.gd` (a route closed by a goal), the README's Events section and
`docs/GAME_LOOP.md`'s table if a figure moves. `ride.gd` means a ride review (`AGENTS.md`).

## Done when

- [ ] A headless test on a scratch career file starts in Career mode with the buses and the board closed; a scripted gold in the cross opens the board; a scripted peak race under the bar opens Stevens' bus; the state reads back after a restart; Free mode opens everything and switching back closes it again.
- [ ] `test_bus.gd` and `test_events.gd` pass as they are, in Free mode or with their career files meeting the goals.
- [ ] `tools/validate.sh` passes with the ride traces unchanged.

## Comments

- 2026-11-03: filed by the backlog audit (branch `backlog-audit-2026-11`). Needs S4 so the judged events can award the medals the first goal asks for; the peak-race goal would work today.

### 2026-11-03

Three seams this task can use, from the integration of today's PRs (`integration-2026-11-03`): `ride.gd`'s `heli_open` starts true and is
this task's to set from the city's goal (R3); a find in `career.found` is keyed by `Spots.key_of` and says how it came, in `how` ("grind",
"wall" or "pass"), and finds under the autopilot count for now (Q1); and a medal is either clean or assisted, with
`Career.best_medal(id)` the better of the two (`scripts/bests.gd`).
