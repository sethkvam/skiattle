# U3: The controls page's fold and its trick keys

State: closed
Lane: Game mode
Needs: -
Branch: night/U3-the-controls-page-s-fold-and

## Task

The first real-display renders (#72, 1920 × 1080, Windows, `main` at e321134) show two problems on the pause menu's Controls
page (`scripts/controls_page.gd`, from P1).

1. **The fold cuts a row in half.** The page's `ScrollContainer` `_scroll` (`controls_page.gd:75`) has a fixed
   `custom_minimum_size` of 800 × 800, and the rows (`_grid`, a 3-column `GridContainer`, a font-18 `Label` per cell, from
   `open()`) run past it, so its bottom edge lands mid-row: "Autopilot on or off" (`ride_autopilot`, `NAMES`) is cut in half,
   with the rest under a scroll. Nothing says there is more below.
2. **The trick keys wrap a key from its action.** `_tricks` (`controls_page.gd:86`, `AUTOWRAP_WORD`, font 18, the scroll's
   width) shows `hud.gd`'s `trick_keys_text()`, whose keys are separated by runs of spaces ("E ride a wall   C web"), so
   word wrap breaks between a key and its action: "E ride a wall C" on one line, "web" on the next.

Choose how: size the scroll to a whole number of rows from the visible rect, or let it fill the screen's height and show
that it scrolls; and lay the trick keys out as rows like the grid's (key, action), or bind each key to its action with a
non-breaking space so a line breaks only between pairs. Say which and why.

Frames, on the Windows desktop (not reachable from the Mac), under `D:\dev\skiattle-tools\captures\merged-15f001e-1080\`:
`pause\ride_controls.png`, `pause\ride_controls_end.png`; the same names under `merged-15f001e\` at 3024 × 1898.

## Touches

`scripts/controls_page.gd`, `scripts/hud.gd` only if `trick_keys_text()`'s separators change (U1 reads the same text, so
keep the HUD's output the same or say how it changes), `tools/test_ride_mode.gd` (`_controls_page` and `_on_screen`).

## Done when

- [x] Headless, at 1920 × 1080 and 1280 × 720 (`get_root().size`), with the page open and scrolled to the top, the scroll's
      visible rect ends between two rows, not inside one: every row's `get_global_rect()` is wholly in or wholly out of it.
      Scrolled to the end, the last row and the trick keys are wholly in it.
- [x] Headless, every line of `_tricks` (or each trick-key row) that holds a key holds that key's action too: for each
      `<key> <action>` pair in `trick_keys_text()` on skis, a snowboard, a splitboard and a snowskate in a free-ride, the
      pair lies on one line.
- [x] Both checks fail on `main` as it stands, and the PR shows that output.
- [x] `test_ride_mode.gd`'s existing Controls checks (every `ride_` action named, the page on the screen and centred) pass
      unchanged, and `tools/validate.sh` passes.
- [x] A person looks at `capture_ride.gd`'s Controls frames at 1920 × 1080 on a display: no row is cut at the fold, it reads
      as a page that scrolls, and no key is parted from its action.

## Comments

### 2026-11-06

Filed from #72's renders.

### 2026-11-11

Fixed on `night/U3-the-controls-page-s-fold-and`. The list is as tall as the screen allows to a whole number of rows (every row
the tallest cell's 28 px, 32 px with the gap; 28 of 30 rows at 1920 × 1080 and 1280 × 720, the screen counted as 1,080 px at
most), a line beside Back reads "More below: Down, the D-pad or the wheel" until the end, and Up, Down and the D-pad scroll a
row at a time. The trick keys keep the HUD's lines and don't wrap, so a line breaks only where `trick_keys_text()` breaks one,
between pairs; the page widens to the longest line (836–838 px, 937 px on the snowskate). Not rows, which would repeat most of
the grid and need the HUD's prose parsed into keys and actions; not non-breaking spaces, which would change the text that the
existing check compares with `trick_keys_text()` (on the page) or the skins check's `"T skins"` (in `hud.gd`). `hud.gd` is
unchanged. `test_ride_mode.gd`'s `_controls_fold()` checks both on each rider in a free-ride at both sizes, also after three
Downs; on `main` both failed (output in the PR). `tools/validate.sh quick` and `survival` passed.

For a person: run `capture_ride.gd` on a display at 1920 × 1080 and look at `pause/ride_controls.png` and
`ride_controls_end.png`. At the top, the list's bottom edge should fall between two rows ("Take the bus at a stop" the last
whole one) with the line saying more below beside Back, and read as a page that scrolls; at the end, the last row ("Pause; on
this page, back") and the trick keys whole, the line gone. No key should be parted from its action, and the wider page on the
snowskate (its deck line) should still sit well in the middle.

### 2026-11-23

The display check, rendered on the Windows desktop at 1920 × 1080, fullscreen, the High preset, on `main` at `65b7c32` with its data rebuilt for that commit (`make city-scene resort-scenes`, `suzzallo`, `underground`, `needle`, `library`); `capture_ride.gd` (all views) exit 0, `capture_ride: PASS`, and `capture.gd -- --riders` exit 0, no SCRIPT ERROR in either log. The deciding frames are on the orphan branch `scratch/captures-0df0f55` (`f087764`), named by task; all 231 are in `D:\dev\skiattle\game\captures\` on the desktop. Judged by the desktop's agent and the owner's agent at the owner's
request (`U3_*.png`): at the top the list stops between rows, "Take the bus at a stop" the last whole one, with "More
below: Down, the D-pad or the wheel" beside Back; at the end "Pause; on this page, back" and the trick keys are whole, and
no key is parted from its action. Seen as well, and filed as U7: the ride HUD shows through the translucent page, its
"0.01 / 1.27 km autopilot" across the "Autopilot on or off" row and its legend behind Back. All boxes ticked, so this
closes.
