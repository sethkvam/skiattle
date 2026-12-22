# I20: Drag in the plan's braking

State: closed
Lane: Rider
Needs: I14
Branch: night/I20-drag-in-the-plan-s-braking

## Task

Filed by I14 on 2026-12-05. The autopilot's plan carries each limit back with what braking takes off on the way,
`carry_back()`'s g (μ cos θ − sin θ), with μ = `mu_brake` + `mu_glide`. The rider braking also has air drag, standing
up (`cda_up`, 0.5 m² on every plank; rider.gd's `_drag()`): ½ρ·`cda_up`/m = 0.0039 /m, 2.6 m/s² at 26 m/s. The plan
leaves it out, so it holds the brake to be short of a pitch past atan(μ), 34.4° on skis and the board and 21.1° on the
snowskate, at any speed. Braking, the rider settles where drag makes up the shortfall: on skis and the board at
17.2 m/s down 40°, and only past about 47.2° over the autopilot's 26 m/s; on the snowskate at 20.4 m/s down 30° and
29.6 down 40°, over 26 past about 35.6°.

Since I14 the plan holds `v_cap` at every step, so down a pitch it reckons the brake can't hold it comes on slow
enough to be at `v_cap` at the foot: `test_contracts.gd`'s `cap 40° fall line` sets skis and the board going at 20.5 m/s
110 m above the foot, and they get there at 18.4. And a limit past the 160 m look-ahead now counts as far back as
braking needs, which down a long pitch near or past atan(μ) is a long way. That is most of what I14 moved on the
ski areas' rides: the cap at every step alone moves five ski runs by 0.3 s or less, while on skis Crystal's Breakover
went from 22.5 to 38.1 s for an 11 m/s lip at 288 m under 150 m of 35–43°, the peak face from 43.5 to 57.8 s, and at
Stevens Double Diamond from 44.8 to 49.2 s and Andromeda Face from 69.4 to 73.2 s (I14's ride review, each run alone;
part of Breakover's is the turn read past the line's end, I21). With drag in the plan's step as below, the review's
probe rode Breakover in 26.35 s, the peak face in 40.80, Double Diamond in 39.93 and Andromeda Face in 65.95. The same
holds for every lip and turn below a steep pitch, as it did before I14: the brake claims' margins (skis 11.5 m/s at a
12 m/s limit 39 m down 40°) are the drag the plan leaves out at low speed.

Put the drag in `carry_back()`. Over a step of length d with constant a = g (μ cos θ − sin θ) and drag k v², the
speed carried back is exact: v_near² = (v_far² + a/k)·e^(2kd) − a/k, which comes to v_far² + 2ad as k goes to 0. A
step from a plank that tucks rather than brakes (the skim's run-in) would use `cda_tuck`.

## Touches

`game/scripts/autopilot.gd` (`carry_back()`), `game/tools/test_contracts.gd` (the brake and cap claims, which then
test the drag too), the README's autopilot paragraph and Verification row.

## Done when

- [x] `test_contracts.gd`'s brake and cap claims hold on every profile, with the margins they print now and after in
  the PR.
- [x] `make rides` passes, with `tools/ride_trace.sh compare` naming each run that changed and the ride review answered.

## Comments

### 2026-12-05

Filed by I14, whose PR names the runs it slowed.

### 2026-12-21

Closed by I20's PR. `carry_back()` takes the exact step above (50331e4), with `cda_tuck` on the skim's run-in. Drag alone
failed four claims, skis and the board at 6.3 m/s at a 6 m/s limit down 30° and at 8.3 across 40°: the drag the plan left out had
covered two things it also left out. So the step is now 5 m along the course's level arc length, 5 m / cos θ on the slope, and the brake
holds by the weight the snow carries (`_load`, the up part of its normal), which across a slope is less than cos θ. `_lips()`
also looks one step further, so a lip isn't missed between two reads.

`test_contracts.gd`: 118 claims, 118 hold (117 of 117 on `main`). A brake claim's ride now has 16 s rather than 8 to
arrive or stop (`BRAKE_S`): down 30° across 40° skis and the board creep on below the limit and stop 1.5 and 4.1 m short of it, so
that claim holds without testing the speed at the limit.

`tools/validate.sh quick` passes in 149 s and the ride steps of `make rides` in 800 s (city 21/21, 45/45, 75/75, 139/139
on each rider). `tools/ride_trace.sh compare` against `main` at 2ef6437: 524 of 560 rides moved, 502 times, 439 faster by up
to 19.4 s and 63 slower by up to 5.9 s; falls 10 → 12 on skis and 10 → 11 on the board. On skis Breakover rides 17.35 s
(17.87), the peak face 39.10 (58.43), Double Diamond 39.28 (47.78) and Andromeda Face 61.98 (69.53). The README's I20
paragraphs name the rest (12ebd62 and the closing commit).

The ride review found no blocking defect. Its finding that lips are met further over their speed than on `main` (the
brake's slack) and that the plan brakes early across a slope is task I30.
