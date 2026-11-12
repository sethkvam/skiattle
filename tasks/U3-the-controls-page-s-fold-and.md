# U3: The controls page's fold and its trick keys

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: night/U3-the-controls-page-s-fold-and

## Task

The first real-display renders (#72, 1920 × 1080, Windows, `main` at 15f001e) show two problems on the pause menu's Controls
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

- [ ] Headless, at 1920 × 1080 and 1280 × 720 (`get_root().size`), with the page open and scrolled to the top, the scroll's
      visible rect ends between two rows, not inside one: every row's `get_global_rect()` is wholly in or wholly out of it.
      Scrolled to the end, the last row and the trick keys are wholly in it.
- [ ] Headless, every line of `_tricks` (or each trick-key row) that holds a key holds that key's action too: for each
      `<key> <action>` pair in `trick_keys_text()` on skis, a snowboard, a splitboard and a snowskate in a free-ride, the
      pair lies on one line.
- [ ] Both checks fail on `main` as it stands, and the PR shows that output.
- [ ] `test_ride_mode.gd`'s existing Controls checks (every `ride_` action named, the page on the screen and centred) pass
      unchanged, and `tools/validate.sh` passes.
- [ ] A person looks at `capture_ride.gd`'s Controls frames at 1920 × 1080 on a display: no row is cut at the fold, it reads
      as a page that scrolls, and no key is parted from its action.

## Comments

### 2026-11-06

Filed from #72's renders.
