# U7: The HUD under the pages and the map

State: open
Status: ready-for-human
Lane: Game mode
Needs: -
Branch: night/U7-the-hud-under-the-pages-and-the-map

## Task

Found in the display checks of 2026-11-23 (U2, U3, U4), rendered on the Windows desktop at 1920 × 1080 on `main` at
`65b7c32`; the frames are on the orphan branch `scratch/captures-0df0f55` (`f087764`), and all of them in
`D:\dev\skiattle\game\captures\` on the desktop.

- **The ride HUD shows through the Controls page** (`U3_ride_controls.png`, `U3_ride_controls_end.png`). The page is
  translucent and the HUD draws under it: "0.01 / 1.27 km autopilot" lies across the "Autopilot on or off" row, so the P
  overlays the word "autopilot", and the HUD's legend shows behind the page's Back button.
- **The map's key line prints over the HUD legend** (`U4_ride_map.png`): "You: pink  Run start: green … G: close" sits on
  the legend's last line, and the pink you-are-here triangle touches the "F" of "First Hill to Smith Tower".
- **The find banner prints over the picker** (2026-12-06, `ride_library_found.png`, `ride_suzzallo_found.png`,
  `ride_underground_found.png` from `capture_ride.gd`, on the desktop at `cb1fc0e`): "You found the … / It is on the run
  list now" overprints the right edge of the run picker's panel, most in the Underground's, and stays over every one
  of Suzzallo's inside views after the find.
- **The picker's rows wrap inside a count at 760 px** (`U2_ride_picker_runs.png`, `U2_ride_picker_fresh.png`): "spots 0
  of / 2" on run 9, "spots / 0 of 5" on run 0, and the biathlon's "prone and / standing". U2 asked whether the panel should
  be 805 px.

Choose how for each and say why: hide the HUD's lines while a page or the map is up, or make the page opaque, or move the
map's key; widen the panel to 805 px (L4 fixed it at 760 × 640, #63's review) or keep a count on one line. Extend the
layout checks the HUD already has (`test_ride_mode.gd`'s `_hud_layout()`, the picker's and the map's tests) so each of
these fails on `main` and passes after.

## Touches

`scripts/hud.gd`, the Controls page (`scripts/controls_page.gd`, and `scripts/ride_pause.gd` if the HUD hides there), the free-ride map (`scripts/map_overlay.gd`),
the picker (`scripts/run_picker.gd`), `tools/test_ride_mode.gd` and the picker's and map's tests, the README's Playing section. A change to
`ride_pause.gd` needs a ride review (`AGENTS.md`).

## Done when

- [x] A headless check fails on `main` for each of the three and passes after, at 1920 × 1080, 1280 × 720 and 2560 × 1080.
- [x] The tests that read these scripts pass with no check dropped, and `tools/validate.sh quick` passes with the steps
      for what changed.
- [ ] A person looks at `capture_ride.gd`'s Controls, map and picker frames at 1920 × 1080 on a display: nothing of the
      HUD reads through the page or under the map's key, and no count wraps.

## Comments

### 2026-11-23

Filed from the display checks of U2, U3 and U4, at the owner's call.

### 2026-12-09

Done headless in this branch's PR; the third box needs a person, so the task stays open as `ready-for-human`. For each fault:

- **Controls page and map:** the HUD's lines go down while a page covers the screen. The pages are the controls page, the
  Settings, the lobby and the free-ride map, each in the `hud_pages` group (`hud.gd`'s `covered()`). The page stays
  translucent, since an opaque one would hide the ride the pause holds behind it.
- **The you-are-here triangle:** it reaches 7 px, the run dot plus U4's 2 px gap (`map_overlay.gd`'s `RIDER_PX`). The names
  stay where U4 placed them.
- **The find banner:** it is a line of the HUD's top column, one line at 30 px for 6 s. At the menu it stands in a column right
  of the run picker, with the bus prompt.
- **Counts that wrapped:** they stay whole with no-break spaces (`run_picker.gd`'s `whole()`). The panel stays 760 px, since
  805 px doesn't hold the biathlon's row by bus (875).

Checks: `test_ride_mode.gd` (`_controls_fold()`, `_hud_layout()`, `_menu_lines()`), `test_map_labels.gd` and `picker_layout.gd`
each failed on `main` at 2a8f436 and pass here at 1920 x 1080, 1280 x 720 and 2560 x 1080. `tools/validate.sh quick` and the 24
steps that read the changed scripts pass; the PR lists each.

For the person, at 1920 x 1080 on a display, render these `capture_ride.gd` views:

- `pause`: in `ride_controls.png` and `ride_controls_end.png`, nothing of the HUD behind the page. In `ride_picker_fresh*.png`,
  no count across two lines.
- `race`: in `ride_picker_runs.png`, `ride_picker_events.png` and `ride_picker_buses.png`, no count or "prone and standing"
  across two lines.
- `map`: in `ride_map*.png`, the key line alone on the bottom edge, with no HUD under it, and the triangle clear of every name.
- `library`, `suzzallo` and `underground`: in the `*_found.png` frames, the banner as one line in the column right of the run
  picker, not over it. Also whether it still stays over Suzzallo's later frames, which the code doesn't explain.
