# U8: Slopes-style ski resort map and compass

State: open
Status: ready-for-agent
Lane: Game mode
Needs: -
Branch: night/U8-slopes-style-resort-map-and-compass

## Task

During the Stevens Pass Hogsback review (V16), the owner noted: *"really hard to identify where this is. map is bad. no compass. improve map (at ski resorts) mimicking Slopes app (see screenshots)"*.

Overhaul the ski-resort map overlay (Baker, Stevens, Crystal) and add a compass so a player can orient themselves on the mountain and immediately find any lift or run, inspired by the Slopes app's interactive digital trail maps:

- **Compass:** Add a clear, readable compass (`N`/`E`/`S`/`W` dial or heading tape that rotates with the rider/camera) both on the resort map overlay and optionally on the ride HUD so players can tell which direction they are facing (e.g. south toward the sun).
- **Slopes-style trail map clarity:**
  - Crisp shaded-relief / elevation contour background with peak/summit elevation callouts.
  - Runs drawn in clear difficulty colors (green, blue, black, double-black) with readable, non-overlapping labels (preserving U4's no-overlap guarantee).
  - Lifts drawn as distinct lines with prominent lift-name labels (e.g. *Hogsback Express*) and top/bottom terminal markers.
  - Live rider position marker, heading cone/arrow, and recent run breadcrumb trail.
- **Find / jump ("Where is...?"):** Add a lightweight search/filter box or lift/run quick-finder on the resort map overlay so typing a lift or run name highlights/centers it and lets the player jump or orient straight to it.
- **2D / tilted 3D toggle (optional stretch):** If clean and fast in Godot, support toggling between flat 2D north-up and tilted 3D perspective (or heading-up) like Slopes.

Keep Seattle's free-ride map working cleanly (`test_free_ride.gd` and `test_heli.gd` must keep passing), and preserve U4's non-overlapping label placement checks across 1920 × 1080 and 1280 × 720.

## Touches

`game/scripts/map_overlay.gd`, `game/scripts/free_ride.gd`, `game/scripts/hud.gd`, `game/scripts/resort.gd`, `game/tools/test_free_ride.gd`, `README.md`.

## Done when

- [ ] A compass (`N`/`E`/`S`/`W`) shows the live heading on the resort map overlay and during riding, verified headless against known camera/rider yaws (north `-Z`, east `+X`, south `+Z`, west `-X`).
- [ ] On Baker, Stevens and Crystal, the resort map renders shaded relief/contours, difficulty-colored runs, distinct labeled lifts, live rider position + heading + breadcrumb, and a quick-find search for lifts and runs (e.g. searching "Hogsback" finds Hogsback Express).
- [ ] Headless at 1920 × 1080 and 1280 × 720, U4's non-overlapping label checks still pass on Seattle and all three ski areas, and `test_free_ride.gd`, `test_heli.gd`, and `tools/validate.sh quick` pass.
- [ ] Owner reviews the new resort map and compass on a display at Stevens Pass (and can immediately locate Hogsback Express and orient south).

## Comments

### 2026-12-14

Filed from the owner's V16 display review at Stevens Pass, with Slopes app trail-map screenshots as visual reference (shaded relief, difficulty-colored runs, prominent lift labels, live rider location/breadcrumb, `N`/`E`/`S`/`W` compass dial, 2D/3D toggle, and "Where is...?" search bar).
