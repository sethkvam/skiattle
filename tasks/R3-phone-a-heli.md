# R3: Phone a heli

State: closed
Lane: Game mode
Needs: R2
Branch: night/R3-phone-a-heli

## Task

*Owner idea: "phone a heli to elevate and fast travel".* From the map overlay, pick a
point and a helicopter takes you there: a short flight, then a drop onto the highest
safe collidable surface nearby (a hilltop, a roof, a run start or a ski area summit).
Shot as a scripted camera move, not a flight sim. It is the reward for meeting the city's
goal in `docs/GAME_LOOP.md`.

## Done when

- [x] A headless test heli-drops to each city run start, each ski area's top lift, and 50 random points.
- [x] Every drop lands on a collidable surface, with nothing inside a mesh or under the terrain, and no drop higher than a cited safe cap.

## Comments

- 2026-11-03: `tools/test_heli.gd` (in `tools/validate.sh` all) has run both boxes at `8372e0d`: 19 city run starts, the 3 top
  lifts on all three planks, 50 random points on each of the 4 maps, and the bus stops and gates. Every landing was clean on a
  collider, falling at most 1.29 m at 1.23 m EFH against the cited cap of 1.5 m. The same checks fail for a rider inside a
  tower, half through its roof, 3 m over it, under the terrain and on Lake Union. The PR answers the ride review's findings.
- 2026-11-03: the heli is the reward for the city's goal, which is Q2 and isn't built. `heli_open` in `ride.gd` starts true,
  and Q2 sets it from the goal. The test runs it both ways.
- 2026-11-03: open because the gate has not passed. Survival's tick budget failed under load 40 (9.308 and 8.213 ms at the 99th
  percentile, 0.961 and 0.643 ms on average, against 2 ms). `survival.gd` and what it calls are unchanged here, and every other
  step passes (the PR has the table). Once a strict `tools/validate.sh` passes on a quiet machine and R2 has closed, set
  `State: closed`, drop `Status:` and add the closing note.
- 2026-11-03: nobody has seen the flight, which needs a display. Start a free-ride, press H and pick somewhere far. Does the
  camera keep the heli in frame, does the cut from the hover to the chase camera read as a drop, and is 5 to 9 s too long to
  watch?

### 2026-11-03: closed

Closed on `integration-2026-11-03`. `tools/validate.sh` on `integration-2026-11-03` at `89b0d68`, merged with `main` at `ac05e57` (#70, docs only): `validate: ok (all)` in 1,783 s, at a load of 4 to 7.5, alone on the machine, with `heli` in it, on F1's starts: 20 of the 21 run starts on the ground. Esc stays out of the flight; a heli takes a walker aboard (`5cab99d`). The flight itself wants a display.
