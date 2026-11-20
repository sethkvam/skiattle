# I12: The autopilot's lips as the rider flies them

State: open
Status: blocked
Lane: Rider
Needs: I9
Branch: night/I12-the-autopilot-s-lips-as-the-rider-flies-them

## Task

Filed from I9's contract test (`game/tools/test_contracts.gd`, claim 1, on 2026-11-11). The autopilot reads a lip
wherever the snow under its line steepens by `LIP_STEEPENS` (8°) within `RES`, flies a parabola off it
(`_flight_efh()`), and caps the speed at the fastest that lands within `LIP_EFH` (`_lip_speed()`). On made-up ground,
off three lips at three speeds, that model and the rider part in three ways, the same on every profile:

- **A rollover on the terrain.** From 5° to 30° on a heightmap, it predicts landings of 0.59, 1.85 and 3.59 m EFH at
  8.1, 14.0 and 19.8 m/s, and caps the speed there at 15 m/s. The rider rides down it on the snow every time: off
  anything but a built takeoff, the floor snap (`FLOOR_SNAP`, 0.6 m; `_snap_holds()`) holds it on, and it leaves only
  past `SNAP_OFF` off a feature or where the snap can't reach. This is T2 and T5's "one 8° with two meanings".
- **No air drag in the flight.** Off a 2 m kicker at 25°, at 12.8 m/s, it predicts 4.74 m EFH where the rider lands at
  4.01 m (2.28 s in the air); off a 2 m ledge onto 20°, at 19.7 m/s, 4.07 m against 3.27 m (1.52 s). At 5.8 and 7.9 m/s,
  with under 0.9 s in the air, it is within 0.3 and 0.4 m.
- **A flight past `FLIGHT_M` reads as a soft landing.** `_flight_efh()` returns 0 for a flight longer than 60 m, and
  `_lip_speed()` counts 0 as good. Off the kicker every speed from 19 to 27 m/s reads 0, so the fastest good range is the
  top one and the cap is none. At 19.0 m/s the rider flies 3.45 s and lands at 9.29 m EFH: a crash, unbraked.

The test tolerates `LIP_TOL`, 0.5 m of EFH (the autopilot's own margin, `EFH_CRASH` less `LIP_EFH`), either way: an
under-prediction lets the autopilot crash, and an over-prediction makes it brake for nothing.

Model the lip as the rider flies it: a flight only where the rider leaves the snow, air drag in the flight (the
rider's `cda_up` or `cda_tuck`, as it holds tuck in the air), and a flight past the look-ahead as unknown rather than
soft. Every course with a lip may ride differently.

## Touches

`game/scripts/autopilot.gd` (`rivals.gd` shares its `_lip`), `game/tools/test_contracts.gd` (its `KNOWN` entries for
I12).

## Done when

- [ ] `test_contracts.gd`'s lip claims that name I12 hold on every profile, and their `KNOWN` entries are gone.
- [ ] `make rides` passes; `tools/ride_trace.sh compare` names each run that changed, and the ride review is answered.

## Comments

### 2026-11-11

Filed by I9. The test's lip grounds are in `_lips()`; at each speed it prints the speed the rider left at, the EFH
predicted at that speed, and the rider's own landing.
