# I20: Drag in the plan's braking

State: open
Status: blocked
Lane: Rider
Needs: I14
Branch: -

## Task

Filed by I14 on 2026-12-05. The autopilot's plan carries each limit back with what braking takes off on the way,
`carry_back()`'s g (μ cos θ − sin θ), with μ = `mu_brake` + `mu_glide`. The rider braking also has air drag, standing
up (`cda_up`, 0.5 m² on every plank; rider.gd's `_drag()`): ½ρ·`cda_up`/m = 0.0039 /m, 2.6 m/s² at 26 m/s. The plan
leaves it out, so it holds the brake to be short of a pitch past atan(μ), 34.4° on skis and the board and 21.1° on the
snowskate, at any speed. Braking, the rider settles where drag makes up the shortfall: on skis and the board at
17.2 m/s down 40°, and only past about 47.2° over the autopilot's 26 m/s; on the snowskate at 20.4 m/s down 30° and
29.6 down 40°, over 26 past about 35.6°.

Since I14 the plan holds `v_cap` at every step, so down a pitch it reckons the brake can't hold it comes on slow
enough to be at `v_cap` at the foot. Without drag that slows skis and the board at the top of pitches from 34.4° to
47° they would hold at 26 m/s: `test_contracts.gd`'s `cap 40° fall line` sets them going at 20.5 m/s 110 m above the
foot, and they get there at 18.4. The same holds for every lip and turn below a steep pitch, as it did before I14:
the brake claims' margins (skis 11.5 m/s at a 12 m/s limit 39 m down 40°) are the drag the plan leaves out at low
speed.

Put the drag in `carry_back()`. Over a step of length d with constant a = g (μ cos θ − sin θ) and drag k v², the
speed carried back is exact: v_near² = (v_far² + a/k)·e^(2kd) − a/k, which comes to v_far² + 2ad as k goes to 0. A
step from a plank that tucks rather than brakes (the skim's run-in) would use `cda_tuck`.

## Touches

`game/scripts/autopilot.gd` (`carry_back()`), `game/tools/test_contracts.gd` (the brake and cap claims, which then
test the drag too), the README's autopilot paragraph and Verification row.

## Done when

- [ ] `test_contracts.gd`'s brake and cap claims hold on every profile, with the margins they print now and after in
  the PR.
- [ ] `make rides` passes, with `tools/ride_trace.sh compare` naming each run that changed and the ride review answered.

## Comments

### 2026-12-05

Filed by I14 (its PR names the runs that I14's cap at every step slowed).
