# V15: Measure optional lighting against the approved base

State: open
Status: blocked
Lane: Look
Needs: V8
Branch: -

## Task

Revisit V6's expensive candidates only after measuring the combined scene. Rank visible
defects from matched shots. Test the highest-value candidate in one PR, with an off switch.
Consider SDFGI, VoxelGI, volumetric fog, reflections, HDR or area lights. Record why the
others are deferred, including hardware limitations. Keep High and Medium unchanged.

## Touches

game/assets/environment.tres, graphics settings and tests, benchmark notes.

## Done when

- [ ] Compare one effect on and off on identical hardware, camera and exposure. Show the defect, effect, memory and frame cost, including a moving view.
- [ ] Keep only a visible improvement within the chosen optional preset budget. A measured rejection with no runtime changes is a valid result. Test fallback on unsupported hardware.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.
