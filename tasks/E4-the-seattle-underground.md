# E4: The Seattle Underground

State: open
Status: ready-for-agent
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

- [ ] The passage's depth under the street and its route match their cited figures within 5 %, or the stretch's effect is reported.
- [ ] A headless test rides the autopilot in, along the route and out with no wall hit, and the find survives a restart.
- [ ] The ground outside the way in keeps its terrain and collision (`test_secrets.gd`'s outside check), and the city rides every run.

## Comments

### 2026-11-11

Filed from E2, which took Suzzallo's Reading Room (README, "Suzzallo's Reading Room").
