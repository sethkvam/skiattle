# I15: The autopilot's hop gets it up no step

State: open
Status: blocked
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

- [ ] `test_contracts.gd`'s stuck claims hold on every profile, and their `KNOWN` entries are gone.
- [ ] `make rides` passes; `tools/ride_trace.sh compare` names each run that changed, and the ride review is answered.

## Comments

### 2026-11-11

Filed by I9.
