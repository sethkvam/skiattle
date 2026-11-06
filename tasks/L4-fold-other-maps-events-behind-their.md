# L4: Fold the races, and other maps' events behind their bus entries

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: night/L4-fold-other-maps-events-behind-their

## Task

`_fill_events` (`ride.gd:1324`) lists every event on every map above the runs, so a new player scrolls past greyed buttons before the first run. #63's review asked whether to fold other maps' events behind their bus entries. **The owner approved that, and on 2026-11-03 asked for the races to fold as well, so that Seattle's first screen shows about 5 events before its runs.**

The count has grown since that review's 13. On `main` at `470f743`, by `game/events.json`, Seattle's picker has 22 event buttons before its first run: 15 of its own and 7 by bus (Stevens 2, Crystal 3, Baker 2, as its slalom has a button per rider). Ten of the 15 are X1's races, which leaves 5: the Admiral Way cross, the Kinnear Park slopestyle, the Lumen Field big air, the Hiawatha Playfield biathlon and the West Seattle zombie survival.

- **The races go under one heading or tab, closed at first,** by their `format`, so that a race added later joins them. Closed, it shows the count and any medal held, and it sits above the runs. Open, each race keeps its button and text. The picker is the only way into a race, as they have no gate in a free-ride (#73, decision 3), so the fold has to be easy to see.
- Each other map's events go behind its bus entry, closed at first. `Bus_<key>` (`ride.gd:704`) boards the bus when pressed and `test_bus.gd` relies on that, so the fold needs a control of its own beside it. Closed, it shows the count and any medal held, so a career's results aren't hidden.
- Open, each event keeps its button, its text and its reason: greyed, "by bus", with its length (L2).
- **A ski area has only one bus.** `maps.departures()` gives Seattle every route and a ski area just the one back. So at Stevens, Crystal's and Baker's events have no bus entry of their own. Show them behind Seattle's, each under its venue's name, or in one "other maps" row, and say which.
- A fold stays as the player left it when `_fill_runs` refills the list, as a rider pick does.
- Where `_maps` is null, as in some tests, other maps' events stay listed as now, and the races still fold.

`test_events.gd:127` and `:601` and `test_resort_events.gd:58` read an away event's button from `_event_list`. Keep `Event_<id>` findable, or change the tests to look behind the fold, with no check dropped. No test reads a race's button today: `test_rivals.gd` starts races from the data, so nothing yet checks that a player can reach one, and the new test has to.

## Touches

`scripts/ride.gd` (`_fill_events`, `_fill_runs`), `tools/test_events.gd`, `tools/test_resort_events.gd`, and a line in the README's Playing section. `ride.gd` means a ride review, though it only changes the picker.

## Done when

- [ ] Headless, on Seattle, a closed picker shows Seattle's events that aren't races, counted from `events.json` and five today, plus the one closed races fold, and no other event button above the first run.
- [ ] Headless, opening the races fold shows all ten with the same text as before, and pressing one starts that race.
- [ ] Headless, opening each bus's fold shows that map's events, greyed, with the same text as before.
- [ ] Headless, at a ski area, its own events come first and every other map's events can be reached by the rule the PR states.
- [ ] A medal held in a folded event or race shows while its fold is closed, a fold stays open or closed through a rider pick, and pressing `Bus_<key>` still boards the bus.
- [ ] `test_events.gd`, `test_resort_events.gd`, `test_bus.gd` and `test_banked_slalom.gd` pass with no check dropped, and `tools/validate.sh` passes.
- [ ] The `ride-reviewer` read it and the PR answers each finding.
- [ ] A person looks at the picker on a display: the panel is fixed at 760 × 640 px (#63's review), and whether Seattle's first screen shows its 5 events and the first runs, and whether a fold reads as a fold, can't be seen headless.

## Comments

### 2026-11-03

Filed from #63's review, with the owner's approval.

### 2026-11-03: the races too

The owner decided the races fold as well, under one heading or tab, so that Seattle's first screen shows about 5 events before its runs. By `events.json` that is exactly 5 once the ten races and the 7 by bus have folded.
