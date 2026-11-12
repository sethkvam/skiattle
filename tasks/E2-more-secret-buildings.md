# E2: More secret buildings

State: closed
Lane: City map
Needs: E1, R2
Branch: night/E2-more-secret-buildings

## Task

*Owner idea: "ability to enter some secret buildings".* E1 built the Central Library and the machinery:
`scripts/secrets.gd` reads each building from `game/secrets.json`, with its doors, terrain holes, elevator and
run, and `pipeline/secret_library.py` is the pattern for a building's inside. Each further building is a night
of its own, so take one:

- **Suzzallo's reading room.** The 250 ft Gothic hall on the top floor, in from Red Square.
- **The Seattle Underground.** The buried storefronts under Pioneer Square. Nothing here goes under the ground
  yet, and the terrain's holes are the way in.
- **The Space Needle's elevator to the top house.** Up the elevator, and out onto the deck.

As in E1, build from published plans, sections and photographs with each dimension cited, and say where the tower
stretch goes. Check `Needs` first: R2's free-ride is what lets a rider reach a door away from a run.

## Touches

A new `pipeline/` module per building, `game/secrets.json`, `scripts/secrets.gd` where a building needs what the library didn't. Move the generic parts of `secret_library.py` to a shared module as the second building needs them.

## Done when

- [x] The building's floor heights and its route match their cited figures within 5 %, or the stretch's effect is reported.
- [x] A headless test rides the autopilot in the door, along the route and out with no wall hit, and the find survives a restart.
- [x] The building's outside still passes the `64_verify_models` ray checks, and the city rides 10/10.

## Comments

### 2026-11-03

Filed from E1, whose task named these three as nights of their own.

### 2026-11-11: closed

Took Suzzallo's Reading Room (8fdabaa, dace354, b6b3d65, 0436979); README "Suzzallo's Reading Room" has the figures,
sources and limits. The Seattle Underground and the Space Needle's elevator are now E4 and E5. `secret_library.py`'s
generic parts are `pipeline/secretkit.py`, and `make library` on this branch writes the library's two glbs byte for byte
as `main` does, with the same `secrets.json` entry.

Each box's check:

- **Box 1** (`test_secrets.gd`, rays on the built collision). The room's length 76.20 m of 250 ft (76.20), its width
  15.85 m of 52 ft, its height 19.81 m of 65 ft (UW Libraries), each 0.0 %; its floor 7.62 m over the entrance and the
  stair's drop 7.61 m, against 7.62 m read from the facade's string course (nothing publishes it, so those two can't
  fail). The stretch's effect is reported: the floors keep their true height, and the shell, 1.45 times as tall, stands
  16.5 m over the vault's crown in the engine against the lidar's 6.0 m in life.
- **Box 2** (`test_secrets.gd`, then `-- --after-restart` in a new process). Skis 44.4 s and the board 44.6 s, in by the
  south portal, up the elevator, the room's length both ways, round the stair hall, down the ramp and out of the middle
  portal into Red Square, 0 hits and 0 falls; and into four walls, which hold. After the restart both buildings are still
  found, their doors open and named, their runs listed after the 12 hand-picked runs in order, the free camera finds each
  again from the picker, and the library's elevator checks pass as before.
- **Box 3** (`secret_suzzallo.py --verify`; `tools/validate.sh` `city_runs_*`). The shell with its doors cut gets the same
  ray check as before them: 2,368 hits, median 0.092 m, 88.0 % within 2 m; all 10,610 of the inside's vertices are inside
  the shell. The city rode 21 of 21 on skis and on the board (the ten runs of this box's day have become 12 hand-picked, 3
  events and 6 fall lines); the Red Square run, which passes the steps, finished in 173.8 s and 176.3 s with no hit.

The gate: `tools/validate.sh quick` (`validate: ok (quick) in 82 s`), then `--only library_built, suzzallo_built,
secrets, secrets_restart, city_runs_ski, city_runs_snowboard, start_check, ride_order, free_ride` (`validate: partial:
9 steps passed in 507 s`), and `--only tracker,tools` after the task files (`2 steps passed in 18 s`). Nothing here is
in `ride-reviewer`'s list, so no ride review. After merging, run `make suzzallo` in the main checkout (1 min); it leaves
the manifest, so no `make build`. Nobody has looked at it yet: `capture_ride.gd -- suzzallo` frames it for a display.
