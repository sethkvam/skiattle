# U2: The run picker's rows fit its panel

State: closed
Lane: Game mode
Needs: -
Branch: night/U2-the-run-picker-s-rows-fit

## Task

The first real-display renders (#72, 1920 × 1080, Windows, `main` at e321134) show the picker's rows running past its panel.

1. **Run rows are cut.** The first run's button reads "clean best 1:30.85 as…" at the panel's edge; scrolled sideways it
   reads "assisted best 1:26.77 (boost)", and every run's Trick button is there, off the panel.
2. **Event rows are cut:** "prone and standin", "clean best 3rd Bronz".
3. **A fresh picker's first screen shows events and no run**, under "1-9 or click to ride", though 1–9 start runs.

The cause, from the code on `main`: the panel `_menu` (`ride.gd:1047`, a `PanelContainer`, `PRESET_CENTER_LEFT`, offset_left 40,
±380 tall, no right edge) takes its width from its children, and its `ScrollContainer` (`ride.gd:1069`,
`custom_minimum_size` 760 × 640) keeps Godot's default horizontal scroll. A run row (`_fill_runs`, `ride.gd:682`) is an
`HBoxContainer` of the run's `Button`, whose text is the name, drop, length and `Bests.line()` (`bests.gd:89`, "   clean
best %s" plus "   assisted best %s (%s)"), and `_trick_button()` (`ride.gd:546`). An event row (`_event_buttons`,
`ride.gd:1406`) is one `Button` of the name, `_event_line()` (`ride.gd:1511`, e.g. "biathlon, %d loops of %.2f km, prone and
standing") and `career.medal_line()` (`events.gd:314`). No button wraps or clips, so each is as wide as its text, the row
outgrows 760 px, and the scroll goes sideways. `_event_list` sits above `_menu_list` in one scroll (`ride.gd:1075`), and
`_show_menu` puts focus on run 1 without scrolling to it.

**The renders predate L4** (#85, merged after e321134), which folds the races and other maps' events so that Seattle's first
screen shows its 5 events before the runs. Problem 3 may be gone on `main`; L4's last box, a person looking at the picker, is
still open. Measure it on `main` before changing the order, and say what L4 left.

Choose how: wrap a row's text inside the panel's width (a `Label` in the button with `AUTOWRAP_WORD_SMART`, as `CareerNote`
does), put the bests on a second line, or give the row fixed columns; turn the horizontal scroll off so nothing can sit
past the edge. Say which and why. Keys 1–9 and every `Event_<id>`, `Fold_*`, `Bus_<key>` and `Trick` name stay findable,
as `test_events.gd`, `test_bus.gd`, `test_career.gd`, `test_resort_events.gd` and `test_ride_mode.gd` read them.

Frames, on the Windows desktop (not reachable from the Mac), under `D:\dev\skiattle-tools\captures\merged-15f001e-1080\`:
`race\ride_picker_runs.png`, `race\ride_picker_runs_scrolled_right.png`, `race\ride_picker_events.png`,
`pause\ride_picker_fresh.png`, `pause\ride_picker_fresh_runs.png`; the same names under `merged-15f001e\` at 3024 × 1898.

## Touches

`scripts/ride.gd` (`_menu`'s build, `_fill_runs`, `_trick_button`, `_event_buttons`), `tools/test_ride_mode.gd` or
`tools/test_events.gd` (a layout check). `ride.gd` means a ride review (`AGENTS.md`), though only the picker changes.

## Done when

- [x] A headless layout check sets the root to 1920 × 1080 and 1280 × 720, fills the picker on Seattle and on Crystal with a
      career that holds a clean and an assisted best with every assist on the longest-named run, and a medal on every
      event, opens every fold, and reads `get_global_rect()`: every run button, Trick button and event button lies inside
      the scroll's visible rect horizontally, the scroll's `horizontal_scroll_mode` is off, and each button's whole text
      shows (no clipped glyphs: the text's measured width, or its wrapped lines, fit the button).
- [x] The check fails on `main` as it stands for the run row and the event row above, and the PR shows that output.
- [x] Headless, on a fresh career on Seattle, run 1's row lies inside the scroll's visible rect without scrolling, or the PR
      gives L4's count of what sits above it and the owner's word that it stays.
- [x] `test_events.gd`, `test_bus.gd`, `test_career.gd`, `test_resort_events.gd` and `test_ride_mode.gd` pass with no check
      dropped, and `tools/validate.sh` passes.
- [x] The `ride-reviewer` read it and the PR answers each finding.
- [x] A person looks at `capture_ride.gd`'s picker frames at 1920 × 1080 on a display: no row is cut, every Trick button sits
      on the panel, and the first screen shows runs. This also answers L4's open box.

## Comments

### 2026-11-06

Filed from #72's renders.

### 2026-11-10

Taken on `night/U2-the-run-picker-s-rows-fit`. P3 had moved the picker into `game/scripts/run_picker.gd`, so the work is
there, not in `ride.gd`. The scroll no longer moves sideways, and every row in it wraps at the scroll's width
(`Button.autowrap_mode`). A row's results go on lines under its first line, one line per category, and a Trick keeps its
short lines unwrapped. The README has the measurements, under "The picker's rows". `game/tools/picker_layout.gd` is the
check, run from `test_events.gd` on Seattle and `test_resort_events.gd` on Crystal. On `main` it fails: every row on both
maps runs out to x 1,973–2,023, past the scroll's right edge at 792 (the PR has the output).

What L4 left: on `main`, a fresh career on Seattle shows run 1's row 340 px down the 640 px scroll, unscrolled, under
L4's 5 events, the Races fold and three headings. It now starts at 368 px, 508 px with a clean medal on every event, and
648 px when both categories are held on every event.

The ride review found that `test_spot_book.gd` wanted a run's spots last on its button. The spots stay on the first line,
and Q1's check now reads that line. It also found that the layout check couldn't fail on a row that stopped wrapping;
the check now asserts the scroll stays at its 760 px.

The gate on f23200f, with `main` merged in at e98e788, passed: the 46 steps `tools/gate_steps.py` printed, in 2125 s,
ending `validate: partial`. Merging #114 had removed `Bests.CATEGORIES` as unused; c39cd6a puts it back, since U2's
lines read it.

For a person: run `capture_ride.gd`'s `pause` and `race` views on a display and look at the picker frames
(`ride_picker_fresh.png`, `ride_picker_fresh_runs.png`, `ride_picker_events.png`, `ride_picker_runs.png`, and
`ride_picker_buses.png`, which replaces the scrolled-right frame). Check that no row is cut, every Trick button sits on
the panel, and the first screen shows runs. Also judge whether the four Seattle rows that wrap a word onto a second
line read well at 760 px, or whether the panel should be 805 px.

### 2026-11-23

The display check, rendered on the Windows desktop at 1920 × 1080, fullscreen, the High preset, on `main` at `65b7c32` with its data rebuilt for that commit (`make city-scene resort-scenes`, `suzzallo`, `underground`, `needle`, `library`); `capture_ride.gd` (all views) exit 0, `capture_ride: PASS`, and `capture.gd -- --riders` exit 0, no SCRIPT ERROR in either log. The deciding frames are on the orphan branch `scratch/captures-0df0f55` (`f087764`), named by task; all 231 are in `D:\dev\skiattle\game\captures\` on the desktop. Judged by the desktop's agent and the owner's agent at the owner's
request (`U2_*.png`): no row is cut sideways, every Trick button sits on the panel left of the scrollbar, and the first
screen shows Seattle's 5 events, the closed "Races: 10" fold and runs 1–6. On the 760 or 805 px question: three wraps read
poorly, splitting a count ("spots 0 of / 2" on run 9, "spots / 0 of 5" on run 0) and the biathlon's "prone and /
standing"; that goes to U7. All boxes ticked, so this closes.
