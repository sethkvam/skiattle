# F3: End groom's levelled bands without a shelf

State: closed
Lane: City map
Needs: R5
Branch: night/F3-end-groom-s-levelled-bands

## Task

`groom` in `50_export_engine.py` levels the ground within 4 m of a hand-picked run's line wherever the ground 4 m
to a side stands more than 1 m off the line's height. It levels only between the line's kept points, but a vertex
past the last kept point still takes that point's height, out to 4 m along the line. So each band's downhill end is
capped with a flat shelf, and each uphill start drops into a step. A grade already avoids this (`past` in `level()`,
"so the end of a slope isn't capped with a shelf"); the levelled bands don't.

R5 found it under the Interlaken ravine's falls, where the ground under the line stood 0.51 m (true) over the
ungroomed grid at 407 m, 0.53 m under it at 473 m, 0.27 m over it at 506 m and 1.55 m over it at 529 m, and graded
those four stretches (README, Vertical exaggeration). On
`main`'s data, before R5, the line's ground moved more than 0.25 m (true) at 23 places on 6 runs with no grade there,
reading `heights.exr` back to true heights against the ungroomed 2 m grid (`heights_and_color()`'s mean of four 1 m
cells) at each routed point of `run_lines.json` on the snow:

| Run | Places | Largest | Where |
|---|---|---|---|
| Interlaken ravine | 6 | 1.55 m | 363, 387, 405, 473, 506, 529 m (R5 graded the last four) |
| High Point to the Fauntleroy ferry | 8 | 1.01 m | 276, 644, 662, 2447, 2575, 2579, 3053, 3263 m |
| Kinnear Park to Elliott Avenue | 6 | 0.66 m | 212, 244, 441, 471, 776, 794 m |
| Volunteer Park to Lake Union | 2 | 0.49 m | 192, 209 m |
| Pike Street to the piers | 1 | 0.42 m | 1911 m |

Two of them sit where the README blames something else. Volunteer Park's board fall at 192 m, a tilted landing the
falls table calls the rider's, lands on a step of 0.49 m (true) there. High Point's 3,264 m, where F1 found a lip
"that isn't on the whole-metre line", has the largest shelf after Interlaken's, 1.01 m.

Give the levelled bands' ends the blend a grade's ends have, so the ground meets the line's own height along the
line rather than across a shelf. It moves the ground on every run that has a band, so it re-rolls those rides: record
traces before and after, and diff them. Mind the Interlaken ravine: it rides clean because both riders land hard on the
terrace at 516 m (the board at 2.9 m EFH) and slow for the steps, so a change that lets them reach the terrace faster
can send them off its edge onto the boulevard again (README, Known limits).

## Touches

`pipeline/50_export_engine.py` (`groom`), the city's data (its usual rebuild, 50, 51, 50, 51), the README's
falls table and Known limits, and `51_runs.py` if some of R5's Interlaken grades are no longer needed.

## Done when

- [x] No run's line has ground more than 0.25 m (true) off the ungroomed 2 m grid outside a grade.
- [x] Every city course rides on skis and on the board within the ride test's rules, and each trace that changed is explained.

## Comments

### 2026-11-06

Filed from R5 (`night/R5-ease-the-interlaken-ravine`), which graded the Interlaken stretches and left the rest of
the map's bands as they were.

### 2026-11-23

Triaged by the owner: ready for an agent. Still in the code on `main` at `65b7c32`: `groom` calls `level()` for the
levelled bands with no `past` (`pipeline/50_export_engine.py`, the `moved = level(...)` line), so a vertex past a band's
last kept point takes that point's height out to `GROOM_W`; only the grades pass `past`. The table above was measured
before F2 (#110, 2026-11-09) laid the fall lines in `51_runs.py`, so measure it again on `main` before the change and
give both tables in the PR.

### 2026-12-07

Closed by `night/F3-end-groom-s-levelled-bands` (2a7a833, 7068347, 2c82952 and the README commit after them). `groom`
blends each levelled band's ends back to the ground within `GROOM_BLEND` along the line, keeps a level pad behind a run's
start and past its finish, levels a band to the line's own height rather than its running median, and leaves a band under
`2 * GROOM_BLEND` unlevelled. Re-measured on `main` at af25a67 before the change: 19 places on 5 runs over 0.25 m (the
table above less R5's four). After it, on this branch's rebuilt data (50, 51, 50, 51, import, scene; 603 s): none, the
largest 0.22 m on the Interlaken ravine; `run_lines.json` is `main`'s byte for byte. Rides: all 21 city courses pass on
skis and on the board; 8 move on each profile, each explained in the README (Vertical exaggeration, "The levelled
stretches' ends") and the PR, and the other 13 ride as on `main` on every tick on all three profiles. Checks:
`tools/validate.sh quick` (ok in 90 s), `make rides` (11 steps passed in 425 s: city 21/21 on both, start_check,
ride_order 12 of 12, Baker 45/45, Stevens 75/75, Crystal 139/139 on both), the city's other 29 steps from tracker to heli
(passed in 1,623 s), and two ride reviews, each finding answered in the PR. Filed F4 for Pike Street's new fall off
MarketFront's terrace; R7 has Kinnear Park's landing on the board and the Interlaken ravine's narrow margin on this ground.
The owner may still prefer the running median inside a band, which hides real dips on High Point's bluff path (box 1
would then need those four places excepted); the PR sets out that trade.
