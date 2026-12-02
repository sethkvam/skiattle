# U1: The ride HUD's lines print over each other

State: closed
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
- [x] `tools/validate.sh` passes.
- [x] The `ride-reviewer` read it and the PR answers each finding.
- [x] A person looks at `capture_ride.gd`'s survival frames and one ride frame on skis at 1920 × 1080 on a display: the
      legend reads to "Esc pause", the trick keys' lines and the XP bar sit apart, and the pointer reads clear of the tricks.

## Comments

### 2026-11-06

Filed from #72's renders. Headless Godot lays Controls out (`test_ride_mode.gd`'s `_on_screen`), so label rects can be
measured without a display; if a font's metrics there differ from a display's, the PR says by how much.

### 2026-11-07

Done in 463c76d and 7ed2e00, by containers rather than measured heights: the HUD's lines and bars stand in two
`VBoxContainer`s (`ride.gd`'s `_build_hud_stacks()`), a top column 1,000 px wide under the clock and a bottom stack that
grows up from the bottom edge, the bars' column centred over the trick keys and the legend. A container re-sorts on any
child's change of size, so a line that gains a row pushes the rest without code that has to remember to; the bars go over
the key lines, not beside them, because the 1,095 px legend leaves under 780 px beside it at the 1920 canvas. The score,
the boost bar and the spot line, which sat at the same fixed rows, joined the stacks; a free-ride's trick keys now show its
own line from the start. Checks: `test_ride_mode.gd`'s `_hud_layout()` passes all 16 cases (four riders by a timed run, a
Trick run, a free-ride and a survival) at 1920 x 1080, 1280 x 720 and 2560 x 1080, and fails all 16 against `main`'s
scripts at b6bc28b, naming each pair (the PR shows it). The legend's text and `_trick_keys_text()` are byte for byte
`main`'s. `tools/validate.sh --only` (46 steps, from `tools/gate_steps.py`) passed on 7ed2e00 in 2853 s. The
ride review found nothing that moves a ride: `trace_game_mode.gd` rides byte for byte `main`'s on 463c76d and 7ed2e00
(87,358 ticks), and its three low findings are fixed in 7ed2e00. The bus prompt, on `maps.gd`'s own layer, is task U6.

For a person, on a display at 1920 x 1080: `capture_ride.gd -- survival race`, then `ride_survival_015s.png`,
`ride_survival_045s.png`, `ride_survival_090s.png`, `ride_survival_150s.png`, `ride_survival_end.png` and `ride_hud_timed.png`
(skis). The legend should read to "Esc pause", the trick keys' lines and the XP bar should sit apart (the XP bar is now at
y 941-981, by mode, over the keys), and the pointer should read clear of the tricks (y 149-183 under the trick line's
64-145). Headless measured with the built-in default font and the ICU / HarfBuzz text server a display uses too; a
display's render hasn't been compared, so whether its metrics differ is the box's to say.

### 2026-11-23

The display check, rendered on the Windows desktop at 1920 × 1080, fullscreen, the High preset, on `main` at `0df0f55` with its data rebuilt for that commit (`make city-scene resort-scenes`, `suzzallo`, `underground`, `needle`, `library`); `capture_ride.gd` (all views) exit 0, `capture_ride: PASS`, and `capture.gd -- --riders` exit 0, no SCRIPT ERROR in either log. The deciding frames are on the orphan branch `scratch/captures-0df0f55` (`f087764`), named by task; all 231 are in `D:\dev\skiattle\game\captures\` on the desktop. Judged by the desktop's agent and the owner's agent at the owner's
request (`U1_*.png`): the legend reads to "Esc pause" in every frame; the XP and health bars sit above the three key lines
with a gap; the crash line sits a full line above the pointer, and the pointer never touches the tricks at top right.
All boxes ticked, so this closes.
