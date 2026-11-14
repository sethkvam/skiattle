# E4: The Seattle Underground

State: closed
Lane: City map
Needs: E2
Branch: night/E4-the-seattle-underground

## Task

*Owner idea: "ability to enter some secret buildings".* One of the three E1 named as nights of their own, left when E2
took Suzzallo's Reading Room: **the buried storefronts under Pioneer Square.** Nothing in the city goes under the ground
yet, and the terrain's holes (`secrets.gd`'s `holes`, as E1 cuts under the library's Level 1) are the way in.

As in E1 and E2, build from published plans, sections and photographs with each dimension cited, and say where the
stretch goes: the ground is tripled (`config.engine_y`), so a depth under the street that is true in life is not true
against the engine's street, and the shore band keeps the waterfront's heights true. Say which you keep.

`pipeline/secretkit.py` (E2) has the block frame, the mesh pieces, the door cut, a ramp's vertical curve
(`crest_and_sag`), the checks against a shell and the json writer; `secret_suzzallo.py` is the latest pattern. Two
things E2 found: `course.locate()` matches a rider to its line within 60 m of arc length, so a line must not cross
itself in plan within that (E2's turns are laid out for it); and a hole takes every terrain cell touching its vertex from
the collision, so a way in near a street needs E3's `lowered` vertices as much as holes.

## Touches

A new `pipeline/` module (`secret_underground.py` or the like), `game/secrets.json`, `scripts/secrets.gd` if a way in
through the ground needs what the doors didn't, `game/tools/test_secrets.gd` (its own figure checks, as
`_figures_suzzallo`), `tools/validate.sh` (a `*_built` step), the Makefile, the README's "Secret buildings".

## Done when

- [x] The passage's depth under the street and its route match their cited figures within 5 %, or the stretch's effect is reported.
- [x] A headless test rides the autopilot in, along the route and out with no wall hit, and the find survives a restart.
- [x] The ground outside the way in keeps its terrain and collision (`test_secrets.gd`'s outside check), and the city rides every run.

## Comments

### 2026-11-11

Filed from E2, which took Suzzallo's Reading Room (README, "Suzzallo's Reading Room").

### 2026-11-13

Closed by the Seattle Underground: the old sidewalk one storey under First Avenue's east sidewalk from Cherry Street to
James Street, past the buried fronts of the Lowman, Lowman & Hanford, Howard and Pioneer buildings, in by a ramp from
either of two openings in the sidewalk (`pipeline/secret_underground.py`, `make underground`; commits 597205b and
98079f7, README "The Seattle Underground").

- Depth and route: no source measures the depth here, so it is one storey of the Pioneer Building, 94 ft over six
  storeys, 4.78 m (the tour: the streets "one story higher than the old sidewalks"). `test_secrets.gd` reads it back by
  rays at 4.80, 4.82 and 4.78 m. The route, Cherry to James, is 73.66 m against OSM's 73.65 m; that is the build's
  input, so its check can't fail. The stretch is reported: at Doc Maynard's the old sidewalk through `engine_y` would be
  6.49 m under the engine's street, and the passage keeps the storey. OSM's Pioneer Building front is 6.8 % longer than
  Wikipedia's 115 ft (a known limit).
- The ride: on the autopilot, 23.2 s on skis and 24.0 s on the board, every mark passed, no wall hit, no fall; the find
  fired once, is in the save file, and after a restart the Underground is still found, both openings open and named, and
  its run in the picker.
- The ground: the terrain is held down under the passage (397 vertices, so the autopilot reads its floor, not the street)
  and a street on the terrain's own heights stands over it. 36 rays meet it within 0.014 m, and the ground just outside
  is whole at 40 points (the outside check). `--verify` finds no run within 3 m and no building, spot, feature, stair or
  tree in the way. The city rides every run: `city_runs_ski` and `city_runs_snowboard`, 21 of 21 each.
- The gate: `tools/validate.sh quick` (ok in 85 s), then `--only library_built, suzzallo_built, underground_built,
  secrets, secrets_restart, progression, progression_restart, free_ride, features, city_runs_ski, city_runs_snowboard,
  start_check, ride_order` (13 steps passed in 628 s).

Nobody has looked at it: `capture_ride.gd -- underground` leaves its views for a display. After the merge, the main
checkout needs `make suzzallo` (it has no Suzzallo inside today) and `make underground`.
