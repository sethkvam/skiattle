# L4: Fold other maps' events behind their bus entries

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: -

## Task

`_fill_events` (`ride.gd:1324`) lists every event on every map above the runs, so a new player scrolls past greyed buttons before the first run. #63's review asked whether to fold other maps' events behind their bus entries, and **the owner has approved that as a follow-up**.

The count has grown since that review's 13. On `main` at `470f743`, by `game/events.json`, Seattle's picker has 22 event buttons before its first run: 15 of its own, 10 of them X1's races, and 7 by bus (Stevens 2, Crystal 3, Baker 2, as its slalom has a button per rider). **So folding other maps' events leaves 15 ahead of the first run on Seattle.** The owner approved the fold, not folding the races; the PR gives what's left, so the owner can ask for more.

- Each other map's events go behind its bus entry, closed at first. `Bus_<key>` (`ride.gd:704`) boards the bus when pressed and `test_bus.gd` relies on that, so the fold needs a control of its own beside it. Closed, it shows the count and any medal held, so a career's results aren't hidden.
- Open, each event keeps its button, its text and its reason: greyed, "by bus", with its length (L2).
- **A ski area has only one bus.** `maps.departures()` gives Seattle every route and a ski area just the one back. So at Stevens, Crystal's and Baker's events have no bus entry of their own. Show them behind Seattle's, each under its venue's name, or in one "other maps" row, and say which.
- Where `_maps` is null, as in some tests, all events stay listed as now.

`test_events.gd:127` and `:601` and `test_resort_events.gd:58` read an away event's button from `_event_list`. Keep `Event_<id>` findable, or change the tests to look behind the fold, with no check dropped.

## Touches

`scripts/ride.gd` (`_fill_events`, `_fill_runs`), `tools/test_events.gd`, `tools/test_resort_events.gd`, and a line in the README's Playing section. `ride.gd` means a ride review, though it only changes the picker.

## Done when

- [ ] Headless, on Seattle, a closed picker shows only Seattle's 15 event buttons above the first run, and opening each bus's fold shows that map's events, greyed, with the same text as before.
- [ ] Headless, at a ski area, its own events come first and every other map's events can be reached by the rule the PR states.
- [ ] A medal held in a folded event shows while it's closed, and pressing `Bus_<key>` still boards the bus.
- [ ] `test_events.gd`, `test_resort_events.gd`, `test_bus.gd` and `test_banked_slalom.gd` pass with no check dropped, and `tools/validate.sh` passes.
- [ ] The `ride-reviewer` read it and the PR answers each finding.
- [ ] A person looks at the picker on a display: the panel is fixed at 760 × 640 px (#63's review), and whether the fold reads as a fold can't be seen headless.

## Comments

### 2026-11-03

Filed from #63's review, with the owner's approval.
