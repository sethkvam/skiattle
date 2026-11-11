# U2: The run picker's rows fit its panel

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: night/U2-the-run-picker-s-rows-fit

## Task

The first real-display renders (#72, 1920 × 1080, Windows, `main` at 15f001e) show the picker's rows running past its panel.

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

**The renders predate L4** (#85, merged after 15f001e), which folds the races and other maps' events so that Seattle's first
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

- [ ] A headless layout check sets the root to 1920 × 1080 and 1280 × 720, fills the picker on Seattle and on Crystal with a
      career that holds a clean and an assisted best with every assist on the longest-named run, and a medal on every
      event, opens every fold, and reads `get_global_rect()`: every run button, Trick button and event button lies inside
      the scroll's visible rect horizontally, the scroll's `horizontal_scroll_mode` is off, and each button's whole text
      shows (no clipped glyphs: the text's measured width, or its wrapped lines, fit the button).
- [ ] The check fails on `main` as it stands for the run row and the event row above, and the PR shows that output.
- [ ] Headless, on a fresh career on Seattle, run 1's row lies inside the scroll's visible rect without scrolling, or the PR
      gives L4's count of what sits above it and the owner's word that it stays.
- [ ] `test_events.gd`, `test_bus.gd`, `test_career.gd`, `test_resort_events.gd` and `test_ride_mode.gd` pass with no check
      dropped, and `tools/validate.sh` passes.
- [ ] The `ride-reviewer` read it and the PR answers each finding.
- [ ] A person looks at `capture_ride.gd`'s picker frames at 1920 × 1080 on a display: no row is cut, every Trick button sits
      on the panel, and the first screen shows runs. This also answers L4's open box.

## Comments

### 2026-11-06

Filed from #72's renders.
