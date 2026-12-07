# I15: The autopilot's hop gets it up no step

State: closed
Lane: Rider
Needs: I9
Branch: night/I15-the-autopilot-s-hop-gets-it-up-no-step

## Task

Filed from I9's contract test (`game/tools/test_contracts.gd`, claim 4, on 2026-11-11). The autopilot "jumps when it
is stuck at a step": after a second under 0.6 m/s it holds the jump for 0.5 s, a 6.3 m/s pop. On flat snow, pushing
into a step 0.6 m and 1.0 m high (0.1 and 0.5 m over `Rider.STEP_UP`), the hop lifts the soles 1.7 m and 1.3 m over
the step, high enough. But it starts from a standstill and goes straight up, so the rider comes back down where it
was, 0.32 m short of the edge (the body's radius against the face). Three hops in 8 s, and 4.2 s under 0.6 m/s: past
`test_runs.gd`'s `STUCK_S` (3 s), which fails a run. The same on skis and the board, and the snowskate's at 1.0 m.

The snowskate got up the 0.6 m step without a hop. It meets the step at its own slower push (`skate_max` 3.9 m/s,
against 6), and the step-up took it over by the capsule's round end. So how far over `STEP_UP` a rider steps up
depends on the speed it meets the step at.

Give the hop the speed onto the step, for example by backing off and riding at the step, and say what the tallest
step it is for is.

## Touches

`game/scripts/autopilot.gd`, `game/tools/test_contracts.gd` (its `KNOWN` entries for I15).

## Done when

- [x] `test_contracts.gd`'s stuck claims hold on every profile, and their `KNOWN` entries are gone.
- [x] `make rides` passes; `tools/ride_trace.sh compare` names each run that changed, and the ride review is answered.

## Comments

### 2026-11-11

Filed by I9.

### 2026-12-07

Done. Stalled at a step 0.5–2.0 m tall, on snow within 10° of level and with level snow behind it, the autopilot backs
off 4 m, rides at the step pushing, and holds the jump for a flight that tops out 0.5 m over the step. It lets go where
that flight's top is over the edge, so the soles top out 0.54–0.67 m over the step and land 0.52–0.68 m EFH. Anywhere
else it hops where it stands, as before. The tallest step it is for is `HOP_TOP`, 2.0 m: the full pop straight up off
level snow tops out at 2.50 m, less the 0.5 m of clearance. That holds on snow falling to the step. On rising snow the
tallest is lower: in one-off rides a 1.9 m step at 9° gets the rider up on every plank, and a 2.0 m step at 5° doesn't,
with no fall.

`test_contracts.gd`: 111 claims, 104 hold, 7 `KNOWN`, 0 fail. I15's `KNOWN` entries are gone. Its 18 stuck claims all
hold: 0.6, 1.0 and 2.0 m on level snow, 1.0 and 2.0 m falling 9°, and 1.0 m rising 9°, on every profile. Each gets up
with one hop and no fall, at least 0.9 s inside `STUCK_S`.

The rides: none moved. `tools/ride_trace.sh` before and after, on skis, the board and the snowskate, names no run that
changed: all 840 rides are byte-identical to main's, as no recorded run stalls at a step it could ride at. The two ride
reviews (`ride-reviewer`) rode made-up ground the gate doesn't. The first found falls on snow falling 5–8° to the step,
`_tries` never reset, curbs, stray pops and a hunting rival. The second found falls off pitches, banks and drops behind
the step, a loop between risers, and brake chatter. Each finding is answered in the PR. Rerun on the last commit, none of
the second review's 738 rides falls (41 fell before). A face met 6–15° off square never stalls the rider, here or on
main; that is I22.

Closed by `4a18a63` (taking it), `7203271` (the run at the step), `0d6c0df` (the release where the flight tops out over
the edge, the push while held, `Rider.popped()`, the rivals' guard), `fe07f62` (the snow behind, the near bound, I22) and
the commit with this note (the README, this note). Checks: `make rides` (quick, then physics, the city's runs 21/21, the
start and order checks and the ski areas 45/45, 75/75, 139/139 on skis and the board) and `rivals`, `events`,
`resort_events`, `banked_slalom`, `heli`, `free_ride`, `puget_sound`, `net`, `secrets` and `secrets_restart`, all
passing; `tools/ride_trace.sh` before and after on all three planks; the two ride reviews, answered in the PR.
