# I13: A ledge's corner turns the speed down its face

State: closed
Lane: Rider
Needs: I9
Branch: night/I13-a-ledge-s-corner-turns-the-speed-down

## Task

Filed from I9's contract test (`game/tools/test_contracts.gd`, claim 1, on 2026-11-11). Off a 2 m ledge (a box on the
terrain's layer, as the decks, roofs and stairs are) onto a 20° slope, the rider flies clear at 7.9 m/s (1.85 m EFH)
and at 19.7 m/s (3.27 m), but not at 13.9 m/s. There, for one frame, the capsule sits on the corner and reads a floor
normal 54° off up, (0, 0.59, −0.81). `_along_floor()` keeps the speed along that "floor", so 13.8 m/s level turns into
8.1 m/s along and 11.1 m/s down. The rider lands 0.20 s later at 4.58 m EFH, where a flight clear of the edge lands at
2.89 m (the autopilot's prediction). The same on every profile.

`_snap_holds()` already says why: "The capsule's contact with the lip's edge is no guide: its normal swings over as
the body rolls past, so the snap would turn the speed by whatever it reads". But it applies that only to a feature's
takeoff (`TAKEOFFS`). Off anything else on the terrain's layer, which frame the capsule spends on the corner decides
the landing, so a run off a deck depends on its speed to the frame.

Keep the snap's hold on the terrain's 8–20° crests that nobody built (`_snap_holds()`), and let a corner that the
velocity reaches no snow past go, as a takeoff's does.

## Touches

`game/scripts/rider.gd`, `game/tools/test_rider_physics.gd`, `game/tools/test_contracts.gd` (its `KNOWN` entry for I13).

## Done when

- [x] `test_rider_physics.gd` rides off a ledge's corner at a range of speeds, 0.5 m/s apart, and each one flies clear.
- [x] `test_contracts.gd`'s `lip drop 14 m/s` holds on every profile, and its `KNOWN` entry is gone.
- [x] `make rides` passes; `tools/ride_trace.sh compare` names each run that changed, and the ride review is answered.

## Comments

### 2026-11-11

Filed by I9.

### 2026-12-04

Done. Off a built corner the rider flies on as it rode when the snap can reach no snow past it: 0.62 m (`FLOOR_SNAP` and
the 2 cm safe margin) under where the velocity takes the soles in two frames, found with a 1 cm ball dropped from
`STEP_UP` over the higher of the soles and the look-ahead. The terrain and every feature keep the snap's hold, and so
does a riser of up to 0.6 m. Commits: cbb22f8 lets the corner go; 4bc6bbf only on built corners; 0347cd9 holds every
feature (the events step's berms); 38fad60 starts the ball over a step and reaches as deep as the snap (the review's
findings 1, 2, 5 and 6); c3bb99c and 635aaef read the floor under the soles by the nearest contact and the ball, since
Jolt's overlap query meets no trimesh (the re-check); e756d12 holds `market.py`'s risers to `FLOOR_SNAP` in
`test_tools.sh`'s copy tree; b02c41d and a8f3651 test a feature's edge and the snow's crest beside a model (the last read).

- `test_rider_physics.gd` on a8f3651: off the 2 m ledge onto 20°, 43 of 43 speeds from 3 to 24 m/s fly clear on each
  profile, landing at 1.78–4.46 m EFH (`main`: 1 of 43). Down a 40° model onto level snow 95 % of the speed is kept,
  and there is no let-go off a 0.59 m riser, a feature's edge or a crest beside a model.
- `test_contracts.gd` on b02c41d: `contracts: 91 claims, 73 hold, 18 known (KNOWN), 0 fail`. `lip drop 14 m/s` holds
  on every profile, and I13's two `KNOWN` entries are gone.
- `make rides` on b02c41d passed in 857 s: `validate: ok (quick) in 97 s`, the city 21/21 on skis and the board, Baker
  45/45, Stevens 75/75 and Crystal 139/139 on both, `start_check` and `ride_order` passing.
- The rest of the full gate, 37 steps, passed on 635aaef in 1300 s; the rider is the same from there on.
- `tools/ride_trace.sh compare` against `main` names one run, Pike Street to the piers, on skis, the board and the
  snowskate; every other city trace and all nine ski-area traces are `main`'s. The board's new fall there, a tilted
  landing on the Salish Steps at 2,063 m, is `main`'s frame-phase dependence on stairs, filed as I19.
- The ride review read the branch three times. Every finding is fixed, with its commit, or answered in the PR.
