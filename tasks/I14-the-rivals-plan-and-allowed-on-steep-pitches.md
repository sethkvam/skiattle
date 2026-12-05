# I14: The rivals' plan and allowed() on a pitch the brake can't hold

State: open
Status: blocked
Lane: Rider
Needs: I9
Branch: night/I14-the-rivals-plan-and-allowed-on-steep-pitches

## Task

Filed from I9's contract test (`game/tools/test_contracts.gd`, claim 6, on 2026-11-11). `rivals.gd` says `Bot.plan`'s
rules are `Autopilot.allowed()`'s "step for step", and on most ground they are: to the thousandth of a m/s every metre,
with the lips raised to `LIP_MIN_MS` as the table raises them. They part on `v_cap`. The table clamps every metre to
`v_cap` (`_plan[m] = minf(v, v_cap)`) and carries that clamp back up the course. `allowed()` starts from `v_cap` and
clamps only its answer. So down a pitch steeper than the brake holds, where braking takes nothing off, the table has
the rider enter slow enough not to pass `v_cap` at the foot, and `allowed()` lets it enter at `v_cap` and pass it:

| Profile | Ground | Table | `allowed()` |
|---|---|---|---|
| Skis, snowboard | The top of 70 m of 40° | 22.73 m/s | 26.00 m/s |
| Snowskate (its brake, 0.385 with the glide, holds neither) | 30°, 40°, 30° across 40°, the rollover's 30° | | 4.80, 10.70, 4.80 and 0.91 m/s faster |

Decide which is right, then make them one. The plain autopilot's rides go by `allowed()`; the rivals' races and the
README's rival numbers go by the table. I10 plans one plan function for both; it can't stay a pure refactor until this
is settled.

## Touches

`game/scripts/autopilot.gd` or `game/scripts/rivals.gd`, `game/tools/test_contracts.gd` (its `KNOWN` entries for I14).

## Done when

- [ ] `test_contracts.gd`'s rivals claims hold on every profile, and their `KNOWN` entries are gone.
- [ ] `test_rivals.gd` passes, and `make rides` too if `allowed()` changed, with `tools/ride_trace.sh compare` naming each
  run that changed and the ride review answered.

## Comments

### 2026-11-11

Filed by I9.
