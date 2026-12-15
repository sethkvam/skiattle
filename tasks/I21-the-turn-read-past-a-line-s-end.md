# I21: The turn read past a line's end

State: open
Status: blocked
Lane: Rider
Needs: I14
Branch: night/I21-the-turn-read-past-a-line-s-end

## Task

Filed by I14 on 2026-12-05, from its ride review. `autopilot.gd`'s `_turn(u)` reads the turn over the TURN_M (10 m)
ahead as the angle between `course.direction_at(u)` and `direction_at(u + 10)`. `direction_at(t)` is the chord from
t − 2 to t + 2 with both ends clamped to the line, so from 2 m past the line's end the chord has no length and it returns
`Vector3.FORWARD` (−Z, `course.gd:104-106`). The plan reads turns up to 5 m before the end, so over its last 3 m (8 to
5 m before the end) `_turn()` reads the angle between the line's heading and −Z: a turn that isn't there.

On 135 of Crystal's 139 lines and 71 of Stevens' 75 it moves the plan, with the line's own turn there 0.0–0.2° on most
of them and the one read up to 177°: Breakover 127.8°, Brand X 87.7°, Neanderthal 100.4°, Right Angle Trees 86.7° (the
review's probe, `_turn()` with its look capped at the line's end). It has been there since the plan read turns. On main
`allowed()` sees it from up to 163 m before the end. Every rival's table carries it the whole line. Since I14, so does the
plain autopilot's plan wherever braking can't make it up on the way: on Crystal's Breakover 327 m back, Brand X 345 m,
Neanderthal 186 m. Its 3 m window is narrower than the plan's 5 m steps, so only some of each metre's chains meet it, and
the allowed speed flips by 16–19 m/s every 2.5 m where it reaches: on Brand X, ticks where `v_max` moves more than
3.5 m/s go from 65 on main to 138 since I14, and to 1 without the end turn.

The review's rides on skis, each run alone (seconds; * a fall):

| Run | main | I14 | I14 without the end turn | main without it |
|---|---|---|---|---|
| Breakover | 22.53 | 38.05 | 35.70 | 22.00 |
| Brand X | 20.55 | 23.13 | 19.98 | 19.52 |
| Neanderthal | 17.35 | 20.83* | 18.53* | 18.53* |
| The Plunge | 14.93 | 15.17 | 12.55 | 12.55 |
| Faith's Slide | 15.17 | 16.18 | 13.35 | 13.35 |
| Right Angle Trees | 15.17 | 16.67 | 13.98 | 13.98 |

Read no turn past the line's end: cap the look at the end (`minf(u + TURN_M, course.length - 0.01)`, as the probe did),
or have `direction_at()` fall back to the line's last segment rather than −Z. Neanderthal falls either way, at 87 m
(5.0 m EFH) without the end turn.

## Touches

`game/scripts/autopilot.gd` (`_turn()`) or `game/scripts/course.gd` (`direction_at()`), `game/tools/test_contracts.gd`
(a claim that a straight line's plan holds no turn at its end), the README's ride and rival figures that move.

## Done when

- [ ] On a straight made-up line, `allowed()` is `v_cap` to the end (a `test_contracts.gd` claim).
- [ ] `make rides` passes, with `tools/ride_trace.sh compare` naming each run that changed and the ride review answered.
- [ ] `test_rivals.gd` and `test_resort_events.gd` pass, with the rival and event figures in the README that moved
  updated.

## Comments

### 2026-12-05

Filed by I14.
