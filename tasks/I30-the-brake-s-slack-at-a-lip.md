# I30: The brake's slack at a lip

State: open
Status: blocked
Lane: Rider
Needs: I20
Branch: -

## Task

Filed by I20's ride review (2026-12-21). `drive()` brakes once the rider is `BRAKE_SLACK`, 1.5 m/s, over the plan's
speed. Following a plan that brakes as hard as the rider can, the rider can't win that excess back: it keeps the same
excess in v² all the way down to a lip, where v is lower and the excess is more m/s. 1.5 m/s over at 22 m/s
comes to 3.2 over at a 9 m/s lip, or 2.1 once the air has taken its share of the excess over 60 m. Until I20 the drag
the plan left out held some of it back. Measured on skis, tick by tick, run alone:

| Run | Lip | On `main` at 2ef6437 | I20 | Landing |
|---|---|---|---|---|
| Pike Street to the piers | 9 m/s at 749 m | 11.05 m/s | 11.36 m/s | no harder |
| Lower Canuck's (Baker) | 10 m/s at 190 m | 11.52 m/s | 11.79 m/s | 2.44 → 2.92 m EFH, 0.08 m short of a fall (the board 2.99) |
| Neanderthal (Crystal) | 11 m/s at 72 m | 12.49 m/s | 12.53 m/s | 1.76 → 4.69 m EFH, a fall (which frame leaves the snow decides it) |

A lip's speed is the fastest whose neighbours 1 m/s either side land under `LIP_EFH` too (`_lip_speed()`), so 1.8 m/s
over it is outside what was checked. I18 tried lips 2 m/s slower for the slack (the README's limits, I26's bullet): it
cleared Queens on the board and moved falls elsewhere. Brake for a lip so that the rider is within 1 m/s of its speed at
it, for example with a slack that shrinks in v² towards a limit ahead, and keep the brake from chattering on open snow.
I23 is the same slack at the snowskate's turns; do them together if one rule answers both.

The plan is also early across a slope. Sliding across, the braking rider loses speed the plan leaves out (the edges take
out the slide, and `mu_skid` adds friction for it): on a line pitched 30° across 40°, skis set going at the plan's
8.5 m/s are down to its 6 m/s limit in 20 m of the 39. It costs 1.4–2.3 s on the runs that cross steep ground (Cowboy
Cliffs, Niagaras, Crystal's I-5, Northway Bowl, Kelley's Gap Road; I20's paragraph in the README). Whether that is worth
a term in `carry_back()` is a second, smaller question.

## Touches

`game/scripts/autopilot.gd` (`drive()`'s brake, `_lip_speed()` or `carry_back()`), `game/tools/test_contracts.gd` (a
claim on the speed a lip is met at), the README's autopilot limits and falls.

## Done when

- [ ] `test_contracts.gd` rides down to a lip under `drive()`'s own braking on every profile and meets it within 1 m/s of
  its speed.
- [ ] `make rides` passes, with `tools/ride_trace.sh compare` naming each run that changed, no more falls than before it
  on skis or the board, and the ride review answered.

## Comments

### 2026-12-21

Filed by I20.
