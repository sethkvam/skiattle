# E1: Secret buildings, the Central Library first

State: closed
Lane: City map
Needs: S1, J1, R4
Branch: night/E1-secret-buildings-the-central-library

## Task

*Owner idea: "ability to enter some secret buildings".* Every building is solid, and the
lidar sees only roofs. Make a few enterable, with their doorways unmarked until a skier
finds them. Start with the Central Library: in from Fourth Avenue and down the Books
Spiral, the sloping ramp that carries the nonfiction shelves up four floors. Build the
interior from published plans, sections and photographs with each dimension cited, and
say how the skier reaches the top of the Spiral. The tower stretch
(`config.structure_scale`) makes the library taller in the engine than in life: keep the
floors at true height and say where the extra goes, or stretch them and report the
Spiral's pitch. A found building is saved like best times and becomes a run start. Each
further building is a night of its own: Suzzallo's reading room, the Seattle Underground
under Pioneer Square, and the Space Needle's elevator to the top house.

## Touches

`pipeline/downtown.py` (the doorway), new `pipeline/secret_library.py` (the interior), new `game/secrets.json`, `scripts/seattle.gd` (attaches them, so `build_scene.gd` needs no change), new `scripts/secrets.gd`, one entry in the run picker (coordinate with the Game mode lane).

## Done when

- [x] The floor heights and the Spiral's length and pitch match their cited figures within 5 %, or the stretch's effect is reported.
- [x] A headless test rides the autopilot in the door, down the Spiral and out with no wall hit.
- [x] A find is saved and survives a restart.
- [x] The library's outside still passes the `64_verify_models` ray checks, and the city rides 10/10.

## Comments

### 2026-11-03

Built on `night/E1-secret-buildings-the-central-library`; README "Secret buildings" has the figures and limits. The
task stays open for two things only a person or a quiet machine can give:

- **The gate.** `tools/validate.sh` hasn't passed: at load 70, survival's "cost of a tick at the cap" read 8.2 and 5.7 ms
  at the 99th percentile against its 2 ms budget, and the gate stops at its first failure. E1 doesn't touch
  `survival.gd` or what that budget measures. By the parent's note of today, each later step ran once by hand and
  passed; a strict gate on a quiet machine closes this.
- **A look.** Nobody has seen the inside. In the run picker, fly the free camera to the 4th Avenue side: does the
  door show before it opens? Then ride the run: the lamps, the bookcases, the numbers on the floor, the ramp.

Each box's check:

- **Box 1** (`test_secrets.gd`, reads the built collision with rays). Length 782.4 m of 800 (-2.2 %), pitch 2.00° of 2°,
  a level 3.00 m, Level 3 to the Spiral 16.20 m, the Living Room 15.24 m of 50 ft. The stretch's effect is reported:
  Level 1 to Level 3 is 29.1 m in the engine and 9.8 m in life, and the other 19.3 m is the elevator's shaft.
- **Box 2** (`test_secrets.gd`). Skis 157.6 s, the board 158.2 s, in the door, up the elevator, down the Spiral and out
  of the 5th Avenue door, with 0 hits and 0 falls. No line-keeping shows a wall is there, so the test also rides into
  four of them.
- **Box 3** (`test_secrets.gd -- --after-restart`, a new process). Still found, door open, the run in the menu, and
  the game's own ride takes it up the elevator.
- **Box 4** (`secret_library.py --verify`; `test_runs.gd`). The ray check on the shell with its doors cut gives the
  same as before them: 2,346 hits, median 0.126 m, 94.3 % within 2 m. The city rode 13/13 on skis and on the board:
  the ten runs and the three event courses.

**R4.** Nothing here uses R4's tree runs, and the owner approved starting without it. **R2** is what lets a rider reach
a door: the nearest run is 420 m off and the reset is at 60 m. Until then the free camera can find it from the run
picker. **After merging,** run `make library` in the main checkout (2 min). Until then the map there has no inside and
the gate's secrets steps say `PASS, but nothing checked`.

### 2026-11-03: the gate

`tools/validate.sh` on `integration-2026-11-03` at `475df7a`, merged with `main` at `e538640` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine, with the secrets steps checking the library, and failing where the inside isn't built (`be925c1`). Every box is ticked. It stays `ready-for-human`, as nobody has been inside: the list above says what to look at. E2 waits on it.

### 2026-11-06: closed

Closed at the owner's word (repo-kanban-roadmap). Every box was ticked and the gate passed on 2026-11-03 (above). The one thing
left, a look inside, came with #72's first real-display renders (1920 × 1080, Windows, `main` at `e321134`): the lobby, the
Spiral, the elevator and the finish (2:37.82) rode and read well, and the snow piled inside the 4th Avenue door became E3.
E2 no longer waits on this task.
