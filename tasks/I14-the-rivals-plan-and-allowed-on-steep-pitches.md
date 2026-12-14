# I14: The rivals' plan and allowed() on a pitch the brake can't hold

State: closed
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

- [x] `test_contracts.gd`'s rivals claims hold on every profile, and their `KNOWN` entries are gone.
- [x] `test_rivals.gd` passes, and `make rides` too if `allowed()` changed, with `tools/ride_trace.sh compare` naming each
  run that changed and the ride review answered.

## Comments

### 2026-11-11

Filed by I9.

### 2026-12-05

Done. The table's rule is the right one: `v_cap` is a limit like a turn's or a lip's, and the plan exists to meet limits
that a brake short of the pitch has to start on above it. A limit past 160 m is still one to meet, so the table's reach
is right too. They parted on both: the snowskate's rollover (1.61 m/s at 9 m) was the 160 m look-ahead, not `v_cap`, as
its 30° runs 150 m to the line's end. `autopilot.gd` now holds both: `read_steps()` and `plan()` moved out of `Bot`, the
table and `allowed()` take one `_plan_step()` (the cap at every step), and `allowed()` carries its look-ahead back from
the table 160 m ahead, made once a run. `Bot` keeps its two rules (`_plan_a()`, `_plan_lip()`) and reads its table
outright, bit for bit as before: all 11 race hashes in `test_rivals.gd` match main's.

`test_contracts.gd`: 99 claims, 87 hold, 12 `KNOWN`, 0 fail; every rivals claim 0.000 m/s apart on every profile. The
brake search plans with `v_cap` out of the way (on the snowskate down 40° the cap's carry made its plan the pushing pace
whatever the limit), and its numbers are main's. A new `cap` claim rides the rule: braking from `allowed()`'s speed, no
faster than `v_cap` and a frame of the slope's pull on the way to the foot. Put back to the old rule, the snowskate down
40° fails it (26.65 m/s); on skis and the board drag holds 40° under the cap either way.

The rides: every run still rides on skis and the board; 37 of the 560 moved, all at Crystal (15 on skis, 14 on the board)
and Stevens (4 each), none in the city or at Baker. On skis Neanderthal falls once (4.7 m EFH at 94 m), Breakover takes
38.1 s rather than 22.5 and the peak face 57.8 rather than 43.5. The ride review found what moved them: limits past 160 m
that the drag-free braking carries a long way back on steep ground (filed as I20, drag in the plan's braking), and a turn
`_turn()` reads past the end of 135 of Crystal's 139 lines and 71 of Stevens' 75, which the table now carries further,
behind Neanderthal's fall (filed as I21). The rivals' table has always carried both. On the snowskate, which the gate
doesn't ride, 51 of 280 moved and none changed pass (22/45, 8/21, 38/75, 85/139), with 62 falls before and after.

Closed by `4fd6a81` (taking it), `b30e388` (the plan, the contract test, I20) and the commit with this note (the README,
I21, this note). Checks: `make rides` (quick, then physics, the city's runs, the start and order checks and the ski areas
45/45, 75/75, 139/139 on skis and the board) and `rivals`, `events`, `resort_events`, `banked_slalom` and `heli`, all
passing; `tools/ride_trace.sh` before and after on all three planks; the ride review (`ride-reviewer`), answered in the PR.
