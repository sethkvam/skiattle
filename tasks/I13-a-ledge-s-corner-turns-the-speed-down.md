# I13: A ledge's corner turns the speed down its face

State: open
Status: blocked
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

- [ ] `test_rider_physics.gd` rides off a ledge's corner at a range of speeds, 0.5 m/s apart, and each one flies clear.
- [ ] `test_contracts.gd`'s `lip drop 14 m/s` holds on every profile, and its `KNOWN` entry is gone.
- [ ] `make rides` passes; `tools/ride_trace.sh compare` names each run that changed, and the ride review is answered.

## Comments

### 2026-11-11

Filed by I9.
