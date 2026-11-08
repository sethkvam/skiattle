# U1: The ride HUD's lines print over each other

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: night/U1-the-ride-hud-s-lines-print

## Task

The first real-display renders (#72, 1920 × 1080, Windows, `main` at 15f001e) show three places where one HUD line prints
over another. They share one cause: every line and bar on the ride HUD is placed at a fixed pixel offset from an anchor
(`_label()` in `ride.gd`, no container), so a label that gains a line, or a bar added by a mode, lands on whatever sits at
that offset, and nothing checks.

1. **Survival: the health bar over the key legend.** `_health_bar` (`ride.gd:2823`, a `ProgressBar` on `_survival_hud`,
   `PRESET_CENTER_BOTTOM`, offsets −400…400 × −36…−16) covers the legend from x 560 on, so it reads "Space jump or leav" and
   Q boost, R checkpoint, P autopilot, Tab and Esc can't be read. The legend is a local `keys` label in `_build_hud()`
   (`ride.gd:1041`, `PRESET_BOTTOM_LEFT`, offset_top −40, offset_left 24, font 16, one line of about 1,100 px).
   `_survival_hud` is added after the legend, so the bar draws on top.
2. **Every ride on skis or a splitboard: the trick keys' second line over the legend.** `_trick_keys` (`ride.gd:1186`,
   `PRESET_BOTTOM_LEFT`, offset_top −62, font 16) grows down, not up: `_trick_keys_text()` (`ride.gd:1200`) appends
   "\nT skins on or off: W walks uphill" when `profile.skins_path != ""`, and the second line starts at about H − 40, the
   legend's row, so it prints over "A/D steer or lean on a rail   W tuck/push". A snowskate's "\nU kickflip …" line and a
   free-ride's "\nFree-ride: G map …" line land in the same rows. The XP bar `_progress` (`ride.gd:1026`, −400…400 ×
   −56…−40, on every ride) sits in the trick keys' first row, so it "runs straight on after C web".
3. **Survival: two lines over the pointer.** `_pointer` (`ride.gd:2835`, `PRESET_CENTER_TOP`, offset_top 104, font 24),
   "Admiral to Alki Beach, 1204 m ahead", shares its rows with `_trick` (`ride.gd:1180`, `PRESET_CENTER_TOP`, offset_top
   64, font 28), which is about 40 px tall per line and ends near 104; with two lines of tricks or a landing message, both
   are unreadable. `_arrow` sits at y 160 under them.

Frames, on the Windows desktop (not reachable from the Mac):
`D:\dev\skiattle-tools\captures\merged-15f001e-1080\survival\ride_survival_015s.png`, `ride_survival_045s.png` (all three
problems), `ride_survival_090s.png`, `ride_survival_150s.png`, `ride_survival_end.png`; the same names under
`D:\dev\skiattle-tools\captures\merged-15f001e\` at 3024 × 1898.

Choose how: stack the bottom-left lines in a `VBoxContainer` that grows up from the bottom, so a label that gains a line
pushes the rest up, and put the bars in a column of their own; or keep the anchors and lay out by measured heights. Say
which and why. The project's stretch is `canvas_items` with `aspect = expand` at 1920 × 1080 (`project.godot`), so a wider
or taller window adds room on one axis and the layout has to hold in both.

## Touches

`scripts/ride.gd` (`_build_hud`, `_build_trick_hud`, the survival HUD's build), `tools/test_ride_mode.gd` or
`tools/test_survival.gd` (a layout check), the README's Playing section if a line moves. `ride.gd` means a ride review
(`AGENTS.md`), though only the HUD changes.

## Done when

- [x] A headless layout check sets the root to 1920 × 1080, then 1280 × 720 and 2560 × 1080 (`get_root().size`, as
      `capture.gd` does), builds the HUD on skis, a splitboard, a snowboard and a snowskate, in a timed run, a free-ride and
      a survival, and reads `get_global_rect()` of the legend, `_trick_keys`, `_progress`, `_distance`, `_trick`, `_pointer`,
      `_arrow`'s anchor, `_health_bar`, `_choices` and the clock: no two intersect, and each lies inside the visible rect.
      `_trick` is filled with its longest message (two lines of tricks) and `_pointer` with the longest place name on the map.
- [x] The check fails on `main` as it stands, for each of the three overlaps above, and names the two nodes; the PR shows
      that output.
- [x] Every key the legend and the trick keys list today still shows, with the same text; `test_ride_mode.gd`'s reads of
      `_trick_keys_text()` pass unchanged.
- [ ] `tools/validate.sh` passes.
- [ ] The `ride-reviewer` read it and the PR answers each finding.
- [ ] A person looks at `capture_ride.gd`'s survival frames and one ride frame on skis at 1920 × 1080 on a display: the
      legend reads to "Esc pause", the trick keys' lines and the XP bar sit apart, and the pointer reads clear of the tricks.

## Comments

### 2026-11-06

Filed from #72's renders. Headless Godot lays Controls out (`test_ride_mode.gd`'s `_on_screen`), so label rects can be
measured without a display; if a font's metrics there differ from a display's, the PR says by how much.
