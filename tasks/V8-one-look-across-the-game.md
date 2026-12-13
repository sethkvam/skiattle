# V8: Review the combined Seattle look and set budgets

State: open
Status: blocked
Lane: Look
Needs: V5, V6, V7, V11, V13
Branch: -

## Task

Run the production city with all approved layers active. Resolve conflicting colour,
visibility and distance choices across the skier, HUD, landmarks, streets and skyline.
Tune the busiest stretch first. Keep a per-layer fallback. V16 owns resort adoption.
Do not extrapolate by adding the separate prototype timings.

Use the James Street follow-ups in the [rollout plan](../docs/V3-ROLLOUT.md) as the street
reference. Compare the combined city against the latest pass with trees and signs together.

## Touches

Seattle environment, shader and provider settings, rider figure colours, HUD presentation and capture notes.

## Done when

- [ ] Inspect the views at frames 270 and 525, an elevated roof view and an off-route block. Reverse across a cell boundary and check that fine props fade before roof silhouettes.
- [ ] Compare the full capture.gd set and both V3 routes against the approved references. Check a free ride, map jump, dense block, forest and open hill in motion.
- [ ] Record combined timing and memory against the shared targets on the Mac and on `your-desktop` (`D:\dev\skiattle`, writing nothing to `C:`). Document the first layer reduced on a slower preset and retest it.
- [ ] Check unchanged traces and settings. Obtain owner approval of the combined city before resort adoption.

## Comments

### 2026-11-03

Filed from the owner's notes.

### 2026-12-12

Rescoped after the two V3 rides. Follow the [shared rollout checks](../docs/V3-ROLLOUT.md).
