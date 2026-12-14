# L4: Fold the races, and other maps' events behind their bus entries

State: closed
Lane: Game mode
Needs: -
Branch: night/L4-fold-other-maps-events-behind-their

## Task

`_fill_events` (`ride.gd:1324`) lists every event on every map above the runs, so a new player scrolls past greyed buttons before the first run. #63's review asked whether to fold other maps' events behind their bus entries. **The owner approved that, and on 2026-11-03 asked for the races to fold as well, so that Seattle's first screen shows about 5 events before its runs.**

The count has grown since that review's 13. On `main` at `83b8a53`, by `game/events.json`, Seattle's picker has 22 event buttons before its first run: 15 of its own and 7 by bus (Stevens 2, Crystal 3, Baker 2, as its slalom has a button per rider). Ten of the 15 are X1's races, which leaves 5: the Admiral Way cross, the Kinnear Park slopestyle, the Lumen Field big air, the Hiawatha Playfield biathlon and the West Seattle zombie survival.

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

- [x] Headless, on Seattle, a closed picker shows Seattle's events that aren't races, counted from `events.json` and five today, plus the one closed races fold, and no other event button above the first run.
- [x] Headless, opening the races fold shows all ten with the same text as before, and pressing one starts that race.
- [x] Headless, opening each bus's fold shows that map's events, greyed, with the same text as before.
- [x] Headless, at a ski area, its own events come first and every other map's events can be reached by the rule the PR states.
- [x] A medal held in a folded event or race shows while its fold is closed, a fold stays open or closed through a rider pick, and pressing `Bus_<key>` still boards the bus.
- [x] `test_events.gd`, `test_resort_events.gd`, `test_bus.gd` and `test_banked_slalom.gd` pass with no check dropped, and `tools/validate.sh` passes.
- [x] The `ride-reviewer` read it and the PR answers each finding.
- [x] A person looks at the picker on a display: the panel is fixed at 760 × 640 px (#63's review), and whether Seattle's first screen shows its 5 events and the first runs, and whether a fold reads as a fold, can't be seen headless.

## Comments

### 2026-11-03

Filed from #63's review, with the owner's approval.

### 2026-11-03: the races too

The owner decided the races fold as well, under one heading or tab, so that Seattle's first screen shows about 5 events before its runs. By `events.json` that is exactly 5 once the ten races and the 7 by bus have folded.

### 2026-11-05: folded, waiting on a display

`823de3c` folds the picker and `427bc8d` answers the ride review. Seattle shows its 5 events that aren't races over the first run, then `▸ Races: 10` (closed), where it showed 22 event buttons. Each other map's events are in `Fold_bus_<key>`, a closed fold right under its `Bus_<key>` button. The rule at a ski area: its one bus goes back to Seattle, so that bus's fold holds every other map's events, each under its venue's name, with Seattle's races in their own `Races` fold. Closed, a fold gives its count and the medals held in it, the better of each button's clean and assisted medals. With no Maps autoload the other maps' events stay over the runs, and the races still fold. The ten races also got `length_m` (their runs on Seattle, within a metre), because from a ski area they read `0.00 km`.

Checks: `test_events.gd`'s `_picker_folds`, `test_resort_events.gd`'s `_other_maps` and `test_bus.gd`'s fold checks. `test_ride_mode.gd` and `test_secrets.gd` now step past the bus folds in `_menu_list`. A before/after dump of all 88 `Event_*` buttons on the four maps matched in text and greying, except the 30 races at the ski areas, whose `0.00 km` became their length. The ride review found nothing that moves a ride and four low findings, all fixed in `427bc8d`. `tools/validate.sh` passed whole on `427bc8d` (`validate: ok (all) in 2192 s`).

For a person, on a display (`/Applications/Godot_mono.app/Contents/MacOS/Godot --path game`), in the picker's 760 × 640 px panel:
- whether Seattle's first screen shows its 5 events, the closed Races fold and the first runs;
- whether ▸ and ▾ render (the default Open Sans lacks them, as it lacks the runs' ● ■ ◆, so both rely on Godot's system-font fallback);
- whether a fold under a bus reads as a fold;
- how the open Seattle fold at Stevens looks with 20 buttons in it.

### 2026-11-23

The display check, rendered on the Windows desktop at 1920 × 1080, fullscreen, the High preset, on `main` at `65b7c32` with its data rebuilt for that commit (`make city-scene resort-scenes`, `suzzallo`, `underground`, `needle`, `library`); `capture_ride.gd` (all views) exit 0, `capture_ride: PASS`, and `capture.gd -- --riders` exit 0, no SCRIPT ERROR in either log. The deciding frames are on the orphan branch `scratch/captures-0df0f55` (`f087764`), named by task; all 231 are in `D:\dev\skiattle\game\captures\` on the desktop, in U2's frames (`U2_ride_picker_fresh.png`): in the 760 × 640 px panel
Seattle's first screen shows its 5 events, the races fold closed as "▸ Races: 10" with its arrow, reading as a fold, and
runs 1–6. All boxes ticked, so this closes.
