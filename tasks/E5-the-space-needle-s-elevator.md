# E5: The Space Needle's elevator to the top house

State: closed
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

- [x] The deck's height and the elevator's ride match their cited figures within 5 %, or the stretch's effect is reported.
- [x] A headless test rides the autopilot in the door, up, along the deck and out with no wall hit, and the find survives a restart.
- [x] The Needle's outside still passes the `64_verify_models` ray checks, and the city rides every run.

## Comments

### 2026-11-11

Filed from E2, which took Suzzallo's Reading Room (README, "Suzzallo's Reading Room").

### 2026-11-20

Closed by `7518d16` (the build, the elevators that go either way, the test, the gate step) and `1d87514` (README, "The
Space Needle's deck").

- The stretch: the deck stands 317.0 m over the engine's ground at the Needle's foot, 158.5 m in life (520 ft, cited:
  Space Needle, Fact Sheet: The New Experiences). The deck's height and the ride's 41 s (Space Needle, FAQ) are kept,
  and the stretch goes into the cars' speed, 7.84 m/s against the published 4.06 m/s (800 ft a minute) or 4.47 m/s
  (10 mph). `test_secrets.gd` reads the deck at 158.50 m in life (+0.0 %) and times the rides at 40.98 s up and 41.00 s
  down. The glass checks too (2.13 m by 3.35 m, 48 panels), and the top house is 43.75 m wide against 138 ft (+4.0 %).
- The way down is the second elevator, on the core's next face. Its car, its speed and its face are game values (README).
- The ride: 110.0 s on skis and on the board, every mark passed, no wall hit, no fall. The find fires once and is saved.
  After a restart the Needle is still found, its door open and named, and its run comes after the hand-picked runs.
- The outside: `secret_needle.py --verify` runs `64_verify_models`' ray check on the cut shell: 3,131 hits, median
  0.321 m, 92.1 % within 2 m, the same as the uncut shell. It also finds all 2,732 deck vertices inside the top house,
  nothing in the lanes on the snow, and no point within 2.5 m of the line that `course.locate()` would put on another
  stretch. The city rides every run: `city_runs_ski` and `city_runs_snowboard`, 21 of 21 each.
- The gate: `tools/validate.sh quick` (ok in 83 s); `needle_built`, `secrets`, `secrets_restart` (3 steps in 41 s);
  `city_runs_ski`, `city_runs_snowboard` (262 s); `progression`, `progression_restart`, `free_ride`, `features`,
  `walker` (5 steps in 155 s).

Nobody has looked at it: `capture_ride.gd -- needle` leaves its views for a display. After the merge, the main checkout
needs `make needle` (4 s and the import, 30 s), or the nightly gate's `needle_built` step fails.
