# J1: Built features: kickers, berms and the Lumen Field big air

State: closed
Lane: City map
Needs: S1
Branch: night/J1-built-features-kickers-berms

## Task

*From G1.* Build the features the terrain doesn't give, as data: a `features.json` gives
each feature's type, frame and profile, and `build_scene.gd` builds them as collision.
- **The Lumen Field big air.** Build it to `docs/GAME_LOOP.md`'s design, on the field's
  north–south axis:
  - **In-run:** a 30° in-run with 22 m of vertical, starting 39 m over the field.
  - **Kicker:** an 8 m flat, then a 3 m kicker at 25°.
  - **Deck:** the lip stands 20 m over the field, with the knuckle 20 m out and 3 m down.
  - **Landing:** a constant-EFH landing (1.5 m) from 17.5° to 38°, then straight at 38° to
    the field.
  - **Finish:** a 30 m flat finish.
  - **Overall:** 131 m long and at least 20 m wide.

  Shape the landing with the game's air drag. `pipeline/game_loop_courses.py` has the
  method and the drag-free version.
- **Kinnear Park slopestyle.** FIS Level A asks for three jump sections and six judged
  hits. S1 gives the course one rail and one stair set, so build three kickers sized the
  same way for the speeds the course gives there, and one more jib.
- **Admiral Way cross.** Build berms, rollers and two jumps (ICR 5102.1.2.1). Measure the
  street's width against the 20 m track.

## Touches

`build_scene.gd`, new `pipeline/features.py` and `game/features.json`. `build_resort_scene.gd` comes later, for ski-area features.

## Done when

- [x] A headless test sends the rider off the big air lip at 15, 16.5 and 18 m/s. It reads each touchdown's EFH from the contact normal and the velocity: all ≤ 1.8 m. It reports the EFH of a 13 m/s knuckle landing.
- [x] Every feature's built profile matches `features.json` within 0.1 m.
- [x] The autopilot rides the cross and slopestyle courses with no wall hit, and the city still rides 10/10.

## Comments

### 2026-10-24

Built on `night/J1-built-features-kickers-berms`. `pipeline/features.py` writes `game/features.json`,
and `scripts/features.gd` (from `build_scene.gd`) builds 12 features as collision, with three event
courses. The README's "Built features" section has the numbers.

- **Box 1** (`tools/test_features.gd`). Off the big air's lip the rider lands at 1.55, 1.47 and
  1.50 m EFH at 15, 16.5 and 18 m/s, read from the contact's normal and the velocity into it.
  `rider.gd` reads the same. 13 m/s comes down on the deck at 4.34 m, a crash. The test sets each
  flight going at the lip, stepped as `rider.gd` flies to 0.4 m past the edge.
- **The test doesn't ride up the kicker.** Ridden up it, the rider doesn't leave the lip:
  `rider.gd`'s floor snap holds it to the edge, and it leaves 45° down. The test reports that run,
  and T2 (new, Rider lane) is the fix. D1 holds `rider.gd` tonight.
- **Box 2.** 4,629 rays hit their own feature, at most 0.022 m off `features.json`. Every end meets
  the ground within 0.06 m.
- **Box 3** (`tools/validate.sh city`). 13/13: the ten runs and the three event courses, no wall
  hit. The one fall on an event course is the Kinnear Park run's known one at 269 m, before the
  features. The autopilot rolls or drops off the kickers rather than flying them (T2).
- **Street widths.** Admiral Way: median 27.5 m, 92 % of stations at FIS's 20 m or more, Lander
  Place 13.6–19.0 m. Kinnear Park's course: median 18.2 m, 13 % at FIS's 30 m.
- **Beyond Touches.** `test_runs.gd` rides kind `event`, `validate.sh` runs `test_features.gd`, and
  `capture.gd` has `-- --features`. `spots.gd` gained `load_data()`: `street_spots.json` holds a
  bare NaN (the skatepark outside the lidar) that stopped `build_scene.gd`. The main checkout's
  `seattle.tscn` predates S1's spots, so this is the first rebuild with them.

### 2026-10-24, closed

Closed by the Main thread after the owner rendered `capture.gd -- --features` on `main` at
`d7e5a87` (13 views, `game/captures/feature_*.png`). The big air from its side and from its
start, the box, berms 1, 3 and 4 and kicker 2 show the shapes `features.json` gives them. Street
trees stand between the camera and kickers 1 and 2, jump 1 and berm 2, and the rollers and kicker 3
fill the frame from too close above: their cameras want moving. Berm 4's curve and berm 3's end are
shaded as a fan of flat strips; smooth normals would show the bank. The three boxes were ticked at
merge (PR #15), and `test_features.gd` passed again in three gate runs on branches merged with
`main` at `a948a46` (D1).
