# I12: The autopilot's lips as the rider flies them

State: closed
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
- [x] `make rides` passes; `tools/ride_trace.sh compare` names each run that changed, and the ride review is answered.

## Comments

### 2026-11-11

Filed by I9. The test's lip grounds are in `_lips()`; at each speed it prints the speed the rider left at, the EFH
predicted at that speed, and the rider's own landing.

### 2026-11-20: closed with its first slice; the rest is I18

Closed by the PR from `night/I12-the-autopilot-s-lips-as-the-rider-flies-them`, as `tasks/README.md`'s step 2 says for a task
too big for one PR. What shipped (38fefa9, on main's lip readings): each lip's flight goes a physics frame at a time as
`rider.gd`'s `_in_air()` does, with the rider's tucked drag (`cda_tuck`), the least it can hold in the air, so it lands no
softer than planned whether `drive()` has it tucked or standing; and a flight past `FLIGHT_M` (60 m) or `FLIGHT_S` (10 s)
reads as unknown, never good, so the 19 m/s kicker that landed at 9.29 m EFH unbraked is capped at 9 m/s. `rivals.gd`
keys its shared lip readings by the plank's tucked drag. `test_contracts.gd` flies its rider tucked to match: the kicker's
and the ledge's I12 claims hold on every profile but skis off the ledge at 19.7 m/s, where the ledge's corner turns the
rider 3.2° down (its floor normal (0, 0.998, −0.057)) to 3.31 m against the clear flight's 3.85; that one is KNOWN under
I13. The rollover at 8.1 m/s holds by 0.01 m.

The first box stays unticked: the rollover at 14 and 20 m/s still reads as a lip, and is KNOWN under
`tasks/I18-the-autopilot-s-lips-where-the-rider-leaves-the-snow.md` (Needs I12) with that box. Reading lips only where the
rider leaves the snow was built and ridden three ways (997f5c2, 254f023): each failed two runs and added falls, since the
rider runs metres beside the line on steep snow, where the lips the snap holds it down on had kept its speed down. I18 has
the evidence. A standing flight with the autopilot standing in the air (388d3d1) passed every run, but the ride review
showed it cost the board 5 falls and its skim at Colman Pool (5.89 m/s out, 0.59 over its stall); 38fefa9 replaced it.

Checks on 38fefa9: `tools/validate.sh quick --keep-going` passes every step but `scenes`, whose self-test's made-up
checkouts lack the Suzzallo and Underground interiors (this branch doesn't touch `check_scenes.py` or its test, and PR #135
lists it failing on untouched main). `make rides`' 11 steps, run past it, pass in 383 s: the city on skis and the board,
Baker 45/45, Stevens 75/75 and Crystal 139/139 on both, `start_check` and `ride_order`; so do `features`, `grinds`,
`events`, `spot_book`, `biathlon`, `survival`, `rivals`, `banked_slalom` and `resort_events`, which ride the autopilot too
(20 steps in 1,072 s). `tools/ride_trace.sh compare` against `main` at 667ba69: every ride passes; falls 16 / 14 on skis and
the board against 15 / 14; 234 of 560 rides moved, each named in the PR. The ride review (the `ride-reviewer` subagent, on
388d3d1) found the standing rule's cost, README figures the rides had moved outside the diff (the rivals, the fall lines,
the ski areas' counts, the step at 3,266 m), and test claims nothing checked; the PR answers each.
