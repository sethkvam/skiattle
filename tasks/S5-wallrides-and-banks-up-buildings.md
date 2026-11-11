# S5: Wallrides and banks up buildings

State: closed
Lane: Rider
Needs: S3
Branch: build-s5
Model: claude-fable-5-2, effort high

## Task

At speed, ride a facade or wall up to its height for a short time, then drop off or
transfer. Use `wall` spots and building collision with near-vertical normals.

## Done when

- [x] A headless test rides a test wall at 12 m/s for a predicted distance, then lands back on the ground clean.

## Comments
2026-11-01: Closed by `5e061fe`, `14179fd` and the merge of `main` (`abc3a36`). The box's check is `_wall_rides` in `test_rider_physics.gd`: 8.78 m along a test wall against 8.79 m predicted, clean at 0.85 m EFH, on both profiles. `test_wall_rides.gd` rides 12 `wall` spots and 12 facades on each profile. `tools/validate.sh` passes at `abc3a36` in 1240 s. Before the merge, the 13 city runs matched `main` on both profiles in every field but the wall clock. A person should look at the figure's lean on a wall, which needs a display.
2026-11-02: After an independent review, the city test also measures energy from the frame before the wall and limits crashes and set-aside sites, and a rider caught on the edge of a wall it just went over stumbles and stays up. Wall rides now run on the snowskate from D3 too.
2026-11-02: Merged with S2 (`build-s2`, PR #49). The merge needed three fixes for how grinds and wall rides meet: the figure's offset onto the wall, a stale grind flag that read a wall ride's landing as 0 m EFH, and a lock on a `wall` spot's coping while still rising.
