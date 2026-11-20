# E5: The Space Needle's elevator to the top house

State: open
Status: ready-for-agent
Lane: City map
Needs: E2
Branch: night/E5-the-space-needle-s-elevator

## Task

*Owner idea: "ability to enter some secret buildings".* One of the three E1 named as nights of their own, left when E2
took Suzzallo's Reading Room: **up the Space Needle's elevator, and out onto the deck.**

As in E1 and E2, build from published figures, sections and photographs with each dimension cited, and say where the
stretch goes. The Needle is the stretch's own case: `pipeline/45_space_needle.py` lathes it from its lidar, and the
tower scale (2 at the top, `config.structure_scale`) makes it twice as tall in the engine as in life, so the shaft, the
ride's time at the elevator's published speed, and the deck's height can't all be true. A run has to come down again,
too: say how, and what of it is a game value.

`pipeline/secretkit.py` (E2) has the block frame, the mesh pieces, the door cut, a ramp's vertical curve, the checks
against a shell and the json writer; `secret_suzzallo.py` is the latest pattern, and `secrets.gd`'s elevator carries a
rider up and lets it out facing the json's `exit`. A deck too narrow for the autopilot's 5.8 m lanes needs saying.

## Touches

A new `pipeline/` module, `game/secrets.json`, `scripts/secrets.gd` if the ride needs what the library's elevator
didn't (a way down), `game/tools/test_secrets.gd` (its own figure checks), `tools/validate.sh` (a `*_built` step), the
Makefile, the README's "Secret buildings".

## Done when

- [ ] The deck's height and the elevator's ride match their cited figures within 5 %, or the stretch's effect is reported.
- [ ] A headless test rides the autopilot in the door, up, along the deck and out with no wall hit, and the find survives a restart.
- [ ] The Needle's outside still passes the `64_verify_models` ray checks, and the city rides every run.

## Comments

### 2026-11-11

Filed from E2, which took Suzzallo's Reading Room (README, "Suzzallo's Reading Room").
