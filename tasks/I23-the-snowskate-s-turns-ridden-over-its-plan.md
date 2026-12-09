# I23: The snowskate's turns ridden over its plan by the brake's slack

State: open
Status: blocked
Lane: Rider
Needs: I17
Branch: -

## Task

Filed by I17 on 2026-12-08, from its ride review's one-off rides on `test_contracts.gd`'s made-up ground. I17 plans the
snowskate's turns at 0.8 of what its edges hold (`Autopilot.EDGE_SHARE`), measured at the plan's speed: the contract
test's turn claims hold the rider at `allowed()` with the boost. The autopilot itself brakes only once it is
`BRAKE_SLACK`, 1.5 m/s, over `allowed()`, and lets go below that. On skis and the board 1.5 m/s is 8–14 % of the
contract's 20 and 60 m turns' speeds at `a_lat`, which their steering has room for: it turns them there at a fifth to
a quarter of the rate it can. On the snowskate it is 12–20 % of its turn speeds, more lateral
acceleration than the share sets aside in any turn tighter than about 59 m.

On the snowskate, widest outside the line (the contract allows 1 m), down a ramp that falls along the line all the way
round and is level across it, ridden by `drive()`:

| Turn | Ride | `main` before I17 | I17 |
|---|---|---|---|
| R 20 m | flat, held at `allowed()` + 1.4 m/s | 5.26 m | 2.10 m |
| R 20 m | 8° ramp | 5.43 m | 2.30 m (in at 9.24 m/s against 7.38 allowed) |
| R 20 m | 15° ramp | 5.40 m | 2.19 m |
| R 40 m | flat, held at `allowed()` + 1.4 m/s | 8.96 m | 1.91 m |
| R 40 m | 8° ramp | 8.20 m | 2.13 m |
| R 40 m | 15° ramp | 8.30 m | 1.36 m |
| R 60 m | 8° ramp | 3.62 m | 0.29 m |
| R 60 m | 15° ramp | 8.00 m | 0.47 m, one turn slide |

Bring the snowskate into its turns no faster than its plan allows, with a slack that leaves its edges their share:
for example a slack in proportion to the turn's speed where the plan is edge-limited, or braking to the plan's speed
ahead of such a turn. A smaller share alone would need to be about 0.6 at 20 m. Skis and the board turn at `a_lat`, far
inside what their steel edges hold, so their rides should not move.

## Touches

`game/scripts/autopilot.gd` (`drive()`'s braking, `BRAKE_SLACK`), `game/tools/test_contracts.gd` (turn claims ridden by
`drive()` at the foot of a ramp).

## Done when

- [ ] `test_contracts.gd` rides the snowskate's 20, 40 and 60 m turns by `drive()` at the foot of 8° and 15° ramps, and
  those claims hold on every profile.
- [ ] `tools/ride_trace.sh diff` shows the skis' and the board's traced rides unchanged, or `make rides` passes with
  `tools/ride_trace.sh compare` naming each run that changed and the ride review answered.

## Comments

### 2026-12-08

Filed by I17. Its ride review's probe for these rides, `probe_slack.gd`, was scratch and isn't kept.
