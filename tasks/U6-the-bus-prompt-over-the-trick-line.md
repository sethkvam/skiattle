# U6: The bus prompt over the trick line

State: closed
Lane: Game mode
Needs: -
Branch: night/U6-the-bus-prompt-over-the-trick-line

## Task

Found while doing U1, from the code; no render shows it yet. U1 put the ride HUD's lines in two stacks (`hud.gd`'s
`_build_stacks()`), so nothing on the HUD's own layer prints over anything else, and `test_ride_mode.gd`'s
`_hud_layout()` checks it. The bus prompt is not on that layer: `maps.gd` builds it in `_build_screen()` on a
`CanvasLayer` of its own (layer 5), `PRESET_CENTER_TOP`, offsets −400…400, offset_top 70, font 30, and shows "B: take
the bus to %s" whenever a free-ride's rider is within `STOP_RADIUS` of a stop. That is the trick line's rows (y 64–145
since U1), so a rider walking up to a stop on skins ("On skins   300 m/h up"), or one who lands there, reads two lines
printed over each other.

Choose how: the Maps autoload is kept across a bus ride and the Ride node isn't, so the prompt can't simply be moved into
the Ride's top column once. Either the Ride shows the prompt itself, as a line in its top column that reads `Maps.nearby`
(and the autoload's own label goes, or stays hidden while a Ride is up), or `Maps.setup()` is handed the top column and
builds its label there for each map. Say which and why.

## Touches

`scripts/maps.gd` (`_build_screen()`, the prompt in `_process`), `scripts/hud.gd` (the top column, if the Ride
shows the line), `tools/test_ride_mode.gd` (`_hud_layout()` gains the prompt), `tools/test_bus.gd` if it reads the
prompt, the README's Playing section ("The HUD").

## Done when

- [x] `test_ride_mode.gd`'s `_hud_layout()` shows the bus prompt, filled with the longest route's title, in its free-ride
      cases, and passes at 1920 × 1080, 1280 × 720 and 2560 × 1080; on `main` as it stands it fails, naming the prompt and
      the trick line.
- [x] `test_bus.gd` passes unchanged, or its reads of the prompt move with it.
- [x] `tools/validate.sh` passes.

## Comments

### 2026-11-07

Filed by U1. The prompt was left out of U1 because it lives in an autoload on its own layer and the task named the ride
HUD's nodes; see U1's closing note.

### 2026-11-23

Triaged by the owner: the Ride shows the prompt, as a line in its top column that reads `Maps.nearby`, and the Maps
autoload's own label stays hidden while a Ride is up. That puts the prompt in the column `_hud_layout()` already checks,
and `Maps` needs to know nothing of the HUD across a bus swap. Mind that the prompt is longer than when this was filed:
since `32255fd` a stop two routes share reads "B: take the bus to <one> or <the other>", so fill the layout check with
the longest pair. `Needs: U1` is dropped: U1's two stacks are on `main`, and U1 waits only on a display check.

### 2026-12-07

Closed by the PR from `night/U6-the-bus-prompt-over-the-trick-line`, as the owner triaged it. `maps.gd` gains `prompt()`,
the line for the stop the player is at, and its own label (layer 5, y 70) stays hidden while a Ride is up. `hud.gd`'s
`_build_bus()` gives the HUD the line, and `_process()` fills it from `Maps.prompt()` each frame. In a free-ride it is a line
of the top column under the trick line: at 1920 x 1080 the longest form, "The bus to Crystal Mountain or Stevens Pass opens
with a goal: the run menu lists them", wraps to y 149–236 and pushes the spot line to 240–276. The prompt also shows at the
menu, for the free camera at a stop, where the riding layer and its column are hidden. There it stands on the HUD's own layer
at the top centre (1,000 px, y 64–151), over the run picker's top at 160. `_hud_layout()` checks that menu line too.

`a472b8c` added the check first: on `main`'s game code (ce233cf) the four free-ride cases failed, naming Maps' own bus prompt
(y 70–112) under the trick line (y 64–145), and its closed form ran past its 800 px box (x 560–1828) over the speed and the
places. The other 12 cases passed. `test_bus.gd`'s and `test_progression.gd`'s reads of the prompt now go to the HUD's menu
line. Checks: `tools/validate.sh quick` (ok in 124 s), then `--only bus,progression,progression_restart,free_ride,heli`
(5 passed in 191 s). The change moves no ride (no rider, autopilot, profile or line), so it needs neither `make rides` nor a
ride review. Nobody has seen either line on a display yet; U1's display check can take in a stop.
