# T1: Traverse at low speed across steep slopes

State: closed
Lane: Rider
Needs: -
Branch: build-t1

## Task

The ride test fails 12 of 252 ski-area runs: Crystal's I-5, I-405 and Kelley's Gap Road,
Stevens' Skid Road, and cliff lines like Cowboy Cliffs and Tye Cliffs/Chutes. Since
`2724dbb` stopped carves adding speed, the rider slows to a stop on a slow traverse or
a slight climb and slides off down the fall line. The README rules out the autopilot's
braking plan, so the fix belongs in the rider. A real skier holds an edge across a
slope at a standstill and skates or side-steps up small rises. Model that without
bringing back free speed.

## Touches

`rider.gd`, `test_rider_physics.gd`.

## Done when

- [x] The check against free speed added in `2724dbb` still fails the old rule.
- [x] A new check holds a stopped rider on a 30° side slope with its edges set, with no slide.
- [x] The ski areas ride at least 250/252, and any still failing are listed with the reason.
- [x] The city stays at 10/10.

## Comments

### 2026-10-23

The gate (`tools/validate.sh`) holds the ski areas to baselines of 37/38, 69/75 and
134/139. Raise `baseline_baker`, `baseline_stevens` and `baseline_crystal` in the PR that
fixes the runs.

### 2026-10-23

Closed by PR #6 (`build-t1`). On `main` at `9815b02`, with S3, the ski areas ride
252/252 (38/38, 75/75, 139/139) and the city 10/10, so the gate's baselines are now
38, 75 and 139.
